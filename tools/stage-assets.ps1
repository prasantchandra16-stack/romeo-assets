# stage-assets.ps1
# vipzip (ya jo bhi source) se assets ko is repo ke vip/ folder me flat copy karta hai,
# phir manifest regenerate karta hai, aur chaho to git init + pehla commit bhi kar deta hai.
#
# Example:
#   .\tools\stage-assets.ps1                       # ..\vipzip se copy
#   .\tools\stage-assets.ps1 -User myname          # copy + URLs ko apne username par
#   .\tools\stage-assets.ps1 -User myname -Init    # + git init/add/commit

[CmdletBinding()]
param(
    [string]$From,
    [string]$Folder = 'vip',
    [string]$User   = 'YOUR_USERNAME',
    [switch]$Init
)

$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $From) { $From = Join-Path (Split-Path -Parent $repoRoot) 'vipzip' }
$From = (Resolve-Path $From).Path

$dest = Join-Path $repoRoot $Folder
New-Item -ItemType Directory -Force -Path $dest | Out-Null

$exts  = @('.png', '.jpg', '.jpeg', '.webp', '.gif', '.svga', '.mp3')
$files = Get-ChildItem -Path $From -Recurse -File |
         Where-Object { $exts -contains $_.Extension.ToLowerInvariant() }

if ($files.Count -eq 0) { throw "Koi asset nahi mila: $From" }

Write-Host "Source : $From"
Write-Host "Dest   : $dest"
Write-Host "Files  : $($files.Count)"
Write-Host ''

$i = 0; $bytes = 0
foreach ($f in $files) {
    Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $dest $f.Name) -Force
    $bytes += $f.Length; $i++
    if ($i % 50 -eq 0) { Write-Host ("  {0}/{1} copied ({2:N0} MB)" -f $i, $files.Count, ($bytes / 1MB)) }
}
Remove-Item -LiteralPath (Join-Path $dest '.gitkeep') -Force -ErrorAction SilentlyContinue
Write-Host ("Done: {0} files, {1:N1} MB" -f $i, ($bytes / 1MB))
Write-Host ''

& (Join-Path $PSScriptRoot 'make-manifest.ps1') -Source $dest -Folder $Folder -User $User

if ($Init) {
    Push-Location $repoRoot
    try {
        if (-not (Test-Path '.git')) {
            git init -b main | Out-Host
            Write-Host ''
            Write-Host 'Ab remote jodo aur push karo:' -ForegroundColor Cyan
            Write-Host "  git remote add origin https://github.com/$User/romo-party-assets.git"
            Write-Host '  git add .'
            Write-Host '  git commit -m "add: vip assets"'
            Write-Host '  git push -u origin main'
        }
    }
    finally { Pop-Location }
}
