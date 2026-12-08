# push-to-github.ps1
# Ek hi command me: repo banana (agar nahi hai) -> assets stage -> commit -> push -> URLs final.
#
# Chalane ka tareeqa (PowerShell me is folder ke andar):
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\push-to-github.ps1
#
# -User dene ki zaroorat nahi: token se GitHub khud bata deta hai kaunsa account hai.
#
# Token kahan se: https://github.com/settings/tokens?type=beta
#   Repository access: Only select repositories (ya All repositories)
#   Permissions: Contents = Read and write  (+ Administration = Read and write agar repo khud banwana hai)
# Token sirf memory me rehta hai, kisi file me save nahi hota.

[CmdletBinding()]
param(
    [string]$User,
    [string]$Repo = 'romo-party-assets',
    [string]$Token,
    [switch]$Private,
    [switch]$SkipStage
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$git = Join-Path (Split-Path -Parent $repoRoot) 'tools\git-portable\cmd\git.exe'
if (-not (Test-Path $git)) {
    $git = (Get-Command git -ErrorAction SilentlyContinue).Source
    if (-not $git) { throw 'git nahi mila. tools\git-portable\cmd\git.exe bhi nahi hai.' }
}
Write-Host "git  : $git" -ForegroundColor DarkGray

# ---------- token ----------
if (-not $Token) {
    $sec = Read-Host 'GitHub token paste karo (input chhupa rahega)' -AsSecureString
    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
    try { $Token = [Runtime.InteropServices.Marshal]::PtrToStringAuto($ptr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}
$Token = $Token.Trim()
if ($Token.Length -lt 20) { throw 'Token bahut chhota lag raha hai.' }

$apiHeaders = @{
    Authorization          = "Bearer $Token"
    Accept                 = 'application/vnd.github+json'
    'X-GitHub-Api-Version' = '2022-11-28'
}

# ---------- identity check ----------
$me = Invoke-RestMethod -Uri 'https://api.github.com/user' -Headers $apiHeaders -Method Get
Write-Host "Token ka account: $($me.login)" -ForegroundColor Green

if (-not $User) {
    $User = $me.login
    Write-Host "Username token se liya: $User" -ForegroundColor Green
}
elseif ($me.login -ne $User) {
    Write-Warning "Aapne -User $User diya, par token $($me.login) ka hai. '$($me.login)' use kar raha hoon."
    $User = $me.login
}
$email = if ($me.email) { $me.email } else { "$($me.login)@users.noreply.github.com" }

# ---------- repo create (idempotent) ----------
$repoUrl = "https://api.github.com/repos/$User/$Repo"
$exists = $true
try { Invoke-RestMethod -Uri $repoUrl -Headers $apiHeaders -Method Get | Out-Null }
catch { if ($_.Exception.Response.StatusCode.value__ -eq 404) { $exists = $false } else { throw } }

if (-not $exists) {
    Write-Host "Repo nahi hai, bana raha hoon: $User/$Repo" -ForegroundColor Cyan
    $body = @{ name = $Repo; description = 'Romo Party assets CDN'; private = [bool]$Private } | ConvertTo-Json
    Invoke-RestMethod -Uri 'https://api.github.com/user/repos' -Headers $apiHeaders -Method Post -Body $body | Out-Null
    Write-Host 'Repo ban gaya.' -ForegroundColor Green
}
else { Write-Host "Repo pehle se hai: $User/$Repo" -ForegroundColor Green }

# ---------- assets stage + manifest ----------
$vip = Join-Path $repoRoot 'vip'
$vipCount = @(Get-ChildItem $vip -File -ErrorAction SilentlyContinue | Where-Object Name -ne '.gitkeep').Count
if ($SkipStage) {
    Write-Host "Stage skip (-SkipStage). vip/ me $vipCount files." -ForegroundColor Yellow
}
elseif ($vipCount -gt 0) {
    Write-Host "vip/ me pehle se $vipCount files hain — manifest refresh kar raha hoon." -ForegroundColor Cyan
    & (Join-Path $PSScriptRoot 'make-manifest.ps1') -Source $vip -Folder vip -User $User | Out-Null
}
else {
    Write-Host 'Assets copy kar raha hoon (241 MB, thoda time lagega)...' -ForegroundColor Cyan
    & (Join-Path $PSScriptRoot 'stage-assets.ps1') -User $User | Out-Null
}

# ---------- git ----------
Push-Location $repoRoot
try {
    if (-not (Test-Path '.git')) {
        & $git init -b main 2>&1 | Out-Null
        Write-Host 'git init ho gaya.' -ForegroundColor Green
    }
    & $git config user.name  $me.login  2>&1 | Out-Null
    & $git config user.email $email     2>&1 | Out-Null
    & $git config http.postBuffer 524288000 2>&1 | Out-Null   # 241 MB push ke liye

    $remote = "https://github.com/$User/$Repo.git"
    & $git remote remove origin 2>$null | Out-Null
    & $git remote add origin $remote

    & $git add -A
    $pending = (& $git status --porcelain).Count
    if ($pending -gt 0) {
        & $git commit -m "add: romo party assets ($([DateTime]::Now.ToString('yyyy-MM-dd')))" 2>&1 | Out-Null
        Write-Host "commit ho gaya ($pending changes)." -ForegroundColor Green
    }
    else { Write-Host 'Commit karne ke liye kuch naya nahi hai.' -ForegroundColor DarkGray }

    Write-Host 'Push ho raha hai...' -ForegroundColor Cyan
    $b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("x-access-token:$Token"))
    & $git -c credential.helper= -c "http.extraheader=AUTHORIZATION: basic $b64" push -u origin main 2>&1 | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "git push fail hua (exit $LASTEXITCODE)." }
    Write-Host 'Push ho gaya.' -ForegroundColor Green
}
finally { Pop-Location }

# ---------- verify ----------
$rawOne  = "https://raw.githubusercontent.com/$User/$Repo/main/urls.json"
$jsdOne  = "https://cdn.jsdelivr.net/gh/$User/$Repo@main/urls.json"
foreach ($u in @($rawOne, $jsdOne)) {
    try {
        $r = Invoke-WebRequest -Uri $u -Method Head -UseBasicParsing -TimeoutSec 30
        Write-Host ("OK  {0}  ({1})" -f $r.StatusCode, $u) -ForegroundColor Green
    }
    catch { Write-Host ("WAIT  {0}  -> {1}" -f $u, $_.Exception.Message) -ForegroundColor Yellow }
}

Write-Host ''
Write-Host 'Ho gaya! Asset URL ka base:' -ForegroundColor Cyan
Write-Host "  https://cdn.jsdelivr.net/gh/$User/$Repo@main/" -ForegroundColor White
Write-Host ''
Write-Host "Poore 389 URLs: $repoRoot\urls.md" -ForegroundColor Gray
Write-Host 'Flutter me lib\asset_cdn.dart copy karo aur usme user = ' -NoNewline -ForegroundColor Gray
Write-Host "'$User'" -ForegroundColor White
