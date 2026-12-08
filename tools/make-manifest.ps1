# make-manifest.ps1
# Poore repo ke assets ka CDN URL manifest banata hai -> urls.md, urls.json
# Saare folders scan hote hain: vip/, frames/, podiums/, backgrounds/ ...
#
#   .\tools\make-manifest.ps1                              # repo root se, placeholder user
#   .\tools\make-manifest.ps1 -User prasantchandra16-stack # asli username ke saath
#   .\tools\make-manifest.ps1 -Source .\frames             # sirf ek folder

[CmdletBinding()]
param(
    [string]$Source,
    [string]$User   = 'YOUR_USERNAME',
    [string]$Repo   = 'romo-party-assets',
    [string]$Branch = 'main',
    [string]$OutDir
)

$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $Source) { $Source = $repoRoot }
$Source = (Resolve-Path $Source).Path
if (-not $OutDir) { $OutDir = $repoRoot }

$exts  = @('.png', '.jpg', '.jpeg', '.webp', '.gif', '.svga', '.mp3')
$limit = 20MB

$files = Get-ChildItem -Path $Source -Recurse -File |
         Where-Object { $exts -contains $_.Extension.ToLowerInvariant() -and $_.FullName -notmatch '\\\.git\\' }

if ($files.Count -eq 0) { throw "Koi asset nahi mila: $Source" }

$js  = "https://cdn.jsdelivr.net/gh/$User/$Repo@$Branch/"
$raw = "https://raw.githubusercontent.com/$User/$Repo/$Branch/"

$entries = @(
    $files | Sort-Object FullName | ForEach-Object {
        $rel = $_.FullName.Substring($Source.Length + 1).Replace('\', '/')
        $over = $_.Length -gt $limit
        [pscustomobject]@{
            name     = $_.Name
            path     = $rel
            sizeMB   = [math]::Round($_.Length / 1MB, 2)
            url      = "$js$rel"
            fallback = $(if ($over) { "$raw$rel" } else { $null })
            oversize = [bool]$over
        }
    }
)

$over    = @($entries | Where-Object oversize)
$totalMB = [math]::Round((($entries | Measure-Object sizeMB -Sum).Sum), 1)

# ---------- urls.json ----------
$manifest = [ordered]@{
    generated = (Get-Date).ToString('yyyy-MM-dd HH:mm')
    user      = $User
    repo      = $Repo
    branch    = $Branch
    jsdelivr  = $js
    raw       = $raw
    count     = $entries.Count
    totalMB   = $totalMB
    oversize  = @($over | ForEach-Object { $_.name })
    files     = $entries
}
$manifest | ConvertTo-Json -Depth 5 |
    Set-Content -Path (Join-Path $OutDir 'urls.json') -Encoding UTF8

# ---------- urls.md ----------
$sb = [System.Text.StringBuilder]::new()
[void]$sb.AppendLine('# Asset URLs')
[void]$sb.AppendLine('')
[void]$sb.AppendLine("Base: ``$js``")
[void]$sb.AppendLine('')
[void]$sb.AppendLine("Total: **$($entries.Count) files / $totalMB MB** — generated $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
if ($over.Count -gt 0) {
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine("> ⚠️ $($over.Count) files 20 MB se bade hain — jsDelivr inhe serve nahi karega. Neeche unke saamne ``raw.githubusercontent.com`` ka URL diya hai (``urls.json`` me ``fallback`` field); ``RomoCdn`` khud ye switch karta hai.")
}
[void]$sb.AppendLine('')

# folder ke hisaab se groups (vip -> vip_1..vip_8 me sub-group)
$groups = $entries | Group-Object {
    $top = ($_.path -split '/')[0]
    if ($top -eq 'vip' -and $_.path -match '^vip/(vip_\d+)') { "vip — $($matches[1])" } else { $top }
}

foreach ($g in ($groups | Sort-Object Name)) {
    [void]$sb.AppendLine("## $($g.Name)  ($($g.Count) files)")
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('| File | MB | URL |')
    [void]$sb.AppendLine('|---|---:|---|')
    foreach ($e in $g.Group) {
        $u = if ($e.oversize) { $e.fallback } else { $e.url }
        [void]$sb.AppendLine("| ``$($e.path)`` | $($e.sizeMB) | $u |")
    }
    [void]$sb.AppendLine('')
}
Set-Content -Path (Join-Path $OutDir 'urls.md') -Value $sb.ToString() -Encoding UTF8

# ---------- report ----------
Write-Host ''
Write-Host "Files : $($entries.Count)"
Write-Host "Total : $totalMB MB"
Write-Host "Base  : $js"
Write-Host "Out   : $OutDir\urls.json, $OutDir\urls.md"
if ($over.Count -gt 0) {
    Write-Host ''
    Write-Host '20 MB se bade (raw.githubusercontent par jaayenge):' -ForegroundColor Yellow
    $over | ForEach-Object { Write-Host ("  {0,6} MB  {1}" -f $_.sizeMB, $_.path) -ForegroundColor Yellow }
}
