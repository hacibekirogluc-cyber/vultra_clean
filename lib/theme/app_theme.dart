import 'dart:math' as math;
import 'dart:ui' show FontFeature, ImageFilter;

import 'package:flutter/cupertino.dart' show CupertinoSliverRefreshControl;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'vicons.dart';

export 'vicons.dart';

/// Vultra tasarım sistemi — yalnızca koyu mod.
///
/// Banka uygulaması tarzı: sayfanın üstünde lacivertten siyaha inen geçiş
/// (içerikle birlikte kayar), üzerinde büyük beyaz başlık ve tutar; altında
/// koyu kartlar. Kaydırınca başlık iOS'taki gibi buzlu cam çubuğa dönüşür.
/// Yazı tipi Apple'ın sistem yazı tipi (SF Pro): indirme yok, en akıcısı.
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

  /// Uygulama her zaman koyu; eski ekran kodundaki dallar için duruyor.
  final bool isDark;

  /// Sayfa zemini.
  final Color bg;

  /// Kart yüzeyi.
  final Color surface;

  /// Kart içindeki ikinci katman (giriş alanı, seçim kutusu, ızgara hücresi).
  final Color surfaceAlt;

  /// Sayfanın üstünde yüzen katman (alt sayfa, diyalog).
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

  /// Küçük vurgu geçişleri (Premium simgesi, profil halkası).
  final List<Color>? heroGradient;

  final List<BoxShadow> shadow;
  final double buttonRadius;

  static const dark = VColors(
    isDark: true,
    bg: Color(0xFF05070D),
    surface: Color(0xFF10141F),
    surfaceAlt: Color(0xFF181D2B),
    raised: Color(0xFF121726),
    border: Color(0x14FFFFFF),
    borderStrong: Color(0x29FFFFFF),
    text: Color(0xFFF2F4F8),
    textMuted: Color(0xFFAAB2C2),
    textSubtle: Color(0xFF6E7789),
    accent: Color(0xFF6E8BFF),
    accentSoft: Color(0x296E8BFF),
    onAccent: Color(0xFFFFFFFF),
    success: Color(0xFF2FCB8B),
    successSoft: Color(0x242FCB8B),
    warning: Color(0xFFF2A64A),
    warningSoft: Color(0x24F2A64A),
    danger: Color(0xFFFF6B69),
    dangerSoft: Color(0x24FF6B69),
    heroGradient: [Color(0xFF5B7BFF), Color(0xFF2A3FB8)],
    shadow: [],
    buttonRadius: 14,
  );

  /// Eski adla erişen kod için: açık tema yok.
  static const light = dark;

  /// Kart: yüzey + ince kenar.
  BoxDecoration card({double radius = VRadius.card, Color? color}) => BoxDecoration(
        color: color ?? surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border, width: 0.5),
      );

  /// Kart içi ikinci katman kutusu.
  BoxDecoration inset({double radius = VRadius.sm}) => BoxDecoration(
        color: surfaceAlt,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: border, width: 0.5),
      );

  /// Renkli küçük rozet zemini.
  BoxDecoration tint(Color c, {double radius = VRadius.sm}) => BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(radius),
      );

  @override
  VColors copyWith() => this;

  @override
  VColors lerp(ThemeExtension<VColors>? other, double t) => this;
}

/// Köşe yarıçapları.
abstract final class VRadius {
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 14;
  static const double card = 22;
  static const double sheet = 28;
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

/// Yazı stilleri. Sistem yazı tipi; para ve sayılar eşit genişlikli rakamla.
abstract final class VText {
  static const _tnum = [FontFeature.tabularFigures()];

  /// Büyük tutar / sayfa başlığı.
  static TextStyle display(VColors c, {double size = 32}) => TextStyle(
        fontSize: size,
        height: 1.08,
        letterSpacing: -size * 0.028,
        fontWeight: FontWeight.w700,
        color: c.text,
        fontFeatures: _tnum,
      );

