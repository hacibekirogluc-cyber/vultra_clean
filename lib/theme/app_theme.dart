import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Vultra tasarım sistemi.
///
/// Gündüz: açık, ferah finans arayüzü — beyaz kartlar, lacivert yazı, elektrik
/// moru vurgu, hap düğmeler, mavi tonlu yumuşak gölgeler, eğik renk geçişli başlık.
/// Gece: derin siyah katmanlar — gölge yerine 1px ince kenarlık, tek vurgu rengi
/// çivit moru, sıkı ve sakin yüzeyler.
///
/// Ekranlar renk yazmaz; her şey `context.vc` üzerinden okunur.
@immutable
class VColors extends ThemeExtension<VColors> {
  const VColors({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.raised,
    required this.border,
    required this.borderStrong,
    required this.text,
    required this.textMuted,
    required this.textSubtle,
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.heroGradient,
    required this.shadow,
    required this.buttonRadius,
  });

  final bool isDark;

  /// Sayfa zemini.
  final Color bg;

  /// Kart yüzeyi.
  final Color surface;

  /// Kart içindeki ikinci katman (giriş alanı, seçim kutusu, ızgara hücresi).
  final Color surfaceAlt;

  /// Sayfanın üstünde yüzen katman (alt menü, alt sayfa, diyalog).
  final Color raised;

  final Color border;
  final Color borderStrong;

  final Color text;
  final Color textMuted;
  final Color textSubtle;

  final Color accent;
  final Color accentSoft;
  final Color onAccent;

  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;

  /// Gündüz modunda başlıktaki eğik renk geçişi; gece modunda null (düz zemin).
  final List<Color>? heroGradient;

  /// Kart gölgesi; gece modunda boş (kenarlık yeterli).
  final List<BoxShadow> shadow;

  /// Gündüz hap düğme, gece köşeli düğme.
  final double buttonRadius;

  static const light = VColors(
    isDark: false,
    bg: Color(0xFFF6F9FC),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF6F9FC),
    raised: Color(0xFFFFFFFF),
    border: Color(0xFFE3E8EE),
    borderStrong: Color(0xFFA8C3DE),
    text: Color(0xFF0D253D),
    textMuted: Color(0xFF273951),
    textSubtle: Color(0xFF64748D),
    accent: Color(0xFF533AFD),
    accentSoft: Color(0x14533AFD),
    onAccent: Color(0xFFFFFFFF),
    success: Color(0xFF0E9F6E),
    successSoft: Color(0x1A0E9F6E),
    warning: Color(0xFFC2700A),
    warningSoft: Color(0x1AC2700A),
    danger: Color(0xFFEA2261),
    dangerSoft: Color(0x14EA2261),
    heroGradient: [Color(0xFF533AFD), Color(0xFF665EFD), Color(0xFFF96BEE), Color(0xFFEA2261)],
    shadow: [
      BoxShadow(color: Color(0x1A003770), blurRadius: 24, offset: Offset(0, 8), spreadRadius: -8),
      BoxShadow(color: Color(0x0D000000), blurRadius: 4, offset: Offset(0, 1)),
    ],
    buttonRadius: 999,
  );

  static const dark = VColors(
    isDark: true,
    bg: Color(0xFF010102),
    surface: Color(0xFF0F1011),
    surfaceAlt: Color(0xFF141516),
    raised: Color(0xFF191A1B),
    border: Color(0xFF23252A),
    borderStrong: Color(0xFF34343A),
    text: Color(0xFFF7F8F8),
    textMuted: Color(0xFFD0D6E0),
    textSubtle: Color(0xFF8A8F98),
    accent: Color(0xFF5E6AD2),
    accentSoft: Color(0x265E6AD2),
    onAccent: Color(0xFFFFFFFF),
    success: Color(0xFF27A644),
    successSoft: Color(0x1F27A644),
    warning: Color(0xFFF2C94C),
    warningSoft: Color(0x1FF2C94C),
    danger: Color(0xFFEB5757),
    dangerSoft: Color(0x1FEB5757),
    heroGradient: null,
    shadow: [],
    buttonRadius: 8,
  );

  /// Kart: yüzey + kenarlık + (gündüz) gölge.
  BoxDecoration card({double radius = VRadius.card, Color? color}) => BoxDecoration(
        color: color ?? surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border),
        boxShadow: shadow,
      );

  /// Kart içi ikinci katman kutusu.
  BoxDecoration inset({double radius = VRadius.sm}) => BoxDecoration(
        color: surfaceAlt,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border),
      );

  /// Renkli küçük rozet zemini (durum etiketleri, ikon kutuları).
  BoxDecoration tint(Color c, {double radius = VRadius.sm}) => BoxDecoration(
        color: c.withValues(alpha: isDark ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(radius),
      );

  @override
  VColors copyWith() => this;

  @override
  VColors lerp(ThemeExtension<VColors>? other, double t) {
    if (other is! VColors) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return VColors(
      isDark: t < 0.5 ? isDark : other.isDark,
      bg: c(bg, other.bg),
      surface: c(surface, other.surface),
      surfaceAlt: c(surfaceAlt, other.surfaceAlt),
      raised: c(raised, other.raised),
      border: c(border, other.border),
      borderStrong: c(borderStrong, other.borderStrong),
      text: c(text, other.text),
      textMuted: c(textMuted, other.textMuted),
      textSubtle: c(textSubtle, other.textSubtle),
      accent: c(accent, other.accent),
      accentSoft: c(accentSoft, other.accentSoft),
      onAccent: c(onAccent, other.onAccent),
      success: c(success, other.success),
      successSoft: c(successSoft, other.successSoft),
      warning: c(warning, other.warning),
      warningSoft: c(warningSoft, other.warningSoft),
      danger: c(danger, other.danger),
      dangerSoft: c(dangerSoft, other.dangerSoft),
      heroGradient: t < 0.5 ? heroGradient : other.heroGradient,
      shadow: t < 0.5 ? shadow : other.shadow,
      buttonRadius: t < 0.5 ? buttonRadius : other.buttonRadius,
    );
  }
}

