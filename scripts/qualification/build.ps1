# SPDX-License-Identifier: AGPL-3.0-only
function New-QualificationBinary([string]$Ref,[string]$Folder,[int]$Port) {
    if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or !$IsWindows -or
        !$Folder.StartsWith($env:RUNNER_TEMP) -or (Test-Path -LiteralPath $Folder)) { throw 'Use an empty runner temp folder' }
    $commit=git rev-parse "$Ref^{commit}"
    if($LASTEXITCODE -or $commit -notmatch '^[0-9a-f]{40}$'){throw 'Invalid qualification source'}
    git archive --format=tar --output="$Folder.tar" $commit
    if($LASTEXITCODE){throw 'source archive failed'}
    New-Item -ItemType Directory -Path $Folder | Out-Null
    tar -xf "$Folder.tar" -C $Folder
    if($LASTEXITCODE){throw 'source extraction failed'}
    Push-Location $Folder
    try {
        $config=Get-Content src-tauri/tauri.conf.json -Raw | ConvertFrom-Json
        $windows=$config.app.windows
        if($windows.Count -ne 1 -or $windows[0].additionalBrowserArgs){throw 'Unexpected production configuration'}
        $windows[0] | Add-Member -NotePropertyName additionalBrowserArgs -NotePropertyValue "--remote-debugging-port=$Port --remote-debugging-address=127.0.0.1"
        $overlay=Join-Path $Folder 'qualification.conf.json'
        @{app=@{windows=$windows}} | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $overlay -Encoding utf8NoBOM
        $sourceFiles=Get-ChildItem src-tauri/src,src -Recurse -File
        $before=$sourceFiles | Get-FileHash
        npm ci | Out-Host
        if($LASTEXITCODE){throw 'qualification install failed'}
        npm run tauri build -- --no-bundle --config "$overlay" | Out-Host
        if($LASTEXITCODE){throw 'qualification build failed'}
        if(Compare-Object $before ($sourceFiles | Get-FileHash) -Property Hash,Path){throw 'Source changed during test build'}
        $exe=Join-Path $Folder 'src-tauri\target\release\vextessera.exe'
        Write-Host "Isolated build $commit $($config.identifier) $($config.version) $($sourceFiles.Count) files unchanged $((Get-FileHash $exe).Hash)"
        return $exe
    } finally { Pop-Location }
}