  static TextStyle title(VColors c, {double size = 20}) => TextStyle(
        fontSize: size,
        height: 1.2,
        letterSpacing: -0.35,
        fontWeight: FontWeight.w600,
        color: c.text,
      );

  static TextStyle heading(VColors c) => TextStyle(
        fontSize: 16,
        height: 1.3,
        letterSpacing: -0.2,
        fontWeight: FontWeight.w600,
        color: c.text,
      );

  static TextStyle body(VColors c, {Color? color, FontWeight weight = FontWeight.w400}) => TextStyle(
        fontSize: 15,
        height: 1.35,
        letterSpacing: -0.15,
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
        color: color ?? c.textMuted,
      );

  /// Küçük büyük harfli bölüm başlığı ("BUGÜN").
  static TextStyle overline(VColors c) => TextStyle(
        fontSize: 12,
        letterSpacing: 0.6,
        fontWeight: FontWeight.w600,
        color: c.textSubtle,
      );

  /// Para/sayı: eşit genişlikli rakamlar.
  static TextStyle amount(VColors c, {double size = 15, Color? color, FontWeight? weight}) => TextStyle(
        fontSize: size,
        height: 1.2,
        letterSpacing: -size * 0.012,
        fontWeight: weight ?? FontWeight.w600,
        color: color ?? c.text,
        fontFeatures: _tnum,
      );
}

extension VThemeContext on BuildContext {
  VColors get vc => Theme.of(this).extension<VColors>() ?? VColors.dark;
}

abstract final class VTheme {
  static ThemeData dark() => _build(VColors.dark);

  static ThemeData _build(VColors c) {
    final base = ThemeData(brightness: Brightness.dark, useMaterial3: true);
    final text = base.textTheme.apply(bodyColor: c.text, displayColor: c.text);
    final scheme = ColorScheme(
      brightness: Brightness.dark,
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
      borderSide: BorderSide(color: c.border),
    );
    const btnText = TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.2);

    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: c.bg,
      canvasColor: c.bg,
      textTheme: text,
      primaryTextTheme: text,
      extensions: [c],
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.white.withValues(alpha: 0.04),
      dividerColor: c.border,
      dividerTheme: DividerThemeData(color: c.border, thickness: 0.5, space: 0.5),
      iconTheme: IconThemeData(color: c.textMuted, size: 20),
      appBarTheme: AppBarTheme(
        backgroundColor: c.bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: c.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: VText.title(c, size: 17),
        iconTheme: IconThemeData(color: c.text, size: 22),
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(VRadius.card),
          side: BorderSide(color: c.border, width: 0.5),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: c.textMuted,
        textColor: c.text,
        titleTextStyle: VText.body(c, weight: FontWeight.w500),
        subtitleTextStyle: VText.caption(c),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.accent,
          foregroundColor: c.onAccent,
          disabledBackgroundColor: c.surfaceAlt,
          disabledForegroundColor: c.textSubtle,
          elevation: 0,
          shadowColor: Colors.transparent,
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: btnShape,
          textStyle: btnText,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.accent,
          foregroundColor: c.onAccent,
          minimumSize: const Size(64, 52),
          shape: btnShape,
          textStyle: btnText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.text,
          backgroundColor: Colors.white.withValues(alpha: 0.05),
          side: BorderSide(color: c.borderStrong, width: 0.5),
          minimumSize: const Size(64, 52),
          shape: btnShape,
          textStyle: btnText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.accent,
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surfaceAlt,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        hintStyle: VText.body(c, color: c.textSubtle),
        labelStyle: VText.label(c),
        floatingLabelStyle: VText.label(c, color: c.accent),
        prefixIconColor: c.textSubtle,
        suffixIconColor: c.textSubtle,
        border: fieldBorder,
        enabledBorder: fieldBorder,
        focusedBorder: fieldBorder.copyWith(borderSide: BorderSide(color: c.accent, width: 1.2)),
        errorBorder: fieldBorder.copyWith(borderSide: BorderSide(color: c.danger)),
        focusedErrorBorder: fieldBorder.copyWith(borderSide: BorderSide(color: c.danger, width: 1.2)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.raised,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: c.raised,
        modalBarrierColor: Colors.black.withValues(alpha: 0.6),
        showDragHandle: false,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(VRadius.sheet)),
          side: BorderSide(color: c.border, width: 0.5),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.raised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(VRadius.card),
          side: BorderSide(color: c.border, width: 0.5),
        ),
        titleTextStyle: VText.title(c, size: 18),
        contentTextStyle: VText.body(c, color: c.textMuted),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.surfaceAlt,
        contentTextStyle: VText.body(c),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(VRadius.md),
          side: BorderSide(color: c.borderStrong, width: 0.5),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surfaceAlt,
        selectedColor: c.accentSoft,
        side: BorderSide(color: c.border, width: 0.5),
        labelStyle: VText.label(c, color: c.text),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        checkmarkColor: c.accent,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: c.surface,
          foregroundColor: c.textMuted,
          selectedBackgroundColor: c.surfaceAlt,
          selectedForegroundColor: c.text,
          side: BorderSide(color: c.border, width: 0.5),
          minimumSize: const Size(0, 40),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(VRadius.sm)),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? c.success : c.surfaceAlt),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.accent,
        linearTrackColor: Colors.white.withValues(alpha: 0.08),
        circularTrackColor: Colors.transparent,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: c.text,
        unselectedLabelColor: c.textSubtle,
        indicatorColor: c.accent,
        dividerColor: c.border,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: c.raised,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: c.raised,
        headerForegroundColor: c.text,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surfaceAlt,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(VRadius.md),
          side: BorderSide(color: c.border, width: 0.5),
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(backgroundColor: WidgetStateProperty.all(c.surfaceAlt)),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// SAYFA İSKELETİ
// ---------------------------------------------------------------------------