/// Köşe yarıçapları: 6–12 aralığında sıkı, kartlar 12.
abstract final class VRadius {
  static const double xs = 6;
  static const double sm = 8;
  static const double md = 10;
  static const double card = 12;
  static const double sheet = 16;
}

/// Boşluk ölçeği (4'ün katları).
abstract final class VSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Yazı stilleri. Tek yazı tipi (Inter); para ve sayılar eşit genişlikli rakamla.
abstract final class VText {
  static const _tnum = [FontFeature.tabularFigures()];

  /// Büyük tutar / sayfa başlığı. Gündüz ince (300), gece orta kalınlık.
  static TextStyle display(VColors c, {double size = 32}) => TextStyle(
        fontSize: size,
        height: 1.1,
        letterSpacing: c.isDark ? -size * 0.025 : -size * 0.02,
        fontWeight: c.isDark ? FontWeight.w600 : FontWeight.w300,
        color: c.text,
        fontFeatures: _tnum,
      );

  static TextStyle title(VColors c, {double size = 20}) => TextStyle(
        fontSize: size,
        height: 1.2,
        letterSpacing: -0.4,
        fontWeight: FontWeight.w600,
        color: c.text,
      );

  static TextStyle heading(VColors c) => TextStyle(
        fontSize: 15,
        height: 1.3,
        letterSpacing: -0.2,
        fontWeight: FontWeight.w600,
        color: c.text,
      );

  static TextStyle body(VColors c, {Color? color, FontWeight weight = FontWeight.w400}) => TextStyle(
        fontSize: 14,
        height: 1.4,
        fontWeight: weight,
        color: color ?? c.text,
      );

  static TextStyle label(VColors c, {Color? color}) => TextStyle(
        fontSize: 13,
        height: 1.3,
        fontWeight: FontWeight.w500,
        color: color ?? c.textMuted,
      );

  static TextStyle caption(VColors c, {Color? color}) => TextStyle(
        fontSize: 12,
        height: 1.3,
        fontWeight: FontWeight.w400,
        color: color ?? c.textSubtle,
      );

  /// Küçük büyük harfli bölüm başlığı ("ÖZET", "YAKLAŞAN").
  static TextStyle overline(VColors c) => TextStyle(
        fontSize: 11,
        letterSpacing: 0.8,
        fontWeight: FontWeight.w600,
        color: c.textSubtle,
      );

