#requires -Version 5.1
# Optional release helper for a local clone of the existing GitHub repository.
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$repo = 'bs32/logseer-gamma-installer'
$tag = 'v1.4.0'
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw 'Git is required.' }
$remote = & git remote get-url origin
if ($LASTEXITCODE -ne 0 -or $remote -notin @("https://github.com/$repo.git","https://github.com/$repo","git@github.com:$repo.git")) { throw "Unexpected origin: $remote" }
$branch = & git branch --show-current
if ($branch -ne 'main') { throw 'Use the main branch.' }
if (& git status --porcelain) { throw 'Commit or discard local changes before release.' }
& git fetch origin main --tags
if ($LASTEXITCODE -ne 0) { throw 'Fetch failed.' }
if ((& git rev-parse HEAD) -ne (& git rev-parse origin/main)) { throw 'Local HEAD must match origin/main.' }
if (& git tag --list $tag) { throw "Tag $tag already exists; do not overwrite a release." }
Write-Host "Target: public repository $repo. Publish tag $tag only after successful CI and Windows validation."
if ((Read-Host "Type $tag to confirm") -ne $tag) { throw 'Cancelled.' }
& git tag $tag
if ($LASTEXITCODE -ne 0) { throw 'Tag creation failed.' }
& git push origin $tag
if ($LASTEXITCODE -ne 0) { throw 'Push failed; inspect the local tag before retrying.' }
Write-Host "GitHub Actions will attempt to build and publish the release: https://github.com/$repo/actions"
