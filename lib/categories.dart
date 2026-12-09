import 'package:flutter/material.dart';
import 'package:simple_icons/simple_icons.dart';

import 'l10n/labels.dart';
import 'theme/app_theme.dart';

/// Harcama kategorisi. [id] kayıtlarda saklanan Türkçe kimliktir
/// ("Market"); ekranda [categoryLabel] ile çevrilir.
class SpendCategory {
  const SpendCategory(this.id, this.icon, this.light, this.dark, {this.pickable = true});

  final String id;
  final IconData icon;
  final Color light;
  final Color dark;

  /// Harcama eklerken seçilebilir mi ("Maaş" eski kayıtlar için durur).
  final bool pickable;

  List<Color> get colors => [light, dark];

  /// Grafikler için tek renk.
  Color get color => Color.lerp(light, dark, 0.45)!;
}

abstract final class SpendCategories {
  static const List<SpendCategory> all = [
    SpendCategory('Market', VIcons.shoppingCart, Color(0xFF34D399), Color(0xFF059669)),
    SpendCategory('Yemek', VIcons.forkKnife, Color(0xFFFDBA74), Color(0xFFEA580C)),
    SpendCategory('Kahve', VIcons.coffee, Color(0xFFD6A77A), Color(0xFF8B5A2B)),
    SpendCategory('Ulaşım', VIcons.bus, Color(0xFF67E8F9), Color(0xFF0891B2)),
    SpendCategory('Yakıt', VIcons.gasPump, Color(0xFF94A3B8), Color(0xFF475569)),
    SpendCategory('Fatura', VIcons.lightning, Color(0xFFF9A8D4), Color(0xFFDB2777)),
    SpendCategory('Kira', VIcons.key, Color(0xFFA5B4FC), Color(0xFF4F46E5)),
    SpendCategory('Abonelik', VIcons.arrowsClockwise, Color(0xFFC4B5FD), Color(0xFF7C3AED)),
    SpendCategory('Sağlık', VIcons.heartbeat, Color(0xFFFCA5A5), Color(0xFFDC2626)),
    SpendCategory('Eğlence', VIcons.filmStrip, Color(0xFFF0ABFC), Color(0xFFC026D3)),
    SpendCategory('Giyim', VIcons.tShirt, Color(0xFF7DD3FC), Color(0xFF2563EB)),
    SpendCategory('Eğitim', VIcons.graduationCap, Color(0xFFFCD34D), Color(0xFFD97706)),
    SpendCategory('Seyahat', VIcons.airplaneTilt, Color(0xFF5EEAD4), Color(0xFF0F766E)),
    SpendCategory('Hediye', VIcons.gift, Color(0xFFFDA4AF), Color(0xFFE11D48)),
    SpendCategory('Maaş', VIcons.briefcase, Color(0xFF6EE7B7), Color(0xFF047857), pickable: false),
    SpendCategory('Diğer', VIcons.squaresFour, Color(0xFF9CA3AF), Color(0xFF4B5563)),
  ];

  static List<SpendCategory> get pickable => all.where((c) => c.pickable).toList();

  static SpendCategory of(String? id) =>
      all.firstWhere((c) => c.id == id, orElse: () => all.last);
}

/// Tanınan bir hizmetin logosu (Spotify, Netflix…).
class BrandMark {
  const BrandMark(this.icon, this.background, {this.foreground = Colors.white});

  final IconData icon;
  final Color background;
  final Color foreground;
}

/// Harcama notu ya da adı tanınan bir hizmeti içeriyorsa logosu.
BrandMark? brandFor(String? text) {
  if (text == null || text.trim().isEmpty) return null;
  final String t = text.toLowerCase().replaceAll(' ', '');
  for (final (keys, mark) in _brands) {
    for (final k in keys) {
      if (t.contains(k)) return mark;
    }
  }
  return null;
}

const Color _ink = Color(0xFF1C1C1E);