  /// Para/sayı: eşit genişlikli rakamlar.
  static TextStyle amount(VColors c, {double size = 15, Color? color, FontWeight? weight}) => TextStyle(
        fontSize: size,
        height: 1.2,
        letterSpacing: -0.2,
        fontWeight: weight ?? FontWeight.w600,
        color: color ?? c.text,
        fontFeatures: _tnum,
      );
}

extension VThemeContext on BuildContext {
  VColors get vc => Theme.of(this).extension<VColors>() ?? VColors.light;
}

/// Tema seçimi: sistem / gündüz / gece. Tercih cihazda saklanır.
class ThemeController extends ValueNotifier<ThemeMode> {
  ThemeController._() : super(ThemeMode.system);
  static final ThemeController instance = ThemeController._();

  static const _key = 'theme_mode';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    value = switch (prefs.getString(_key)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> set(ThemeMode mode) async {
    value = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, mode.name);
  }
}

abstract final class VTheme {
  static ThemeData light() => _build(VColors.light, Brightness.light);
  static ThemeData dark() => _build(VColors.dark, Brightness.dark);

  static ThemeData _build(VColors c, Brightness b) {
    final base = ThemeData(brightness: b, useMaterial3: true);
    final text = GoogleFonts.interTextTheme(base.textTheme).apply(
      bodyColor: c.text,
      displayColor: c.text,
    );
    final scheme = ColorScheme(
      brightness: b,
      primary: c.accent,
      onPrimary: c.onAccent,
      primaryContainer: c.accentSoft,
      onPrimaryContainer: c.accent,
      secondary: c.accent,
      onSecondary: c.onAccent,
      error: c.danger,
      onError: Colors.white,
      surface: c.surface,
      onSurface: c.text,
      onSurfaceVariant: c.textMuted,
      surfaceContainerLowest: c.bg,
      surfaceContainerLow: c.surface,
      surfaceContainer: c.surface,
      surfaceContainerHigh: c.raised,
      surfaceContainerHighest: c.surfaceAlt,
      outline: c.borderStrong,
      outlineVariant: c.border,
    );
    final btnShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(c.buttonRadius));
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(VRadius.sm),
      // Stripe: giriş alanında daha soğuk kenarlık; Linear: ince çizgi.
      borderSide: BorderSide(color: c.isDark ? c.border : c.borderStrong),
    );

    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: c.bg,
      canvasColor: c.bg,
      textTheme: text,
      primaryTextTheme: text,
      extensions: [c],
      splashFactory: InkSparkle.splashFactory,
      dividerColor: c.border,
      dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: c.textMuted, size: 20),
      appBarTheme: AppBarTheme(
        backgroundColor: c.bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: c.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: GoogleFonts.inter(textStyle: VText.title(c, size: 18)),
        iconTheme: IconThemeData(color: c.text, size: 22),
        systemOverlayStyle: c.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(VRadius.card),
          side: BorderSide(color: c.border),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: c.textMuted,
        textColor: c.text,
        titleTextStyle: GoogleFonts.inter(textStyle: VText.body(c, weight: FontWeight.w500)),
        subtitleTextStyle: GoogleFonts.inter(textStyle: VText.caption(c)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.accent,
          foregroundColor: c.onAccent,
          disabledBackgroundColor: c.surfaceAlt,
          disabledForegroundColor: c.textSubtle,
          elevation: 0,
          shadowColor: Colors.transparent,
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: btnShape,
          textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.accent,
          foregroundColor: c.onAccent,
          minimumSize: const Size(64, 48),
          shape: btnShape,
          textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.text,
          side: BorderSide(color: c.border),
          minimumSize: const Size(64, 48),
          shape: btnShape,
          textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.accent,
          textStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        elevation: c.isDark ? 0 : 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(c.isDark ? VRadius.md : 999)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        hintStyle: GoogleFonts.inter(textStyle: VText.body(c, color: c.textSubtle)),
        labelStyle: GoogleFonts.inter(textStyle: VText.label(c)),
        floatingLabelStyle: GoogleFonts.inter(textStyle: VText.label(c, color: c.accent)),
        prefixIconColor: c.textSubtle,
        suffixIconColor: c.textSubtle,
        border: fieldBorder,
        enabledBorder: fieldBorder,
        focusedBorder: fieldBorder.copyWith(borderSide: BorderSide(color: c.accent, width: 1.5)),
        errorBorder: fieldBorder.copyWith(borderSide: BorderSide(color: c.danger)),
        focusedErrorBorder: fieldBorder.copyWith(borderSide: BorderSide(color: c.danger, width: 1.5)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.raised,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: c.raised,
        showDragHandle: false,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(VRadius.sheet)),
          side: c.isDark ? BorderSide(color: c.border) : BorderSide.none,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.raised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(VRadius.sheet),
          side: c.isDark ? BorderSide(color: c.border) : BorderSide.none,
        ),
        titleTextStyle: GoogleFonts.inter(textStyle: VText.title(c, size: 18)),
        contentTextStyle: GoogleFonts.inter(textStyle: VText.body(c, color: c.textMuted)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.isDark ? c.raised : c.text,
        contentTextStyle: GoogleFonts.inter(
            textStyle: VText.body(c, color: c.isDark ? c.text : Colors.white)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(VRadius.md),
          side: c.isDark ? BorderSide(color: c.border) : BorderSide.none,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surfaceAlt,
        selectedColor: c.accentSoft,
        side: BorderSide(color: c.border),
        labelStyle: GoogleFonts.inter(textStyle: VText.label(c, color: c.text)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(c.isDark ? VRadius.xs : 999)),
        checkmarkColor: c.accent,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: c.surface,
          foregroundColor: c.textMuted,
          selectedBackgroundColor: c.isDark ? c.raised : c.accentSoft,
          selectedForegroundColor: c.isDark ? c.text : c.accent,
          side: BorderSide(color: c.border),
          minimumSize: const Size(0, 40),
          textStyle: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(c.isDark ? VRadius.sm : 999)),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? Colors.white : c.textSubtle),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? c.accent : c.surfaceAlt),
        trackOutlineColor: WidgetStateProperty.all(c.border),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.accent,
        linearTrackColor: c.surfaceAlt,
        circularTrackColor: Colors.transparent,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: c.text,
        unselectedLabelColor: c.textSubtle,
        indicatorColor: c.accent,
        dividerColor: c.border,
        labelStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w600),
        unselectedLabelStyle: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: c.raised,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: c.raised,
        headerForegroundColor: c.text,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.raised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(VRadius.md),
          side: BorderSide(color: c.border),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(backgroundColor: WidgetStateProperty.all(c.raised)),
      ),
    );
  }
}

