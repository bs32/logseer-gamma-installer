#requires -Version 5.1
param(
    [Parameter(Mandatory=$true)][string]$ExePath,
    [Parameter(Mandatory=$true)][string]$NotesPath,
    [switch]$RedistributionRightsConfirmed
)
$ErrorActionPreference='Stop'
if (-not $RedistributionRightsConfirmed) { throw 'Publisher must confirm audio redistribution rights with -RedistributionRightsConfirmed.' }
$repo='bs32/logseer-gamma-installer'; $tag='v1.4.2'
$exe=Get-Item -LiteralPath $ExePath
if ($exe.Name -ne 'LogSeer-GAMMA-Installer-v1.4.2-music-x64.exe') { throw 'Unexpected asset name.' }
$notes=Get-Item -LiteralPath $NotesPath
$sha=[Security.Cryptography.SHA256]::Create()
try { $hash=[BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($exe.FullName))).Replace('-','').ToLowerInvariant() } finally { $sha.Dispose() }
$expected=([IO.File]::ReadAllText($exe.FullName+'.sha256').Trim() -split '\s+')[0]
if ($hash -ne $expected) { throw 'EXE does not match its verified build checksum.' }
$check=Start-Process $exe.FullName -ArgumentList '--self-check' -PassThru -WindowStyle Hidden
if (-not $check.WaitForExit(30000)) { $check.Kill(); throw 'Self-check timed out.' }
$check.Refresh(); if ($check.ExitCode -ne 0) { throw 'Self-check failed.' }
$command=Get-Command gh.exe -ErrorAction SilentlyContinue
$gh=if($command){$command.Source}else{Join-Path $env:ProgramFiles 'GitHub CLI\gh.exe'}
if (-not (Test-Path $gh)) { throw 'GitHub CLI not found.' }
$head=(& git -C $PSScriptRoot rev-parse HEAD).Trim()
if ($LASTEXITCODE -ne 0) { throw 'Cannot determine commit.' }
$runs=& $gh run list --repo $repo --workflow build.yml --commit $head --limit 1 --json status,conclusion
if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect CI.' }
$run=@($runs | ConvertFrom-Json)
if ($run.Count -ne 1 -or $run[0].status -ne 'completed' -or $run[0].conclusion -ne 'success') { throw 'The current commit must pass Windows CI before release.' }
$sum=Join-Path $exe.DirectoryName 'SHA256SUMS.txt'
[IO.File]::WriteAllText($sum,$hash+'  '+$exe.Name+"`r`n",[Text.Encoding]::ASCII)
$releases=& $gh release list --repo $repo --limit 100 --json tagName,isDraft
if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect existing releases.' }
$matching=@($releases | ConvertFrom-Json | Where-Object { $_.tagName -eq $tag })
if ($matching.Count -gt 0) {
    $existing=& $gh release view $tag --repo $repo --json isDraft,assets
    if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect existing release assets.' }
    $meta=$existing | ConvertFrom-Json
    if (-not $meta.isDraft) { throw 'Published release will not be overwritten.' }
    if ($meta.assets.Count -gt 0) { throw 'Draft already contains assets; inspect before replacing anything.' }
    & $gh release upload $tag $exe.FullName $sum --repo $repo
    if ($LASTEXITCODE -ne 0) { throw 'Asset upload failed; draft remains unpublished.' }
    & $gh release edit $tag --repo $repo --target $head --draft=false --prerelease --title 'LogSeer GAMMA Installer v1.4.2 Soundtrack Edition' --notes-file $notes.FullName
} else {
    & $gh release create $tag $exe.FullName $sum --repo $repo --target $head --prerelease --title 'LogSeer GAMMA Installer v1.4.2 Soundtrack Edition' --notes-file $notes.FullName
}
if ($LASTEXITCODE -ne 0) { throw 'Release publication failed.' }
& $gh release view $tag --repo $repo --json url,isDraft,isPrerelease,assets
if ($LASTEXITCODE -ne 0) { throw 'Release verification failed.' }