/// Tüm ana ekranların iskeleti.
///
/// - Üstte lacivert geçiş: içerikle birlikte kayar, aşağı çekince de dolu görünür.
/// - Büyük başlık ([title]) ve isteğe bağlı başlık altı içerik ([header]).
/// - Kaydırınca üstte buzlu cam görünümlü ince başlık çubuğu belirir; içerik
///   onun altından bulanıklaşarak geçer, durum çubuğunda kesik kalmaz.
class VPage extends StatefulWidget {
  const VPage({
    super.key,
    required this.title,
    this.overline,
    this.trailing,
    this.header,
    required this.slivers,
    this.onRefresh,
    this.showBack = false,
    this.heroHeight = 420,
    this.bottomPadding = 120,
  });

  final String title;

  /// Başlığın üstündeki küçük satır (tarih, özet).
  final String? overline;

  /// Başlık satırının sağındaki düğme(ler).
  final Widget? trailing;

  /// Başlığın altında, geçişin üstünde duran içerik (büyük tutar vb.).
  final Widget? header;

  final List<Widget> slivers;
  final Future<void> Function()? onRefresh;

  /// İtilen sayfalarda (Profil) geri düğmesi.
  final bool showBack;

  final double heroHeight;

  /// Alttaki yüzen menünün arkasında içerik kalmasın diye boşluk.
  final double bottomPadding;

  @override
  State<VPage> createState() => _VPageState();
}