/// Ortak parçalar — ekranlar arası tutarlılık için.
class VCard extends StatelessWidget {
  const VCard({super.key, required this.child, this.padding = const EdgeInsets.all(VSpace.lg), this.onTap, this.color});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final body = Padding(padding: padding, child: child);
    return DecoratedBox(
      decoration: c.card(color: color),
      child: onTap == null
          ? body
          : Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(VRadius.card),
                onTap: onTap,
                child: body,
              ),
            ),
    );
  }
}

/// Alt sayfaların üstündeki tutma çizgisi.
class VSheetHandle extends StatelessWidget {
  const VSheetHandle({super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 36,
          height: 4,
          margin: const EdgeInsets.only(bottom: VSpace.lg),
          decoration: BoxDecoration(color: context.vc.borderStrong, borderRadius: BorderRadius.circular(2)),
        ),
      );
}

/// Küçük durum rozeti ("Ödendi", "Bekliyor").
class VBadge extends StatelessWidget {
  const VBadge(this.label, {super.key, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final col = color ?? c.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: col.withValues(alpha: c.isDark ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(c.isDark ? VRadius.xs : 999),
        border: c.isDark ? Border.all(color: col.withValues(alpha: 0.35)) : null,
      ),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: col)),
    );
  }
}

/// Renkli kare ikon kutusu.
class VIconBox extends StatelessWidget {
  const VIconBox(this.icon, {super.key, required this.color, this.size = 36});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: context.vc.tint(color),
        child: Icon(icon, color: color, size: size * 0.5),
      );
}

/// Gündüz modundaki eğik renk geçişli başlık zemini.
class VHeroBackground extends StatelessWidget {
  const VHeroBackground({super.key, required this.height});

  final double height;

  @override
  Widget build(BuildContext context) {
    final g = context.vc.heroGradient;
    if (g == null) return const SizedBox.shrink();
    return ClipPath(
      clipper: _SlantClipper(),
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: g, begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
      ),
    );
  }
}

class _SlantClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..lineTo(s.width, 0)
    ..lineTo(s.width, s.height * 0.62)
    ..lineTo(0, s.height)
    ..close();

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
