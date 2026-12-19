# SPDX-License-Identifier: AGPL-3.0-only
[CmdletBinding()]
param([Parameter(Mandatory)][string]$PackageDirectory)

$ErrorActionPreference = 'Stop'
if (!$IsWindows -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or !$env:RUNNER_TEMP) {
    throw 'Windows lifecycle qualification requires a disposable GitHub-hosted runner.'
}
$AppId = 'org.stemvisualexplorer.app'
$OldVersion = '0.6.0-alpha.1'
$OldDigest = 'a3d96a0b39f053e44b90f5b168a22f9bb0bc69067c62f741db967304fe7ad73f'
$root = Join-Path $env:RUNNER_TEMP ('vextessera-lifecycle-' + [guid]::NewGuid())
$install = Join-Path $root 'install'
$oldSetup = Join-Path $root 'old.exe'
$reportFile = Join-Path $PackageDirectory 'windows-lifecycle.json'
$version = (Get-Content -Raw package.json | ConvertFrom-Json).version
$newSetup = Join-Path $PackageDirectory "vextessera_$($version)_x64-setup.exe"
$portable = Join-Path $PackageDirectory "vextessera_$($version)_windows-x64.zip"
New-Item -ItemType Directory -Path $root | Out-Null
$fixture = Join-Path $root 'external-project.txt'
Set-Content -LiteralPath $fixture -Value 'Vextessera synthetic external project' -NoNewline
$fixtureHash = (Get-FileHash -LiteralPath $fixture).Hash
$report = [ordered]@{
    source = (git rev-parse HEAD)
    os = [Environment]::OSVersion.VersionString
    previousInstallerSha256 = $OldDigest
    installerSha256 = (Get-FileHash -LiteralPath $newSetup).Hash.ToLowerInvariant()
    portableSha256 = (Get-FileHash -LiteralPath $portable).Hash.ToLowerInvariant()
    installerSignature = (Get-AuthenticodeSignature -LiteralPath $newSetup).Status.ToString()
    completed = [Collections.Generic.List[string]]::new()
    incomplete = [Collections.Generic.List[string]]::new()
    passed = $false
}

function Invoke-Installer([string]$File, [string]$Target = '') {
    $arguments = '/S'
    if ($Target) { $arguments += " /D=$Target" }
    $process = Start-Process -FilePath $File -ArgumentList $arguments -PassThru -WindowStyle Hidden
    if (!$process.WaitForExit(120000)) {
        $process.Kill()
        throw 'Installer exceeded the Windows lifecycle timeout.'
    }
    if ($process.ExitCode -ne 0) { throw "Installer exit code $($process.ExitCode)" }
}

function Assert-Registration([bool]$Expected) {
    $deadline = [DateTime]::UtcNow.AddSeconds(20)
    do {
        $installedEntry = @(Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
            Where-Object { $_.DisplayName -eq 'Vextessera' })
        if ($installedEntry.Count -eq [int]$Expected) { return }
        Start-Sleep -Milliseconds 500
    } until ([DateTime]::UtcNow -ge $deadline)
    throw 'Unexpected Vextessera uninstall registration.'
}