class _VPageState extends State<VPage> {
  final ValueNotifier<double> _offset = ValueNotifier(0);

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) _offset.value = n.metrics.pixels;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final double top = MediaQuery.paddingOf(context).top;

    final Widget heading = Padding(
      padding: EdgeInsets.fromLTRB(20, top + 10, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showBack)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: VGlassIconButton(icon: VIconsLine.caretLeft, onTap: () => Navigator.maybePop(context)),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.overline != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          widget.overline!.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, letterSpacing: 0.4, color: Color(0xA6FFFFFF)),
                        ),
                      ),
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 34, height: 1.12, fontWeight: FontWeight.w700, letterSpacing: -0.9, color: Colors.white),
                    ),
                  ],
                ),
              ),
              if (widget.trailing != null) widget.trailing!,
            ],
          ),
          if (widget.header != null) ...[
            const SizedBox(height: 18),
            widget.header!,
          ],
          const SizedBox(height: 18),
        ],
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: c.bg,
        child: Stack(
          children: [
            // Geçiş kaydırma görünümünün ARKASINDA durur ve kaydırmayla birlikte
            // kayar. Viewport ilk dilimi en üste boyadığı için geçişi başlık
            // diliminin içine koymak altındaki kartları örtüyordu.
            Positioned(
              top: -400,
              left: 0,
              right: 0,
              height: widget.heroHeight + 400,
              child: RepaintBoundary(
                child: ValueListenableBuilder<double>(
                  valueListenable: _offset,
                  builder: (context, off, child) => Transform.translate(
                    offset: Offset(0, -math.max(off, 0.0)),
                    child: child,
                  ),
                  child: const VHeroBackground(),
                ),
              ),
            ),
            NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                slivers: [
                  if (widget.onRefresh != null) CupertinoSliverRefreshControl(onRefresh: widget.onRefresh),
                  SliverToBoxAdapter(child: heading),
                  ...widget.slivers,
                  SliverToBoxAdapter(child: SizedBox(height: widget.bottomPadding + MediaQuery.paddingOf(context).bottom)),
                ],
              ),
            ),
            // Kaydırınca beliren buzlu başlık çubuğu.
            ValueListenableBuilder<double>(
              valueListenable: _offset,
              builder: (context, off, _) {
                final double t = ((off - 44) / 28).clamp(0.0, 1.0);
                if (t == 0) return const SizedBox.shrink();
                return Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Opacity(
                    opacity: t,
                    child: _FrostedBar(title: widget.title, top: top, showBack: widget.showBack),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _FrostedBar extends StatelessWidget {
  const _FrostedBar({required this.title, required this.top, required this.showBack});

  final String title;
  final double top;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          height: top + 46,
          padding: EdgeInsets.only(top: top),
          decoration: const BoxDecoration(
            color: Color(0xB8080B14),
            border: Border(bottom: BorderSide(color: Color(0x14FFFFFF), width: 0.5)),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: Colors.white)),
              if (showBack)
                Positioned(
                  left: 8,
                  child: IconButton(
                    onPressed: () => Navigator.maybePop(context),
                    icon: const Icon(VIconsLine.caretLeft, color: Colors.white, size: 22),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sayfanın üstündeki lacivert geçiş: sağ üstte parlak mavi, solda hafif
/// camgöbeği ışık, aşağıda zemine erir.
class VHeroBackground extends StatelessWidget {
  const VHeroBackground({super.key, this.height});

  final double? height;

  @override
  Widget build(BuildContext context) {
    final bg = context.vc.bg;
    return IgnorePointer(
      child: SizedBox(
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [const Color(0xFF13246A), const Color(0xFF0B1638), bg],
              stops: const [0.0, 0.55, 1.0],
            ),
          ),
          child: const Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(1.0, -0.55),
                    radius: 1.1,
                    colors: [Color(0x8C5674FF), Color(0x005674FF)],
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(-1.0, -0.35),
                    radius: 0.8,
                    colors: [Color(0x2928C8FF), Color(0x0028C8FF)],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// ORTAK PARÇALAR
// ---------------------------------------------------------------------------

/// Koyu kart.
class VCard extends StatelessWidget {
  const VCard({super.key, required this.child, this.padding = const EdgeInsets.all(VSpace.lg), this.onTap, this.color, this.radius = VRadius.card});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final body = Padding(padding: padding, child: child);
    return DecoratedBox(
      decoration: c.card(color: color, radius: radius),
      child: onTap == null
          ? body
          : Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(radius),
              clipBehavior: Clip.antiAlias,
              child: InkWell(onTap: onTap, child: body),
            ),
    );
  }
}

/// Kayan içerik için kenar boşluklu kutu (sliver).
class VSliverBox extends StatelessWidget {
  const VSliverBox({super.key, required this.child, this.padding = const EdgeInsets.symmetric(horizontal: 16)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(child: Padding(padding: padding, child: child));
}

/// Bölüm başlığı: "Hareketler ........ Tümü".
class VSectionHeader extends StatelessWidget {
  const VSectionHeader(this.title, {super.key, this.action, this.onAction, this.padding = const EdgeInsets.fromLTRB(20, 26, 16, 10)});

  final String title;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: Text(title, style: VText.title(c, size: 20))),
          if (action != null)
            GestureDetector(
              onTap: onAction,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(action!, style: VText.body(c, color: c.accent)),
              ),
            ),
        ],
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
          width: 38,
          height: 5,
          margin: const EdgeInsets.only(bottom: VSpace.lg),
          decoration: BoxDecoration(color: context.vc.borderStrong, borderRadius: BorderRadius.circular(3)),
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
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: col.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: col)),
    );
  }
}

