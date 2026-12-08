# push-in-batches.ps1
# Bade push par GitHub HTTP 408 deta hai (slow upload). Isliye:
#   1. chhoti files PEHLE (repo jaldi usable ho jaye)
#   2. 8 MB batches
#   3. chunked transfer (postBuffer chhota) — server ko data continuously milta rahe
#   4. jo batch fail ho, use skip karke aakhir me report
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\push-in-batches.ps1
#   powershell ... -BatchMB 5 -MaxRetry 4

[CmdletBinding()]
param(
    [string]$Repo = 'romo-party-assets',
    [int]$BatchMB = 8,
    [int]$MaxRetry = 3,
    [double]$BigFileMB = 15,
    [string]$ToolsRoot
)

$ErrorActionPreference = 'Continue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$repoRoot  = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $ToolsRoot) { $ToolsRoot = Split-Path -Parent $repoRoot }
$toolsRoot = (Resolve-Path $ToolsRoot).Path
$git = Join-Path $toolsRoot 'tools\git-portable\cmd\git.exe'
$gh  = Join-Path $toolsRoot 'tools\gh-portable\bin\gh.exe'
$env:PATH = "$(Split-Path $git);$(Split-Path $gh);$env:PATH"
$env:GH_CONFIG_DIR = Join-Path $toolsRoot 'gh-config'

if (-not (Test-Path $git)) { throw "git nahi mila: $git" }
if (-not (Test-Path $gh))  { throw "gh nahi mila: $gh" }

& $gh auth status --hostname github.com 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'Login nahi hai — pehle .\tools\login-and-push.ps1 chalao.' }
$login = ((& $gh api user --jq '.login') -join '').Trim()
$email = "$login@users.noreply.github.com"
$token = ((& $gh auth token) -join '').Trim()
if (-not $token) { throw 'gh se token nahi mila.' }
$b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("x-access-token:$token"))
Write-Host "account : $login" -ForegroundColor Green

# chunked push: postBuffer chhota (1 MB) rakha hai, warna git poora pack ek hi
# Content-Length POST me bhejta hai aur slow link par GitHub 408 de deta hai.
$gitOpts = @(
    '-c', 'credential.helper=',
    '-c', 'http.postBuffer=1048576',
    '-c', 'http.version=HTTP/1.1',
    '-c', 'http.lowSpeedLimit=500',
    '-c', 'http.lowSpeedTime=180',
    '-c', "http.extraheader=AUTHORIZATION: basic $b64"
)

