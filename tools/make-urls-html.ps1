# make-urls-html.ps1
# urls.json se ek chhota HTML page banata hai: search + "Copy" button har file ke liye.
#
#   .\tools\make-urls-html.ps1                       # default paths
#   .\tools\make-urls-html.ps1 -Json D:\dsh\romeo-assets\urls.json

param(
    [string]$Json,
    [string]$Out
)

$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $Json) { $Json = Join-Path $repoRoot 'urls.json' }
if (-not $Out)  { $Out  = Join-Path $repoRoot 'urls.html' }

$data = Get-Content $Json -Raw | ConvertFrom-Json
$files = @($data.files | Sort-Object path)

$rows = foreach ($f in $files) {
    $url  = if ($f.oversize) { $f.fallback } else { $f.url }
    $tag  = if ($f.oversize) { ' <span class="big">20MB+</span>' } else { '' }
    $safe = [System.Security.SecurityElement]::Escape($url)
    "<tr><td class=""p"">$($f.path)$tag</td><td class=""s"">$($f.sizeMB)</td><td><button onclick=""cp(this,'$safe')"">Copy</button> <a href=""$safe"" target=""_blank"">open</a></td><td class=""u"" id=""u$(($rows.Count))"">$safe</td></tr>"
}

$html = @"
<!doctype html>
<html lang="hi"><head><meta charset="utf-8">
<title>Romo asset URLs</title>
<style>
 body{font:14px/1.5 system-ui,Segoe UI,sans-serif;background:#111418;color:#e6e9ef;margin:0;padding:24px}
 h1{font-size:18px;margin:0 0 4px}
 p.sub{color:#8b94a3;margin:0 0 16px;font-size:13px}
 input{width:100%;max-width:520px;padding:10px 12px;border-radius:8px;border:1px solid #2b3138;background:#171b21;color:#e6e9ef;font-size:14px;margin-bottom:16px}
 table{border-collapse:collapse;width:100%}
 th,td{text-align:left;padding:6px 10px;border-bottom:1px solid #232a32;vertical-align:top}
 th{color:#8b94a3;font-size:12px;text-transform:uppercase;letter-spacing:.04em}
 td.p{font-family:ui-monospace,Consolas,monospace;font-size:12.5px}
 td.s{color:#8b94a3;text-align:right;white-space:nowrap}
 td.u{font-family:ui-monospace,Consolas,monospace;font-size:11px;color:#5d6775;word-break:break-all;max-width:520px}
 button{background:#2f7d4f;color:#fff;border:0;padding:5px 12px;border-radius:6px;cursor:pointer;font-size:12px}
 button:active{background:#256640}
 a{color:#6ea8ff;font-size:12px;margin-left:6px}
 .big{background:#5a3a12;color:#ffc46b;font-size:10px;padding:1px 6px;border-radius:4px;margin-left:6px}
 .ok{color:#4ade80;font-size:12px;margin-left:8px}
 @media(max-width:760px){td.u{display:none}}
</style></head><body>
<h1>Romo Party asset URLs</h1>
<p class="sub">$(($data.count)) files &middot; $(($data.totalMB)) MB &middot; base <code>$($data.jsdelivr)</code> &middot; naam se search karo, phir <b>Copy</b></p>
<input id="q" placeholder="file ka naam likho... (jaise rank_1, dragon, podium)" autofocus>
<table><thead><tr><th>File</th><th>MB</th><th></th><th>URL</th></tr></thead>
<tbody id="tb">
$($rows -join "`n")
</tbody></table>
<script>
 const q=document.getElementById('q'), tb=document.getElementById('tb');
 q.addEventListener('input',()=>{ const v=q.value.toLowerCase();
   for (const tr of tb.rows) tr.style.display = tr.cells[0].textContent.toLowerCase().includes(v) ? '' : 'none'; });
 async function cp(btn,url){
   try { await navigator.clipboard.writeText(url); }
   catch(e){ const t=document.createElement('textarea'); t.value=url; document.body.appendChild(t); t.select(); document.execCommand('copy'); t.remove(); }
   const old=btn.textContent; btn.textContent='Copied ✓'; btn.classList.add('ok');
   setTimeout(()=>{ btn.textContent=old; },1200);
 }
</script></body></html>
"@

Set-Content -Path $Out -Value $html -Encoding UTF8
Write-Host "banaya: $Out  ($(($files.Count)) files)"
