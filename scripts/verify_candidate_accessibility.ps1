param(
    [Parameter(Mandatory)][int]$AppProcessId,
    [Parameter(Mandatory)][ValidateSet('write', 'read', 'check')][string]$Scenario,
    [Parameter(Mandatory)][string]$Database
)

$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or !$env:RUNNER_TEMP) {
    throw 'This probe requires a disposable Windows runner.'
}
$runnerPath = [IO.Path]::GetFullPath($env:RUNNER_TEMP)
$process = Get-Process -Id $AppProcessId
$packageRoot = [IO.Path]::GetDirectoryName($process.Path)
if (!$packageRoot.StartsWith($runnerPath + '\', [StringComparison]::OrdinalIgnoreCase)) {
    throw 'The process is outside the disposable test directory.'
}
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
$scope = [Windows.Automation.TreeScope]::Descendants
$element = [Windows.Automation.AutomationElement]
$fieldSelector = [Windows.Automation.PropertyCondition]::new($element::AutomationIdProperty, 'search-input')
$deadline = [DateTime]::UtcNow.AddSeconds(50)
$entry = $null
do {
    $process.Refresh()
    if ($process.HasExited) { throw 'The packaged desktop app exited before the accessibility probe.' }
    if ($process.MainWindowHandle -ne [IntPtr]::Zero) {
        $window = $element::FromHandle($process.MainWindowHandle)
        $entry = $window.FindFirst($scope, $fieldSelector)
    }
    if (!$entry) { Start-Sleep -Milliseconds 500 }
} until ($entry -or [DateTime]::UtcNow -ge $deadline)
if (!$entry) { throw 'The native search field did not appear in UI Automation.' }

$query = 'gradient'
if ($Scenario -eq 'write') {
    $value = $entry.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern)
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class CandidateWindow {
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
}
'@
    $keyboard = New-Object -ComObject WScript.Shell
    if (!$keyboard.AppActivate($AppProcessId)) { throw 'Windows rejected activation of the disposable candidate.' }
    $entry.SetFocus()
    Start-Sleep -Milliseconds 350
    if ([CandidateWindow]::GetForegroundWindow() -ne $process.MainWindowHandle) {
        throw 'The packaged app is not the active test window.'
    }
    if ($value.Current.Value) { throw 'The initial synthetic search was not empty.' }
    $keyboard.SendKeys($query)
    $deadline = [DateTime]::UtcNow.AddSeconds(5)
    while ($value.Current.Value -ne $query -and [DateTime]::UtcNow -lt $deadline) {
        Start-Sleep -Milliseconds 250
    }
    if ($value.Current.Value -ne $query) { throw 'The native keyboard input did not reach the search field.' }
    if ([CandidateWindow]::GetForegroundWindow() -ne $process.MainWindowHandle) {
        throw 'The packaged test window lost focus before search.'
    }
    $keyboard.SendKeys('{ENTER}')
}

if ($Scenario -ne 'check') {
    $queryCode = "import pathlib,sqlite3,sys; uri=pathlib.Path(sys.argv[1]).resolve().as_uri()+'?mode=ro'; conn=sqlite3.connect(uri,uri=True); rows=conn.execute('select result_count from history where query=?',(sys.argv[2],)).fetchall(); raise SystemExit(0 if len(rows)==1 and rows[0][0]>0 else 3)"
    $deadline = [DateTime]::UtcNow.AddSeconds($(if ($Scenario -eq 'write') { 65 } else { 8 }))
    do {
        if (Test-Path -LiteralPath $Database) {
            & python -c $queryCode $Database $query 2>$null
            if ($LASTEXITCODE -eq 0) {
                Write-Output "Windows WebView search readiness and positive synthetic search history verified ($Scenario)."
                exit 0
            }
        }
        Start-Sleep -Milliseconds 600
    } until ([DateTime]::UtcNow -ge $deadline)
    throw "A positive synthetic search history row could not be verified ($Scenario)."
}

Write-Output 'The reinstalled Windows WebView exposes the native search field.';