/// Renk geçişli kare içinde beyaz dolu simge (Apple Cüzdan tarzı).
class VTile extends StatelessWidget {
  const VTile({super.key, required this.icon, required this.colors, this.size = 40, this.iconColor = Colors.white, this.iconScale = 0.52});

  final IconData icon;

  /// [açık ton, koyu ton].
  final List<Color> colors;
  final double size;
  final Color iconColor;
  final double iconScale;

  /// Tek renkten açık/koyu ton üretir (banka renkleri gibi veriler için).
  factory VTile.solid(IconData icon, Color color, {double size = 40}) => VTile(
        icon: icon,
        size: size,
        colors: [Color.lerp(color, Colors.white, 0.22)!, Color.lerp(color, Colors.black, 0.25)!],
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16), width: 0.5),
      ),
      alignment: Alignment.center,
      child: Icon(icon, color: iconColor, size: size * iconScale),
    );
  }
}

/// Eski "ikon kutusu": artık [VTile] ile aynı görünüm.
class VIconBox extends StatelessWidget {
  const VIconBox(this.icon, {super.key, required this.color, this.size = 36});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => VTile.solid(icon, color, size: size);
}

/// Mavi geçiş üstünde kullanılan cam görünümlü yuvarlak düğme.
class VGlassIconButton extends StatelessWidget {
  const VGlassIconButton({super.key, required this.icon, required this.onTap, this.size = 38});

  final IconData icon;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.10),
          border: Border.all(color: Colors.white.withValues(alpha: 0.18), width: 0.5),
        ),
        alignment: Alignment.center,
        child: Icon(icon, color: Colors.white, size: size * 0.5),
      ),
    );
  }
}

/// Mavi geçiş üstündeki hızlı işlem düğmesi (simge + etiket).
class VQuickAction extends StatelessWidget {
  const VQuickAction({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(19),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white.withValues(alpha: 0.13), Colors.white.withValues(alpha: 0.05)],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.15), width: 0.5),
            ),
            alignment: Alignment.center,
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          const SizedBox(height: 8),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xE0FFFFFF))),
        ],
      ),
    );
  }
}

/// Cam görünümlü hap ("↑ ₺2.140 geçen aya göre").
class VChip extends StatelessWidget {
  const VChip({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14), width: 0.5),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

/// iOS tarzı bölmeli seçici ("Kartlar | Krediler | Ek hesap").
class VSegmented<T> extends StatelessWidget {
  const VSegmented({super.key, required this.values, required this.labels, required this.selected, required this.onChanged, this.locked = const {}});