const List<(List<String>, BrandMark)> _brands = [
  (['spotify'], BrandMark(SimpleIcons.spotify, Color(0xFF1DB954))),
  (['netflix'], BrandMark(SimpleIcons.netflix, Color(0xFF111111), foreground: Color(0xFFE50914))),
  (['youtubemusic'], BrandMark(SimpleIcons.youtubemusic, Color(0xFFFF0000))),
  (['youtube'], BrandMark(SimpleIcons.youtube, Color(0xFFFF0000))),
  (['applemusic'], BrandMark(SimpleIcons.applemusic, Color(0xFFFA243C))),
  (['appletv'], BrandMark(SimpleIcons.appletv, _ink)),
  (['icloud'], BrandMark(SimpleIcons.icloud, Color(0xFF3693F3))),
  (['apple'], BrandMark(SimpleIcons.apple, _ink)),
  (['hbomax', 'hbo'], BrandMark(SimpleIcons.hbomax, Color(0xFF2C1A85))),
  (['paramount'], BrandMark(SimpleIcons.paramountplus, Color(0xFF0064FF))),
  (['playstation', 'psplus'], BrandMark(SimpleIcons.playstation, Color(0xFF0070D1))),
  (['steam'], BrandMark(SimpleIcons.steam, Color(0xFF171A21))),
  (['twitch'], BrandMark(SimpleIcons.twitch, Color(0xFF9146FF))),
  (['tidal'], BrandMark(SimpleIcons.tidal, _ink)),
  (['deezer'], BrandMark(SimpleIcons.deezer, Color(0xFFA238FF))),
  (['dropbox'], BrandMark(SimpleIcons.dropbox, Color(0xFF0061FF))),
  (['notion'], BrandMark(SimpleIcons.notion, _ink)),
  (['figma'], BrandMark(SimpleIcons.figma, _ink)),
  (['github'], BrandMark(SimpleIcons.github, _ink)),
  (['claude'], BrandMark(SimpleIcons.claude, Color(0xFFD97757))),
  (['googledrive', 'googleone'], BrandMark(SimpleIcons.googledrive, Color(0xFF1A73E8))),
  (['duolingo'], BrandMark(SimpleIcons.duolingo, Color(0xFF58CC02))),
  (['audible'], BrandMark(SimpleIcons.audible, Color(0xFFF8991C))),
  (['tinder'], BrandMark(SimpleIcons.tinder, Color(0xFFFF4458))),
  (['uber'], BrandMark(SimpleIcons.uber, _ink)),
  (['starbucks'], BrandMark(SimpleIcons.starbucks, Color(0xFF006241))),
  (['mcdonald'], BrandMark(SimpleIcons.mcdonalds, Color(0xFFDA291C), foreground: Color(0xFFFFC72C))),
  (['burgerking'], BrandMark(SimpleIcons.burgerking, Color(0xFFD62300))),
  (['shell'], BrandMark(SimpleIcons.shell, Color(0xFFFFD500), foreground: Color(0xFFDD1D21))),
  (['thy', 'turkishairlines', 'türkhavayolları'], BrandMark(SimpleIcons.turkishairlines, Color(0xFFC70A0C))),
  (['pegasus'], BrandMark(SimpleIcons.pegasusairlines, Color(0xFFFDC43E), foreground: Color(0xFF3B2A00))),
];

/// Harcama satırının kare simgesi: tanınan hizmetse logosu, değilse kategori.
class SpendTile extends StatelessWidget {
  const SpendTile({super.key, required this.categoryId, this.note, this.size = 40});

  final String? categoryId;
  final String? note;
  final double size;

  @override
  Widget build(BuildContext context) {
    final BrandMark? brand = brandFor(note);
    if (brand != null) {
      return VTile(
        icon: brand.icon,
        colors: [Color.lerp(brand.background, Colors.white, 0.08)!, brand.background],
        iconColor: brand.foreground,
        size: size,
        iconScale: 0.5,
      );
    }
    final cat = SpendCategories.of(categoryId);
    return VTile(icon: cat.icon, colors: cat.colors, size: size);
  }
}

/// Harcama satırının başlığı: not varsa not, yoksa kategori adı.
String spendTitle(AppLocalizations l, Map item) {
  final String note = (item['note'] ?? '').toString().trim();
  return note.isNotEmpty ? note : categoryLabel(l, (item['category'] ?? 'Diğer').toString());
}
