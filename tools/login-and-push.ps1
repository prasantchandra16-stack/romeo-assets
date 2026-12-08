# login-and-push.ps1
# GitHub Desktop ki zaroorat nahi. Browser me login -> repo create -> assets push -> URLs final.
#
# Chalane ka tareeqa (is folder ke andar, PowerShell me):
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\login-and-push.ps1
#
# Pehli baar browser khulega: 8-digit code dikhega, wo browser me paste karna hai.
# Koi token/pat banane ki zaroorat nahi.
#
# NOTE: $ErrorActionPreference = 'Continue' jaan-boojh kar rakha hai.
# 'Stop' rakhne par `gh`/`git` ka normal stderr ("not logged in" etc.) terminating
# error ban jaata hai aur script beech me ruk jaati hai (PS 5.1 ka purana bug).

[CmdletBinding()]
param(
    [string]$Repo = 'romo-party-assets',
    [ValidateSet('public', 'private')][string]$Visibility = 'public',
    [switch]$SkipStage
)

$ErrorActionPreference = 'Continue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$repoRoot  = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$toolsRoot = Split-Path -Parent $repoRoot
$git = Join-Path $toolsRoot 'tools\git-portable\cmd\git.exe'
$gh  = Join-Path $toolsRoot 'tools\gh-portable\bin\gh.exe'
foreach ($p in @($git, $gh)) { if (-not (Test-Path $p)) { throw "nahi mila: $p" } }
$env:PATH = "$(Split-Path $git);$(Split-Path $gh);$env:PATH"

# gh apna token config folder me rakhta hai. Kai machines par %APPDATA% me likhne se
# "Access is denied" aata hai, isliye config workspace ke andar rakha gaya hai.
$env:GH_CONFIG_DIR = Join-Path $toolsRoot 'gh-config'
New-Item -ItemType Directory -Force -Path $env:GH_CONFIG_DIR | Out-Null

Write-Host "git : $(& $git --version)" -ForegroundColor DarkGray
Write-Host "gh  : $((& $gh --version) | Select-Object -First 1)" -ForegroundColor DarkGray

if ($Visibility -eq 'private') {
    Write-Warning 'Private repo: assets push honge, par jsDelivr/raw URLs 403/404 denge — app me load nahi hoga.'
}

# ---------- 1. login ----------
& $gh auth status --hostname github.com 2>$null | Out-Null
$loggedIn = ($LASTEXITCODE -eq 0)

if (-not $loggedIn) {
    Write-Host ''
    Write-Host 'GitHub login karna hai — browser khulega.' -ForegroundColor Cyan
    Write-Host 'Ek 8-digit code dikhega, wo browser me paste karke "Authorize" dabana hai.' -ForegroundColor Yellow
    Write-Host '("Press Enter to open github.com" aaye to bas Enter dabao)' -ForegroundColor Yellow
    Write-Host ''
    & $gh auth login --hostname github.com --git-protocol https --web
    if ($LASTEXITCODE -ne 0) { throw 'Login fail hua. Dobara chalao.' }
}
else {
    Write-Host 'Pehle se logged in.' -ForegroundColor Green
}

$login = ((& $gh api user --jq '.login') -join '').Trim()
if (-not $login) { throw 'Username nahi mila. "gh auth login" dobara chalao.' }
Write-Host "account : $login" -ForegroundColor Green
$email = "$login@users.noreply.github.com"

# ---------- 2. repo ----------
& $gh repo view "$login/$Repo" 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Host "repo nahi hai — bana raha hoon: $login/$Repo ($Visibility)" -ForegroundColor Cyan
    & $gh repo create "$login/$Repo" "--$Visibility" --description 'Romo Party assets CDN' | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'Repo create fail hua (scope/permission?).' }
}
else { Write-Host "repo    : $login/$Repo (pehle se hai)" -ForegroundColor Green }

# ---------- 3. assets + manifest ----------
$vip = Join-Path $repoRoot 'vip'
$vipCount = @(Get-ChildItem $vip -File -ErrorAction SilentlyContinue).Count
if ($SkipStage) {
    Write-Host "stage skip — vip/ me $vipCount files" -ForegroundColor Yellow
}
elseif ($vipCount -gt 0) {
    Write-Host "assets pehle se staged ($vipCount files) — manifest refresh" -ForegroundColor DarkGray
    & (Join-Path $PSScriptRoot 'make-manifest.ps1') -Source $vip -Folder vip -User $login | Out-Null
}
else {
    Write-Host 'assets copy kar raha hoon (241 MB)...' -ForegroundColor Cyan
    & (Join-Path $PSScriptRoot 'stage-assets.ps1') -User $login | Out-Null
}

# ---------- 4. git ----------
Push-Location $repoRoot
try {
    if (-not (Test-Path '.git')) { & $git init -b main | Out-Null; Write-Host 'git init' -ForegroundColor DarkGray }
    & $git config user.name  $login
    & $git config user.email $email
    & $git config http.postBuffer 524288000

    & $git remote remove origin 2>$null | Out-Null
    & $git remote add origin "https://github.com/$login/$Repo.git"

    & $git add -A
    $pending = @(& $git status --porcelain).Count
    if ($pending -gt 0) {
        & $git commit -m "add: romo party assets" 2>&1 | Out-Null
        Write-Host "commit  : $pending changes" -ForegroundColor Green
    }
    else { Write-Host 'commit  : kuch naya nahi' -ForegroundColor DarkGray }

    Write-Host 'push    : ho raha hai (241 MB, thoda time lagega)...' -ForegroundColor Cyan
    $token = ((& $gh auth token) -join '').Trim()
    if (-not $token) { throw 'gh se token nahi mila.' }
    $b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("x-access-token:$token"))
    & $git -c credential.helper= -c "http.extraheader=AUTHORIZATION: basic $b64" push -u origin main 2>&1 | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Push fail ($LASTEXITCODE). Script dobara chalao — adhoora push resume ho jata hai." }
    Write-Host 'push    : ho gaya' -ForegroundColor Green
}
finally { Pop-Location }

# ---------- 5. verify ----------
Write-Host ''
foreach ($u in @(
    "https://raw.githubusercontent.com/$login/$Repo/main/urls.json",
    "https://cdn.jsdelivr.net/gh/$login/$Repo@main/vip/vip_1_camel_tag.png"
)) {
    try {
        $r = Invoke-WebRequest -Uri $u -Method Head -UseBasicParsing -TimeoutSec 40
        Write-Host ("OK   {0}  {1}" -f $r.StatusCode, $u) -ForegroundColor Green
    }
    catch { Write-Host ("WAIT {0} -> {1}" -f $u, $_.Exception.Message) -ForegroundColor Yellow }
}

Write-Host ''
Write-Host 'Ho gaya! Asset URL base:' -ForegroundColor Cyan
Write-Host "  https://cdn.jsdelivr.net/gh/$login/$Repo@main/" -ForegroundColor White
Write-Host ''
Write-Host "URLs list : $repoRoot\urls.md" -ForegroundColor Gray
Write-Host "Flutter   : lib\asset_cdn.dart copy karo, usme user = '$login'" -ForegroundColor Gray