  final List<T> values;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Kilitli (Premium) seçenekler; küçük kilit simgesi gösterilir.
  final Set<T> locked;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10), width: 0.5),
      ),
      child: Row(
        children: [
          for (int i = 0; i < values.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(values[i]),
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: values[i] == selected ? Colors.white.withValues(alpha: 0.16) : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (locked.contains(values[i])) ...[
                        const Icon(VIcons.lock, size: 12, color: Color(0xB3FFFFFF)),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          labels[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: values[i] == selected ? Colors.white : const Color(0xB3FFFFFF),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Defter satırı: kare simge, ad, alt satır, sağda tutar.
class VLedgerRow extends StatelessWidget {
  const VLedgerRow({super.key, required this.leading, required this.title, this.subtitle, this.amount, this.amountColor, this.amountSub, this.onTap, this.trailing});

  final Widget leading;
  final String title;
  final String? subtitle;
  final String? amount;
  final Color? amountColor;
  final String? amountSub;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.body(c, weight: FontWeight.w500)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.caption(c)),
                  ],
                ],
              ),
            ),
            if (amount != null) ...[
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(amount!, style: VText.amount(c, color: amountColor)),
                  if (amountSub != null) ...[
                    const SizedBox(height: 2),
                    Text(amountSub!, style: VText.caption(c, color: c.textSubtle).copyWith(fontSize: 11)),
                  ],
                ],
              ),
            ],
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        ),
      ),
    );
  }
}

/// Satırları ince çizgilerle ayrılmış tek kart.
class VGroup extends StatelessWidget {
  const VGroup({super.key, required this.children, this.indent = 68});

  final List<Widget> children;
  final double indent;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return VCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(VRadius.card),
        child: Column(
          children: [
            for (int i = 0; i < children.length; i++) ...[
              if (i > 0) Divider(height: 0.5, thickness: 0.5, indent: indent, color: c.border),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// Çok parçalı ilerleme çubuğu (bütçe dağılımı).
class VMeter extends StatelessWidget {
  const VMeter({super.key, required this.parts, this.height = 10});

  /// (oran 0..1, renk).
  final List<(double, Color)> parts;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: Container(
        height: height,
        color: Colors.white.withValues(alpha: 0.07),
        child: LayoutBuilder(
          builder: (context, box) {
            double used = 0;
            final children = <Widget>[];
            for (final (ratio, color) in parts) {
              final double r = ratio.clamp(0.0, 1.0 - used);
              final double w = r * box.maxWidth;
              if (w <= 0.5) continue;
              used += r;
              if (children.isNotEmpty) children.add(const SizedBox(width: 2));
              children.add(Container(
                width: w,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height)),
              ));
            }
            return Row(children: children);
          },
        ),
      ),
    );
  }
}

/// Tek renkli, yumuşak açılan ilerleme çubuğu.
class VProgress extends StatelessWidget {
  const VProgress({super.key, required this.value, this.color, this.height = 8});

  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final col = color ?? c.accent;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => VMeter(parts: [(v, col)], height: height),
    );
  }
}

/// Boş durum: simge + başlık + açıklama + düğme.
class VEmptyState extends StatelessWidget {
  const VEmptyState({super.key, required this.icon, required this.title, this.body, this.actionLabel, this.onAction});

  final IconData icon;
  final String title;
  final String? body;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return VCard(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      child: Column(
        children: [
          VTile(icon: icon, colors: const [Color(0xFF7A95FF), Color(0xFF3550D8)], size: 56),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: VText.title(c, size: 18)),
          if (body != null) ...[
            const SizedBox(height: 8),
            Text(body!, textAlign: TextAlign.center, style: VText.body(c, color: c.textMuted)),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: 20),
            SizedBox(width: double.infinity, child: ElevatedButton(onPressed: onAction, child: Text(actionLabel!))),
          ],
        ],
      ),
    );
  }
}
