#requires -Version 5.1
param([Parameter(Mandatory=$true)][string]$ExePath)
$ErrorActionPreference = 'Stop'
$repo = 'bs32/logseer-gamma-installer'
$tag = 'v1.4.1'
$expected = 'FF25E407D0FCA5E09A86ABAB843D714828E9925D22AE2849CDBFEFED98F3C9AE'
$exe = Get-Item -LiteralPath $ExePath
if ($exe.Name -ne 'LogSeer-GAMMA-Installer-v1.4.1-music-x64.exe') { throw 'Unexpected asset name.' }
if ((Get-FileHash -LiteralPath $exe.FullName -Algorithm SHA256).Hash -ne $expected) { throw 'EXE hash does not match the verified soundtrack build.' }
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { throw 'Install GitHub CLI and sign in first.' }
& gh auth status --hostname github.com
if ($LASTEXITCODE -ne 0) { throw 'Run gh auth login first.' }
Write-Host "Public pre-release $repo / $tag. Publish the track only if you have redistribution rights."
if ((Read-Host "Type $tag to confirm") -ne $tag) { throw 'Cancelled.' }
$sum = Join-Path $exe.DirectoryName 'LogSeer-GAMMA-Installer-v1.4.1-SHA256.txt'
("$($expected.ToLowerInvariant())  $($exe.Name)") | Set-Content -LiteralPath $sum -Encoding ascii
$existing = & gh release view $tag --repo $repo --json isDraft,assets 2>$null
if ($LASTEXITCODE -eq 0) {
    $meta = $existing | ConvertFrom-Json
    if (-not $meta.isDraft) { throw 'Release is already published; refusing to overwrite it.' }
    if ($meta.assets.Count -gt 0) { throw 'Draft already has assets; inspect it in GitHub before editing.' }
    & gh release upload $tag $exe.FullName $sum --repo $repo
    if ($LASTEXITCODE -ne 0) { throw 'Upload failed; draft remains unpublished.' }
    & gh release edit $tag --repo $repo --draft=false --prerelease
    if ($LASTEXITCODE -ne 0) { throw 'Publishing draft failed.' }
} else {
    & gh release create $tag $exe.FullName $sum --repo $repo --target main --prerelease --title 'LogSeer GAMMA Installer v1.4.1 Soundtrack Edition' --notes 'Experimental Windows x64 portable installer with embedded MP3. GUI, playback and full installation have not been validated on Windows.'
    if ($LASTEXITCODE -ne 0) { throw 'Release creation failed.' }
}
& gh release view $tag --repo $repo --json url,isDraft,isPrerelease,assets
if ($LASTEXITCODE -ne 0) { throw 'Could not verify release.' }
