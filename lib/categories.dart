import 'theme/system_symbol.dart';
import 'package:flutter/material.dart';
import 'package:simple_icons/simple_icons.dart';

import 'l10n/labels.dart';
import 'theme/app_theme.dart';

/// Harcama kategorisi. [id] kayıtlarda saklanan Türkçe kimliktir
/// ("Market"); ekranda [categoryLabel] ile çevrilir.
class SpendCategory {
  const SpendCategory(this.id, this.icon, this.color, {this.pickable = true});

  final String id;
  final IconData icon;

  /// Simge kutusu ve grafikler.
  final Color color;

  /// Harcama eklerken seçilebilir mi ("Maaş" eski kayıtlar için durur).
  final bool pickable;
}

abstract final class SpendCategories {
  static const List<SpendCategory> all = [
    SpendCategory('Market', VIcons.shoppingCart, Color(0xFF34A853)),
    SpendCategory('Yemek', VIcons.forkKnife, Color(0xFFF08A24)),
    SpendCategory('Kahve', VIcons.coffee, Color(0xFF8E6E53)),
    SpendCategory('Ulaşım', VIcons.bus, Color(0xFF1593B0)),
    SpendCategory('Yakıt', VIcons.gasPump, Color(0xFF5A6270)),
    SpendCategory('Fatura', VIcons.lightning, Color(0xFFD89B00)),
    SpendCategory('Kira', VIcons.key, Color(0xFF5856D6)),
    SpendCategory('Abonelik', VIcons.arrowsClockwise, Color(0xFF8A5CF0)),
    SpendCategory('Sağlık', VIcons.heartbeat, Color(0xFFE5483F)),
    SpendCategory('Eğlence', VIcons.filmStrip, Color(0xFFC44FD6)),
    SpendCategory('Giyim', VIcons.tShirt, Color(0xFF3A82F7)),
    SpendCategory('Eğitim', VIcons.graduationCap, Color(0xFFB7742B)),
    SpendCategory('Seyahat', VIcons.airplaneTilt, Color(0xFF0E9384)),
    SpendCategory('Hediye', VIcons.gift, Color(0xFFE8467C)),
    SpendCategory('Maaş', VIcons.briefcase, Color(0xFF2E9E5B), pickable: false),
    SpendCategory('Diğer', VIcons.squaresFour, Color(0xFF8E8E93)),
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
        color: brand.background,
        iconColor: brand.foreground,
        size: size,
        iconScale: 0.5,
      );
    }
    final cat = SpendCategories.of(categoryId);
    return CategoryTile(cat, size: size);
  }
}

/// Harcama satırının başlığı: not varsa not, yoksa kategori adı.
String spendTitle(AppLocalizations l, Map item) {
  final String note = (item['note'] ?? '').toString().trim();
  return note.isNotEmpty ? note : categoryLabel(l, (item['category'] ?? 'Diğer').toString());
}

class CategoryTile extends StatelessWidget {
  const CategoryTile(this.category, {super.key, this.size = 44});
  final SpendCategory category;
  final double size;
  static const symbols = {
    'Market': 'cart', 'Yemek': 'fork.knife', 'Kahve': 'cup.and.saucer',
    'Ulaşım': 'bus', 'Yakıt': 'fuelpump', 'Fatura': 'bolt',
    'Kira': 'key', 'Abonelik': 'arrow.triangle.2.circlepath',
    'Sağlık': 'heart.text.square', 'Eğlence': 'film', 'Giyim': 'tshirt',
    'Eğitim': 'graduationcap', 'Seyahat': 'airplane', 'Hediye': 'gift',
    'Maaş': 'briefcase', 'Diğer': 'square.grid.2x2',
  };

  @override
  Widget build(BuildContext context) {
    final dark = context.vc.isDark;
    final tone = category.id == 'Yemek' ? const Color(0xFF66AC37) : category.color;
    final ink = Color.lerp(tone, dark ? Colors.white : Colors.black, dark ? .42 : .34)!;
    return Container(width: size, height: size, alignment: Alignment.center,
      decoration: BoxDecoration(color: tone.withValues(alpha: dark ? .19 : .13),
        borderRadius: BorderRadius.circular(size * .31)),
      child: SystemSymbol(symbols[category.id], category.icon, size: size * .52, color: ink));
  }
}
