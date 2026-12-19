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
    # Exercise the original installed/portable binary without any debug flag.
    $program = Start-Process -FilePath $Binary -PassThru -WindowStyle Hidden
    try {
        $until = [DateTime]::UtcNow.AddSeconds(30)
        do {
            Start-Sleep -Milliseconds 500
            $program.Refresh()
            $engine = Get-CimInstance Win32_Process -Filter "Name='msedgewebview2.exe' AND ParentProcessId=$($program.Id)" | Select-Object -First 1
            if ($program.HasExited){throw 'Packaged process exited early'}
        } until (($engine -and $program.MainWindowHandle -ne 0 -and (Test-Path $db)) -or [DateTime]::UtcNow -ge $until)
        if(!$engine -or $program.MainWindowHandle -eq 0 -or !(Test-Path $db)){throw 'Missing native host, window or database'}
        if ($engine.CommandLine -match '--remote-debugging-port'){ throw 'Unexpected debug flag in production' }
        Write-Host "Production $Binary SHA256=$((Get-FileHash $Binary).Hash) DB=$db Runtime=$($engine.ExecutablePath)"
    } finally {
        if (!$program.HasExited) {
            $null = $program.CloseMainWindow()
            if (!$program.WaitForExit(8000)){$program.Kill();throw 'Production shutdown failed'}
        }
    }
    if(Test-Path "$root/expected.json"){
        python scripts/qualification/compare.py $db "$root/expected.json"
        if($LASTEXITCODE){throw 'Packaged startup changed persisted business data'}
    }
    $old = $ExpectedVersion -eq $OldVersion
    $port = if($old){9222}else{9223}
    if([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port -contains $port){throw 'Unexpected test port conflict'}
    $testExe = if($old){$historicalProbe}else{$currentProbe}
    $probe = (& $testExe --verify-build | Out-String) | ConvertFrom-Json
    if($LASTEXITCODE -or $probe.bundle_identifier -ne $identity.bundle_identifier -or $probe.version -ne $identity.version){throw 'Qualification identity mismatch'}
    $program = Start-Process -FilePath $testExe -PassThru -WindowStyle Hidden
    try {
        & node scripts/verify_windows_candidate.mjs $Scenario $root $port
        if ($LASTEXITCODE) {
            $report.incomplete.Add("Native WebView scenario $Scenario")
            throw "Native scenario failed $Scenario"
        }
        $report.completed.Add("Native WebView scenario $Scenario")
    } finally {
        $program.Refresh()
        if (!$program.HasExited) {
            $null = $program.CloseMainWindow()
            if (!$program.WaitForExit(8000)) { $program.Kill() }
        }
    }
    python scripts/qualification/compare.py $db "$root/expected.json"
    if ($LASTEXITCODE) {throw 'SQLite mismatch'}
}

try {
    & gh release download "v$OldVersion" -R $env:GITHUB_REPOSITORY --pattern "vextessera_$($OldVersion)_x64-setup.exe" --output $oldSetup
    if ($LASTEXITCODE -or (Get-FileHash -LiteralPath $oldSetup).Hash.ToLowerInvariant() -ne $OldDigest) {
        throw 'Historical installer is unavailable or differs from the recorded digest.'
    }
    # Do not pass the download credential on to the installer or test programs.
    $env:GH_TOKEN = $null
    . "$PSScriptRoot/qualification/build.ps1"
    $db = Join-Path $env:APPDATA "$AppId\sve.db"
    if(Test-Path $db){throw 'Unexpected preexisting application data'}
    $env:WEBVIEW2_USER_DATA_FOLDER = Join-Path $root 'profile'
    $historicalProbe=New-QualificationBinary '230559d7b46166fb10a86dcdf29a4d43bfd1e96c' (Join-Path $env:RUNNER_TEMP 'old-app-test') 9222
    $currentProbe=New-QualificationBinary 'HEAD' (Join-Path $env:RUNNER_TEMP 'new-app-test') 9223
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
    Invoke-Binary $app $OldVersion 'read'

    Invoke-Installer $newSetup $install
    Assert-Registration $true
    if ((Get-FileHash -LiteralPath $storageFixture).Hash -ne $fixtureHash) { throw 'Upgrade changed the application-data fixture.' }
    $report.completed.Add('In-place installer upgrade and application-data file preservation')
    Invoke-Binary $app $version 'read'

    Invoke-Binary $app $version 'modify'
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

    Invoke-Installer $uninstaller
    Assert-Registration $false
    Invoke-Installer $oldSetup $install
    Assert-Registration $true
    Invoke-Binary $app $OldVersion 'read'
    Invoke-Installer $newSetup $install
    Assert-Registration $true
    Invoke-Binary $app $version 'read'
    $report.completed.Add('Rollback by uninstall, historical read and re-upgrade')
    $report.passed = $report.incomplete.Count -eq 0
    if (!$report.passed) { throw 'One or more native WebView scenarios did not complete.' }
} finally {
    $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS = $null
    $env:WEBVIEW2_USER_DATA_FOLDER = $null
    $report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $reportFile -Encoding utf8
}