Push-Location $repoRoot
try {
    if (-not (Test-Path '.git')) { & $git init -b main | Out-Null }
    & $git config user.name  $login
    & $git config user.email $email
    & $git remote remove origin 2>$null | Out-Null
    & $git remote add origin "https://github.com/$login/$Repo.git"

    $count = (& $git rev-list --count HEAD 2>$null)
    if ($count -and [int]$count -ge 1) {
        Write-Host "pichla commit hataya ($count) — batches dobara" -ForegroundColor DarkGray
        & $git update-ref -d refs/heads/main 2>&1 | Out-Null
        & $git reset 2>&1 | Out-Null
    }

    $files = Get-ChildItem -Recurse -File -Force |
             Where-Object { $_.FullName -notmatch '\\\.git\\' } |
             ForEach-Object { [pscustomobject]@{ Rel = $_.FullName.Substring($repoRoot.Length + 1); MB = $_.Length / 1MB } } |
             Sort-Object MB     # chhoti pehle

    if ($files.Count -eq 0) { throw 'Koi file nahi mili.' }

    $batches = @(); $cur = @(); $curMB = 0
    foreach ($f in $files) {
        if ($f.MB -gt $BigFileMB) { continue }          # bade files alag se, aakhir me
        if ($curMB + $f.MB -gt $BatchMB -and $cur.Count -gt 0) { $batches += ,$cur; $cur = @(); $curMB = 0 }
        $cur += $f; $curMB += $f.MB
    }
    if ($cur.Count -gt 0) { $batches += ,$cur }

    $big = @($files | Where-Object { $_.MB -gt $BigFileMB })
    $totalMB = [math]::Round((($files | Measure-Object MB -Sum).Sum), 1)
    Write-Host ("files   : {0} / {1} MB   ->  {2} normal batches (<= {3} MB) + {4} big files" -f $files.Count, $totalMB, $batches.Count, $BatchMB, $big.Count) -ForegroundColor Cyan
    Write-Host ''

    $failed = @()
    $i = 0
    $forceFirst = $true      # remote par purani (adhoori) history ho sakti hai — pehla push force
    foreach ($batch in $batches) {
        $i++
        $mb = [math]::Round((($batch | Measure-Object MB -Sum).Sum), 2)
        & $git add -- ($batch | ForEach-Object { $_.Rel }) 2>&1 | Out-Null
        & $git commit -q -m ("add: assets {0}/{1} ({2} MB)" -f $i, $batches.Count, $mb) 2>&1 | Out-Null

        $ok = $false
        $sw = [Diagnostics.Stopwatch]::StartNew()
        for ($try = 1; $try -le $MaxRetry; $try++) {
            if ($forceFirst) { & $git @gitOpts push --force origin main 2>&1 | Out-Null }
            else             { & $git @gitOpts push origin main 2>&1 | Out-Null }
            if ($LASTEXITCODE -eq 0) { $ok = $true; $forceFirst = $false; break }
            Start-Sleep -Seconds 8
        }
        $sw.Stop()
        $secs = [math]::Round($sw.Elapsed.TotalSeconds)
        if ($ok) { Write-Host ("batch {0,2}/{1} : {2,6} MB  OK   ({3}s)" -f $i, $batches.Count, $mb, $secs) -ForegroundColor Green }
        else {
            Write-Host ("batch {0,2}/{1} : {2,6} MB  FAIL ({3}s)" -f $i, $batches.Count, $mb, $secs) -ForegroundColor Red
            $failed += $batch
        }
    }

    # bade files: ek-ek karke, zyada retry
    if ($big.Count -gt 0) {
        Write-Host ''
        Write-Host 'bade files (aakhir me, zyada retry):' -ForegroundColor Yellow
        foreach ($f in $big) {
            & $git add -- $f.Rel 2>&1 | Out-Null
            & $git commit -q -m ("add: big asset {0} ({1} MB)" -f $f.Rel, [math]::Round($f.MB, 2)) 2>&1 | Out-Null
            $ok = $false
            for ($try = 1; $try -le ($MaxRetry + 3); $try++) {
                & $git @gitOpts push origin main 2>&1 | Out-Null
                if ($LASTEXITCODE -eq 0) { $ok = $true; break }
                Write-Host ("  attempt {0} fail ({1})" -f $try, $f.Rel) -ForegroundColor DarkYellow
                Start-Sleep -Seconds 10
            }
            if ($ok) { Write-Host ("  {0,6} MB  OK   {1}" -f [math]::Round($f.MB, 2), $f.Rel) -ForegroundColor Green }
            else { Write-Host ("  {0,6} MB  FAIL {1}" -f [math]::Round($f.MB, 2), $f.Rel) -ForegroundColor Red; $failed += @($f) }
        }
    }

    Write-Host ''
    if ($failed.Count -gt 0) {
        Write-Host "FAILED: $($failed.Count) file(s) push nahi hui:" -ForegroundColor Red
        $failed | ForEach-Object { Write-Host ("  - {0}" -f $_.Rel) -ForegroundColor Red }
        Write-Host 'Inhe baad me dobara try karenge (script dobara chalao — baaki dobara nahi jaayenge).' -ForegroundColor Yellow
    }
    else { Write-Host 'SAARE files push ho gaye.' -ForegroundColor Green }
}
finally { Pop-Location }

# verify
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
Write-Host "Base: https://cdn.jsdelivr.net/gh/$login/$Repo@main/" -ForegroundColor Cyan
