/// Romo Party remote assets -> CDN URL helper.
///
/// Rule: app ka asset path lo, `assets/` hata do, base URL aage laga do.
///
///   RomoCdn.svga('assets/vip/vip_1_camel_card.svga')
///   // -> https://cdn.jsdelivr.net/gh/<user>/romo-party-assets@main/vip/vip_1_camel_card.svga
///
/// Sirf [user] badalna hota hai. Repo/folder structure same rehna chahiye.
library romo_assets;

class RomoCdn {
  RomoCdn._();

  /// 👇 yahi ek jagah edit karo
  static const String user = 'prasantchandra16-stack';
  static const String repo = 'romo-party-assets';

  /// `main` = latest. Production me commit sha / tag pin karna better hai
  /// (jsDelivr branch ko cache karta hai, naya asset turant nahi milta).
  static const String ref = 'main';

  static String get jsdelivrBase =>
      'https://cdn.jsdelivr.net/gh/$user/$repo@$ref/';

  /// Fallback: CDN cache nahi, par 20 MB limit bhi nahi.
  static String get rawBase =>
      'https://raw.githubusercontent.com/$user/$repo/$ref/';

  /// jsDelivr 20 MB se bada file serve nahi karta — ye log `rawBase` se jaate hain.
  /// (urls.json ke `oversize` field se generated)
  static const Set<String> oversize = <String>{
    'vip_4_eagle_entry_effect.svga',
    'vip_6_lion_entry_effect.svga',
    'vip_7_phoenix_entry_effect.svga',
    'vip_8_dragon_entry_effect.svga',
  };

  /// Kisi bhi asset ka full URL.
  static String url(String path, {bool forceRaw = false}) {
    final rel = _normalize(path);
    final useRaw = forceRaw || oversize.contains(_leaf(rel));
    return '${useRaw ? rawBase : jsdelivrBase}$rel';
  }

  /// `vip_1_camel_card.svga` -> `vip/vip_1_camel_card.svga`
  static String svga(String name) => url('vip/${_leaf(_normalize(name))}');

  /// `vip_1_camel_tag.png` -> `vip/vip_1_camel_tag.png`
  static String img(String name) => url('vip/${_leaf(_normalize(name))}');

  static String audio(String name) => url('vip/${_leaf(_normalize(name))}');

  /// `assets/vip/x.png`, `/vip/x.png`, `vip/x.png` — sab same treat hote hain.
  static String _normalize(String path) => path
      .replaceAll('\\', '/')
      .replaceFirst(RegExp(r'^/+'), '')
      .replaceFirst(RegExp(r'^assets/'), '');

  static String _leaf(String rel) {
    final i = rel.lastIndexOf('/');
    return i < 0 ? rel : rel.substring(i + 1);
  }
}
