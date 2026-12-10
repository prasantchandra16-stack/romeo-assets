# update-and-push.ps1
# Local folder me files daalne ke baad YE EK script chala do — manifest update + push sab ho jayega.
# (GitHub web se upload karne par iski zaroorat nahi — GitHub Actions khud kar leta hai.)

$ErrorActionPreference = 'Continue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$repoRoot  = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$toolsRoot = Split-Path -Parent $repoRoot
$git = Join-Path $toolsRoot 'tools\git-portable\cmd\git.exe'
$gh  = Join-Path $toolsRoot 'tools\gh-portable\bin\gh.exe'
$env:PATH = "$(Split-Path $git);$(Split-Path $gh);$env:PATH"
$env:GH_CONFIG_DIR = Join-Path $toolsRoot 'gh-config'

if (-not (Test-Path $git)) { throw "git nahi mila: $git" }
if (-not (Test-Path $gh))  { throw "gh nahi mila: $gh" }

& $gh auth status --hostname github.com 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Login nahi hai — pehle .\tools\login-and-push.ps1 chalao.' }
$login = ((& $gh api user --jq '.login') -join '').Trim()
$repo  = ((& $gh api repos/{owner}/{repo} --jq '.name' 2>$null) -join '').Trim()
if (-not $repo) { $repo = 'romeo-assets' }
$token = ((& $gh auth token) -join '').Trim()
$b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("x-access-token:$token"))
Write-Host "account: $login   repo: $repo" -ForegroundColor Green

Push-Location $repoRoot
try {
    # web se kuch upload hua ho to pehle sync
    & $git fetch origin 2>&1 | Out-Null
    # reset --hard: web se upload hui files local me aa jati hain.
    # (--mixed galat tha: wo web uploads ko "delete" samajh leta tha)
    & $git reset --hard origin/main 2>&1 | Out-Null

    Write-Host 'manifest regenerate...' -ForegroundColor Cyan
    & (Join-Path $PSScriptRoot 'make-manifest.ps1') -User $login -Repo $repo | Out-Null

    # copy-button wala page (urls.html) bhi refresh — git me commit nahi hota
    $htmlGen = Join-Path $PSScriptRoot 'make-urls-html.ps1'
    if (Test-Path $htmlGen) { & $htmlGen 2>&1 | Out-Null }

    & $git add -A
    $pending = @(& $git status --porcelain).Count
    if ($pending -eq 0) { Write-Host 'Kuch naya nahi — push ki zaroorat nahi.' -ForegroundColor DarkGray; return }
    & $git -c user.name=$login -c user.email="$login@users.noreply.github.com" commit -q -m "update: assets + manifest"
    Write-Host "commit: $pending changes" -ForegroundColor Green

    & $git -c credential.helper= -c http.postBuffer=1048576 -c http.version=HTTP/1.1 -c "http.extraheader=AUTHORIZATION: basic $b64" push origin main 2>&1 | Select-Object -Last 1
    if ($LASTEXITCODE -ne 0) { throw 'Push fail hua — dobara chalao.' }
    Write-Host 'Push ho gaya ✅' -ForegroundColor Green
}
finally { Pop-Location }

# git/gh ke warnings (jaise "CRLF will be replaced by LF") LASTEXITCODE ko 1 chhod dete hain.
# Script ka kaam ho chuka hota hai, isliye exit code saaf kar dete hain.
exit 0
