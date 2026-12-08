# chinuod — Romo Party assets

Romo Party app ke remote assets ka CDN repo. Yahan se directly URL ban jaata hai —
app ke andar `.svga` / `.png` bundle karne ki zaroorat nahi.

## URL ka rule (ek hi rule, yaad rakhna)

```
https://cdn.jsdelivr.net/gh/<USERNAME>/chinuod@main/<path>
```

Aur `<path>` = app ke asset path se sirf `assets/` hata do.

| Flutter me path | CDN URL |
|---|---|
| `assets/vip/vip_1_camel_card.svga` | `https://cdn.jsdelivr.net/gh/<USERNAME>/chinuod@main/vip/vip_1_camel_card.svga` |
| `assets/vip/vip_4_eagle_tag.png` | `https://cdn.jsdelivr.net/gh/<USERNAME>/chinuod@main/vip/vip_4_eagle_tag.png` |
| `assets/frames/rank_1.svga` | `https://cdn.jsdelivr.net/gh/<USERNAME>/chinuod@main/frames/rank_1.svga` |

Code me kabhi URL hardcode na karo — `lib/asset_cdn.dart` ka `RomoCdn.svga()` /
`RomoCdn.img()` use karo. Username ek hi jagah (`RomoCdn.user`) badalna padega.

## Folder structure

```
chinuod/            # repo ka naam chinuod hai (local folder: romo-party-assets)
├── vip/            # assets/vip/ ka flat mirror — 389 files, 241 MB
├── frames/         # future: rank/level frames (rank_1.svga ...)
├── podiums/        # future: podium art
├── backgrounds/    # future: room / page backgrounds
├── lib/asset_cdn.dart
├── urls.md         # har file ka poora URL (human)
├── urls.json       # har file ka poora URL (script/config ke liye)
└── tools/
    ├── stage-assets.ps1    # vipzip se files yahan copy karta hai
    └── make-manifest.ps1   # urls.md / urls.json regenerate karta hai
```

`vip/` flat kyun hai? Kyunki app me path already `assets/vip/vip_1_*.png` hai —
flat rakhne se mapping 1:1 rehti hai aur koi lookup table nahi chahiye.

## Limits — ye zaroor padho

| Cheez | Limit | Matlab |
|---|---|---|
| jsDelivr per file | **20 MB** | Isse bada file 403 dega |
| GitHub per file | 100 MB | Usse bada push hi reject |
| GitHub per file (web upload) | 25 MB | Browser se bada file upload nahi hota |
| Repo total | ~1 GB recommended | 241 MB theek hai |

**20 MB se bade jo files hain (jsDelivr par kaam nahi karengi):**

```
vip_4_eagle_entry_effect.svga     20.41 MB
vip_6_lion_entry_effect.svga      20.20 MB
vip_7_phoenix_entry_effect.svga   22.70 MB
vip_8_dragon_entry_effect.svga    26.21 MB
```

Ye 4 files `RomoCdn.svga()` automatically `raw.githubusercontent.com` se leta hai
(CDN cache nahi, par chalega). Permanent fix chahiye to SVGA export kam quality
par dobara karo — target **< 18 MB**.

## Cache

`@main` par jsDelivr stale content deta hai (kuch ghante). Asset replace karne ke
baad turant nahi badlega. Turant chahiye to `@main` ki jagah commit sha use karo:

```
.../chinuod@a1b2c3d9/vip/vip_1_camel_card.svga
```

## Quick start (ek hi command, koi token nahi)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\login-and-push.ps1
```

Script khud: browser login karwayega (8-digit code) → account pata karega → repo banayega →
389 assets copy karega → manifest regenerate karega → commit → push → phir ek URL curl karke verify karega.

Installer ki zaroorat nahi — sab portable hai:

```
tools\git-portable\cmd\git.exe        # git 2.56.1
tools\gh-portable\bin\gh.exe          # GitHub CLI 2.106.1 (browser login ke liye)
```

> Is machine par GitHub Desktop ka installer chalta hi nahi (Squirrel installer bina error
> exit ho jaata hai), isliye ye portable raasta banaya gaya hai.

Agar private repo chahiye: `-Visibility private` — par phir jsDelivr/raw URLs kaam nahi karenge
(dekho "Limits" section).

### Alternative: token ke saath (browser login nahi chahiye)

```powershell
# token: https://github.com/settings/tokens?type=beta  ->  Contents: Read and write
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\push-to-github.ps1
```

Token sirf memory me rehta hai, kisi file me save nahi hota.

### Agar system me git nahi hai

Is machine par `git` installed nahi tha, isliye portable Git yahan rakha hai:

```
tools\git-portable\cmd\git.exe      # git 2.56.1, koi installer nahi
```

`push-to-github.ps1` isi ko khud dhoondh leta hai. Manual karna ho to:

```powershell
$git = '..\tools\git-portable\cmd\git.exe'
& $git clone https://github.com/YOUR_USERNAME/chinuod.git
```

> `.\tools\x.ps1` seedha chalane par "running scripts is disabled" aayega — isliye
> `powershell -ExecutionPolicy Bypass -File` use karo.

### Sirf assets stage karna ho (push ke bina)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\stage-assets.ps1 -User YOUR_USERNAME
```

## Naya asset add karne ka tareeqa

1. File ko sahi folder me daalo (`vip/`, `frames/`, ...) — naam me space/mixed-case nahi
2. `tools/make-manifest.ps1` chalao (URL list update ho jaayegi)
3. `git add . && git commit -m "add: <naam>" && git push`
4. App side par kuch nahi karna — URL khud ban jaata hai

## Flutter me use karna

`lib/asset_cdn.dart` app ke `lib/` me copy karo, `assets/vip/...` ki jagah:

```dart
// pehle
Image.asset('assets/vip/vip_4_eagle_tag.png')
// baad me
Image.network(RomoCdn.img('vip_4_eagle_tag.png'))

// pehle
SVGAElement(asset: 'assets/vip/vip_1_camel_card.svga')
// baad me
SVGAElement(asset: RomoCdn.svga('vip_1_camel_card.svga'))
```

`pubspec.yaml` se `assets/vip/` line hatane se APK size ~50 MB kam ho jaayega
(241 MB assets ab server par hain).
