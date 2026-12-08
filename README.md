# romeo-assets — Romo Party assets

Romo Party app ke remote assets ka CDN repo. Yahan se directly URL ban jaata hai —
app ke andar `.svga` / `.png` bundle karne ki zaroorat nahi.

> **Naam badalta raha hai:** `romo-party-assets` → `chinuod` → **`romeo-assets`**.
> Purane naam GitHub redirect karta hai, par CDN URLs par bharosa mat karo.
> Local folder ka naam abhi bhi `romo-party-assets` hai — usse koi farq nahi padta.

## URL ka rule (ek hi rule, yaad rakhna)

```
https://cdn.jsdelivr.net/gh/prasantchandra16-stack/romeo-assets@main/<path>
```

Aur `<path>` = app ke asset path se sirf `assets/` hata do.

| Flutter me path | CDN URL |
|---|---|
| `assets/vip/vip_1_camel_card.svga` | `https://cdn.jsdelivr.net/gh/prasantchandra16-stack/romeo-assets@main/vip/vip_1_camel_card.svga` |
| `assets/vip/vip_4_eagle_tag.png` | `https://cdn.jsdelivr.net/gh/prasantchandra16-stack/romeo-assets@main/vip/vip_4_eagle_tag.png` |
| `assets/frames/rank_1.svga` | `https://cdn.jsdelivr.net/gh/prasantchandra16-stack/romeo-assets@main/frames/rank_1.svga` |

Code me kabhi URL hardcode na karo — `lib/asset_cdn.dart` ka `RomoCdn.svga()` /
`RomoCdn.img()` use karo. Username/repo ek hi jagah badalna padta hai.

## Folder structure

```
romeo-assets/        # GitHub repo (local folder: romo-party-assets)
├── vip/            # assets/vip/ ka flat mirror — 389 files, 241 MB
├── frames/         # rank / level frames (rank_1.svga ...)
├── podiums/        # podium art
├── backgrounds/    # room / page backgrounds
├── lib/asset_cdn.dart
├── urls.md         # har file ka poora URL (human)
├── urls.json       # har file ka poora URL (script/config)
└── tools/
    ├── make-manifest.ps1   # urls.md / urls.json regenerate (saare folders scan)
    ├── stage-assets.ps1    # vipzip se files vip/ me copy
    ├── login-and-push.ps1  # browser login + repo create + push
    └── push-in-batches.ps1 # slow upload par 12 MB batches me push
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
vip/vip_4_eagle_entry_effect.svga     20.41 MB
vip/vip_6_lion_entry_effect.svga      20.20 MB
vip/vip_7_phoenix_entry_effect.svga   22.70 MB
vip/vip_8_dragon_entry_effect.svga    26.21 MB
```

Ye 4 files `RomoCdn.svga()` automatically `raw.githubusercontent.com` se leta hai
(CDN cache nahi, par chalega). Permanent fix chahiye to SVGA export kam quality
par dobara karo — target **< 18 MB**.

## Cache

`@main` par jsDelivr stale content deta hai (kuch ghante). Asset replace karne ke
baad turant nahi badlega. Turant chahiye to `@main` ki jagah commit sha use karo:

```
.../romeo-assets@a1b2c3d9/vip/vip_1_camel_card.svga
```

## Naya asset add karna

1. File ko sahi folder me daalo (`frames/`, `vip/`, ...) — naam **lowercase, bina space**
2. Manifest regenerate: `.\tools\make-manifest.ps1 -User prasantchandra16-stack`
3. Commit + push (`tools\push-in-batches.ps1` chhote payload ke liye)
4. App side par kuch nahi karna — URL khud ban jaata hai

### GitHub web se upload (chhoti files, 25 MB tak)

Repo → folder kholo → **Add file → Upload files** → commit to `main`.
Text file (`.md`, `.json`) ke liye **Create new file** — slash `/` likhne par folder ban jaata hai.
Binary (`.png`, `.svga`) **Create new file** se nahi banti, sirf upload hoti hain.

## Quick start (naye machine par)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\login-and-push.ps1
```

Browser login (`gh auth login --web`) → repo create → push → URL verify.

Portable tools (installer nahi chahiye):

```
tools\git-portable\cmd\git.exe     # git 2.56.1
tools\gh-portable\bin\gh.exe       # GitHub CLI 2.106.1
```

> Is machine par GitHub Desktop ka installer chalta nahi (Squirrel `exit -1`),
> isliye portable raasta use kiya gaya hai. `.\tools\x.ps1` seedha chalane par
> "running scripts is disabled" aayega — `powershell -ExecutionPolicy Bypass -File` use karo.

## Flutter me use karna

`lib/asset_cdn.dart` app ke `lib/` me copy karo, phir:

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

`pubspec.yaml` se `assets/vip/` line hatane se APK size ~50 MB kam ho jaata hai
(241 MB assets ab server par hain).
