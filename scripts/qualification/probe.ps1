# SPDX-License-Identifier: AGPL-3.0-only
$ErrorActionPreference='Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or !$IsWindows) {throw 'Requires a disposable hosted Windows runner'}
$dir=Join-Path $env:RUNNER_TEMP ('probe-'+[guid]::NewGuid())
New-Item -Type Directory $dir | Out-Null
Push-Location $dir
try {
    Invoke-WebRequest 'https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/1.0.4370.26/microsoft.web.webview2.1.0.4370.26.nupkg' -OutFile sdk.zip
    if ((Get-FileHash sdk.zip).Hash -ne '1C0DACAC84B70109B3FD42F90C53A0BA942ABC3A87590D7A4E0CCD86E4A06CF4'){throw 'SDK mismatch'}
    Expand-Archive sdk.zip sdk
    Copy-Item sdk/lib/net462/*.dll .
    Copy-Item sdk/runtimes/win-x64/native/WebView2Loader.dll .
    New-Item -ItemType Directory fixture | Out-Null
    '<!doctype html><body>probe</body>' | Set-Content fixture/index.html
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Probe.cs') -Destination .
    & "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:exe /platform:x64 /out:Probe.exe /r:Microsoft.Web.WebView2.Core.dll /r:Microsoft.Web.WebView2.WinForms.dll Probe.cs
    if($LASTEXITCODE){throw 'compile failed'}
    $flags='--lang=fr-FR --remote-debugging-port=9222 --remote-debugging-address=127.0.0.1'
    foreach($mode in 'control','environment','option'){
        $profile=Join-Path $dir ([guid]::NewGuid().ToString())
        if([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port -contains 9222){throw 'test endpoint in use'}
        $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS=if($mode -eq 'environment'){$flags}else{$null}
        $env:WEBVIEW2_USER_DATA_FOLDER=$profile
        & .\Probe.exe $mode $profile $flags
        if($LASTEXITCODE){throw "probe failure $mode"}
    }
}finally{
    $env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS=$null
    $env:WEBVIEW2_USER_DATA_FOLDER=$null
    Pop-Location
}