function Invoke-Binary([string]$Binary, [string]$ExpectedVersion, [string]$Scenario) {
    $identityJson = & $Binary --verify-build | Out-String
    if ($LASTEXITCODE) { throw 'Packaged program did not report build identity.' }
    $identity = $identityJson | ConvertFrom-Json
    if ($identity.version -ne $ExpectedVersion -or $identity.bundle_identifier -ne $AppId) {
        throw 'Packaged identity differs from the expected installed version.'
    }
    $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = "--remote-debugging-port=0 --remote-debugging-address=127.0.0.1"
    # Each launch has its own WebView process and port. Native SQLite still uses the
    # same application identity, so browser storage cannot satisfy the upgrade check.
    $env:WEBVIEW2_USER_DATA_FOLDER = Join-Path $root ('webview-' + [guid]::NewGuid())
    $program = Start-Process -FilePath $Binary -PassThru
    try {
        & node scripts/verify_windows_candidate.mjs $Scenario
        if ($LASTEXITCODE) {
            $program.Refresh()
            Write-Host "Scenario $Scenario processAlive=$(!$program.HasExited) windowFound=$($program.MainWindowHandle -ne 0)"
            $hosts = @(Get-CimInstance Win32_Process -Filter "Name='msedgewebview2.exe'" |
                Where-Object { $_.ParentProcessId -eq $program.Id })
            $flag = @($hosts | Where-Object { $_.CommandLine -match '--remote-debugging-port=0' }).Count
            $policy = Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' -Name RemoteDebuggingAllowed -ErrorAction SilentlyContinue
            $profileCreated = Test-Path -LiteralPath $env:WEBVIEW2_USER_DATA_FOLDER
            Write-Host "WebView hosts=$($hosts.Count) portFlag=$flag profileCreated=$profileCreated machinePolicy=$policy"
            $report.incomplete.Add("Native WebView scenario $Scenario")
        } else {
            $report.completed.Add("Native WebView scenario $Scenario")
        }
    } finally {
        $program.Refresh()
        if (!$program.HasExited) {
            $null = $program.CloseMainWindow()
            if (!$program.WaitForExit(8000)) { $program.Kill() }
        }
    }
}

try {
    & gh release download "v$OldVersion" -R $env:GITHUB_REPOSITORY --pattern "vextessera_$($OldVersion)_x64-setup.exe" --output $oldSetup
    if ($LASTEXITCODE -or (Get-FileHash -LiteralPath $oldSetup).Hash.ToLowerInvariant() -ne $OldDigest) {
        throw 'Historical installer is unavailable or differs from the recorded digest.'
    }
    # Do not pass the download credential on to the installer or test programs.
    $env:GH_TOKEN = $null
    $app = Join-Path $install 'vextessera.exe'
    $uninstaller = Join-Path $install 'uninstall.exe'
    if (Test-Path -LiteralPath $app) { throw 'The test install directory is already populated.' }
    Assert-Registration $false
    Invoke-Installer $oldSetup $install
    Assert-Registration $true
    $storage = Join-Path $env:APPDATA $AppId
    New-Item -ItemType Directory -Force -Path $storage | Out-Null
    $storageFixture = Join-Path $storage 'windows-qualification-fixture.txt'
    Copy-Item -LiteralPath $fixture -Destination $storageFixture
    $report.completed.Add('Historical installer and per-user registration')
    Invoke-Binary $app $OldVersion 'write'

    Invoke-Installer $newSetup $install
    Assert-Registration $true
    if ((Get-FileHash -LiteralPath $storageFixture).Hash -ne $fixtureHash) { throw 'Upgrade changed the application-data fixture.' }
    $report.completed.Add('In-place installer upgrade and application-data file preservation')
    Invoke-Binary $app $version 'read'

    $portableDir = Join-Path $root 'portable'
    Expand-Archive -LiteralPath $portable -DestinationPath $portableDir
    Invoke-Binary (Join-Path $portableDir 'vextessera.exe') $version 'read'
    $report.completed.Add('Portable archive extraction and production binary identity')

    Invoke-Installer $uninstaller
    Assert-Registration $false
    if (Test-Path -LiteralPath $app) { throw 'Uninstall left the executable installed.' }
    if ((Get-FileHash -LiteralPath $fixture).Hash -ne $fixtureHash) { throw 'The external project fixture changed.' }
    Invoke-Installer $newSetup $install
    Assert-Registration $true
    Invoke-Binary $app $version 'check'
    $report.completed.Add('Uninstall, external project preservation and clean reinstall')

    $report.passed = $report.incomplete.Count -eq 0
    if (!$report.passed) { throw 'One or more native WebView scenarios did not complete.' }
} finally {
    $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = $null
    $env:WEBVIEW2_USER_DATA_FOLDER = $null
    $report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $reportFile -Encoding utf8
}
