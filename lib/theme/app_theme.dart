import 'dart:math' as math;
import 'dart:ui' show FontFeature, ImageFilter;

import 'package:flutter/cupertino.dart' show CupertinoSliverRefreshControl;
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter/services.dart';

import 'vicons.dart';
import 'system_symbol.dart';
import 'vultra.dart' show Wordmark, VultraSky;

export 'vicons.dart';

/// Vultra tasarım sistemi: sade finans defteri, eş geometrili açık ve koyu görünüm.
///
/// Her sayfa renkli bir üst bölümle ([VHeroBand], arkasında [VGlow]) açılır; renk açık zemine çizgisiz akar,
/// renkli kutular ([VBoldTile]) ve gerçek kart görünümünde hesaplar durur.
/// Üst düğmeler ve alt menü buzlu cam; kaydırınca başlık rengin koyu tonunda çubuğa döner.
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
    required this.action,
    required this.onAction,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.danger,
    required this.dangerSoft,
    required this.shadow,
    required this.buttonRadius,
    required this.glass,
    required this.glassEdge,
    required this.track,
  });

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

  /// Ana düğmeler: açıkta siyah, koyuda beyaz.
  final Color action;
  final Color onAction;

  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color danger;
  final Color dangerSoft;

  final List<BoxShadow> shadow;
  final double buttonRadius;

  /// Buzlu cam yüzey ve ince çerçevesi.
  final Color glass;
  final Color glassEdge;

  /// Çubuk ve gün şeridinin boş kısmı.
  final Color track;

  static const light = VColors(
    isDark: false,
    bg: Color(0xFFFAFAFA),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF4F4F5),
    raised: Color(0xFFFFFFFF),
    border: Color(0xFFE7E7E9),
    borderStrong: Color(0xFFC8CACC),
    text: Color(0xFF121212),
    textMuted: Color(0xFF62676D),
    textSubtle: Color(0xFF676C72),
    accent: Color(0xFF336509),
    accentSoft: Color(0x299FE870),
    onAccent: Color(0xFFFFFFFF),
    action: Color(0xFF121212),
    onAction: Color(0xFFFFFFFF),
    success: Color(0xFF1F7D36),
    successSoft: Color(0x1F1F7D36),
    warning: Color(0xFFB25000),
    warningSoft: Color(0x1FB25000),
    danger: Color(0xFFD70015),
    dangerSoft: Color(0x1FD70015),
    shadow: [],
    buttonRadius: 16,
    glass: Color(0xEBFFFFFF),
    glassEdge: Color(0x16000000),
    track: Color(0xFFE4E5E7),
  );

  static const dark = VColors(
    isDark: true,
    bg: Color(0xFF090B10),
    surface: Color(0xFF1B1D20),
    surfaceAlt: Color(0xFF292B2E),
    raised: Color(0xFF202225),
    border: Color(0xFF303236),
    borderStrong: Color(0xFF4B4E52),
    text: Color(0xFFF1F1F2),
    textMuted: Color(0xFFA7A9AE),
    textSubtle: Color(0xFF95989D),
    accent: Color(0xFF9FE870),
    accentSoft: Color(0x339FE870),
    onAccent: Color(0xFF000000),
    action: Color(0xFFF1F1F2),
    onAction: Color(0xFF000000),
    success: Color(0xFF30D158),
    successSoft: Color(0x249FE870),
    warning: Color(0xFFFF9F0A),
    warningSoft: Color(0x24FF9F0A),
    danger: Color(0xFFFF6961),
    dangerSoft: Color(0x24FF6961),
    shadow: [],
    buttonRadius: 16,
    glass: Color(0xEB1B1D20),
    glassEdge: Color(0x1FFFFFFF),
    track: Color(0xFF35373B),
  );

  /// Renkli üst bölüm (kart ışığı): iki görünümde de aynı, üstünde her şey beyaz.
  static const hero = VColors(
    isDark: true,
    bg: Color(0xFF0D1B3E),
    surface: Color(0x26FFFFFF),
    surfaceAlt: Color(0x26FFFFFF),
    raised: Color(0xFF16264F),
    border: Color(0x33FFFFFF),
    borderStrong: Color(0x59FFFFFF),
    text: Color(0xFFFFFFFF),
    textMuted: Color(0xC7FFFFFF),
    textSubtle: Color(0x99FFFFFF),
    accent: Color(0xFFFFFFFF),
    accentSoft: Color(0x33FFFFFF),
    onAccent: Color(0xFF0D1B3E),
    action: Color(0xFFFFFFFF),
    onAction: Color(0xFF0D1B3E),
    success: Color(0xFF5FE08A),
    successSoft: Color(0x335FE08A),
    warning: Color(0xFFFFC531),
    warningSoft: Color(0x33FFC531),
    danger: Color(0xFFFF8F88),
    dangerSoft: Color(0x33FF8F88),
    shadow: [],
    buttonRadius: 26,
    glass: Color(0x2BFFFFFF),
    glassEdge: Color(0x40FFFFFF),
    track: Color(0x38FFFFFF),
  );

  /// Renkli kutuların zeminleri; sarıda yazı siyah, diğerlerinde beyaz.
  static const Color sun = Color(0xFFFFC531);
  static const Color leaf = Color(0xFF0B7A50);
  static const Color brick = Color(0xFFC23A2B);

  /// Kart: düz yüzey.
  BoxDecoration card({double radius = VRadius.card, Color? color}) => BoxDecoration(
        color: color ?? surface,
        borderRadius: BorderRadius.circular(radius),
        border: color == null || color == surface ? Border.all(color: border, width: 0.5) : null,
        boxShadow: shadow,
      );

  /// Kart içi ikinci katman kutusu.
  BoxDecoration inset({double radius = VRadius.sm}) => BoxDecoration(
        color: surfaceAlt,
        borderRadius: BorderRadius.circular(radius),
      );

  /// Renkli küçük rozet zemini.
  BoxDecoration tint(Color c, {double radius = VRadius.sm}) => BoxDecoration(
        color: c.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(radius),
      );

  @override
  VColors copyWith() => this;

  @override
  VColors lerp(ThemeExtension<VColors>? other, double t) => other is VColors && t >= 0.5 ? other : this;
}

/// Köşe yarıçapları.
abstract final class VRadius {
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 14;
  static const double card = 16;
  static const double sheet = 36;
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

  /// Flutter's documented Apple system family proxies; non-Apple keeps its native fallback.
  static String? systemFamily(double size) =>
      defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS
          ? (size >= 20 ? 'CupertinoSystemDisplay' : 'CupertinoSystemText')
          : null;

  /// Büyük tutar / sayfa başlığı.
  static TextStyle display(VColors c, {double size = 32}) => TextStyle(
        fontFamily: systemFamily(size),
        fontSize: size,
        height: 1.08,
        letterSpacing: -size * 0.018,
        fontWeight: FontWeight.w600,
        color: c.text,
        fontFeatures: _tnum,
      );

  static TextStyle title(VColors c, {double size = 22}) => TextStyle(
        fontFamily: systemFamily(size),
        fontSize: size,
        height: 1.2,
        letterSpacing: -0.15,
        fontWeight: FontWeight.w600,
        color: c.text,
      );

  static TextStyle heading(VColors c) => TextStyle(
        fontFamily: systemFamily(17),
        fontSize: 17,
        height: 1.25,
        letterSpacing: -0.22,
        fontWeight: FontWeight.w600,
        color: c.text,
      );

  static TextStyle body(VColors c, {Color? color, FontWeight weight = FontWeight.w400}) => TextStyle(
        fontFamily: systemFamily(16),
        fontSize: 16,
        height: 1.32,
        letterSpacing: -0.14,
        fontWeight: weight,
        color: color ?? c.text,
      );

  static TextStyle label(VColors c, {Color? color}) => TextStyle(
        fontFamily: systemFamily(13.5),
        fontSize: 13.5,
        height: 1.3,
        letterSpacing: 0,
        fontWeight: FontWeight.w400,
        color: color ?? c.textMuted,
      );

  static TextStyle caption(VColors c, {Color? color}) => TextStyle(
        fontFamily: systemFamily(13),
        fontSize: 13,
        height: 1.3,
        letterSpacing: 0,
        fontWeight: FontWeight.w400,
        color: color ?? c.textMuted,
      );

  /// Küçük bölüm başlığı ("Bugün").
  static TextStyle overline(VColors c) => TextStyle(
        fontFamily: systemFamily(13.5),
        fontSize: 13.5,
        letterSpacing: 0,
        fontWeight: FontWeight.w600,
        color: c.textMuted,
      );

  /// Para/sayı: eşit genişlikli rakamlar.
  static TextStyle amount(VColors c, {double size = 16, Color? color, FontWeight? weight}) => TextStyle(
        fontFamily: systemFamily(size),
        fontSize: size,
        height: 1.2,
        letterSpacing: -size * 0.008,
        fontWeight: weight ?? FontWeight.w500,
        color: color ?? c.text,
        fontFeatures: _tnum,
      );
}

extension VThemeContext on BuildContext {
  VColors get vc => Theme.of(this).extension<VColors>() ?? VColors.dark;
}

abstract final class VTheme {
  static ThemeData light() => _build(VColors.light);
  static ThemeData dark() => _build(VColors.dark);

  /// Durum çubuğu simgeleri zemine göre.
  static SystemUiOverlayStyle overlay(VColors c) => c.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;

  static ThemeData _build(VColors c) {
    final brightness = c.isDark ? Brightness.dark : Brightness.light;
    final base = ThemeData(brightness: brightness, useMaterial3: true);
    final text = base.textTheme.apply(bodyColor: c.text, displayColor: c.text);
    final scheme = ColorScheme(
      brightness: brightness,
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
      borderSide: BorderSide.none,
    );
    final btnText = TextStyle(fontFamily: VText.systemFamily(16), fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -0.1);

    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: c.bg,
      canvasColor: c.bg,
      textTheme: text,
      primaryTextTheme: text,
      extensions: [c],
      splashFactory: NoSplash.splashFactory,
      highlightColor: c.text.withValues(alpha: 0.04),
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
        systemOverlayStyle: overlay(c),
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(VRadius.card),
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
          backgroundColor: c.action,
          foregroundColor: c.onAction,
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
          backgroundColor: c.action,
          foregroundColor: c.onAction,
          minimumSize: const Size(64, 52),
          shape: btnShape,
          textStyle: btnText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.text,
          backgroundColor: c.surface,
          side: BorderSide(color: c.borderStrong, width: 0.5),
          minimumSize: const Size(64, 52),
          shape: btnShape,
          textStyle: btnText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.accent,
          textStyle: TextStyle(fontFamily: VText.systemFamily(15), fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.action,
        foregroundColor: c.onAction,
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
        modalBarrierColor: c.isDark ? const Color(0x99000000) : const Color(0x4D000000),
        showDragHandle: false,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(VRadius.sheet)),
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
        linearTrackColor: c.track,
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
    this.bottomPadding = 120,
    this.glow = VGlow.brand,
    this.glowTail = 240,
    this.editorial = false,
    this.branded = false,
  });

  final String title;

  /// Başlığın üstündeki küçük satır (tarih, özet).
  final String? overline;

  /// Başlık satırının sağındaki düğme(ler).
  final Widget? trailing;

  /// Başlığın altındaki içerik (büyük tutar vb.).
  final Widget? header;

  final List<Widget> slivers;
  final Future<void> Function()? onRefresh;

  /// İtilen sayfalarda (Profil) geri düğmesi.
  final bool showBack;

  /// Alttaki yüzen menünün arkasında içerik kalmasın diye boşluk.
  final double bottomPadding;

  /// Üst bölümün rengi; sayfa zeminine çizgisiz akar.
  final Color glow;

  /// Rengin, başlığın altında zemine aktığı yükseklik. İlk içerik yazıysa
  /// kısa tutulur.
  final double glowTail;
  /// Neutral editorial header; legacy feature-specific colored stages remain available.
  final bool editorial;
  final bool branded;

  @override
  State<VPage> createState() => _VPageState();
}

class _VPageState extends State<VPage> {
  final ValueNotifier<double> _offset = ValueNotifier(0);
  final ValueNotifier<double> _heroH = ValueNotifier(0);

  @override
  void dispose() {
    _offset.dispose();
    _heroH.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth == 0 && n.metrics.axis == Axis.vertical) _offset.value = n.metrics.pixels;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final h = widget.editorial ? c : VColors.hero;
    final double top = MediaQuery.paddingOf(context).top;

    final Widget heading = Theme(
      data: Theme.of(context).copyWith(extensions: [h]),
      child: Padding(padding: EdgeInsets.fromLTRB(20, top + 10, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showBack)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: VGlassIconButton(icon: VIconsLine.caretLeft, label: MaterialLocalizations.of(context).backButtonTooltip, onTap: () => Navigator.maybePop(context)),
            ),
          if (widget.branded)
            SizedBox(height: 44, child: Row(children: [
              const Expanded(child: Align(alignment: Alignment.centerLeft, child: FittedBox(fit: BoxFit.scaleDown, child: Wordmark()))),
              if (widget.trailing != null) widget.trailing!,
            ]))
          else Row(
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
                          widget.overline!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: VText.caption(h),
                        ),
                      ),
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: VText.title(h, size: widget.editorial ? 30 : 34),
                    ),
                  ],
                ),
              ),
              if (widget.trailing != null) widget.trailing!,
            ],
          ),
          if (widget.header != null) ...[
            const SizedBox(height: 14),
            // Sağ kenarı başlıkla aynı hizada biter.
            Padding(padding: const EdgeInsets.only(right: 4), child: widget.header!),
          ],
          const SizedBox(height: 16),
        ],
      )),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: VTheme.overlay(h),
      child: Material(
        color: c.bg,
        child: Stack(
          children: [
            if (widget.branded) const Positioned(top: 0, left: 0, right: 0, height: 460, child: VultraSky()),
            // Legacy feature stages retain their original color.
            if (!widget.editorial) AnimatedBuilder(
              animation: Listenable.merge([_offset, _heroH]),
              builder: (context, _) {
                final double solid = math.max(top + 120, _heroH.value - 24);
                final double off = _offset.value;
                if (off > solid + widget.glowTail) return const SizedBox.shrink();
                return Positioned(
                  top: -off - VGlow.lead,
                  left: 0,
                  right: 0,
                  // Renk değişince (bölme seçimi) yumuşakça geçer.
                  child: TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: widget.glow),
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOut,
                    builder: (context, color, _) => VGlow(color: color ?? widget.glow, solid: solid, tail: widget.glowTail),
                  ),
                );
              },
            ),
            NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                slivers: [
                  if (widget.onRefresh != null) CupertinoSliverRefreshControl(onRefresh: widget.onRefresh),
                  SliverToBoxAdapter(child: VMeasure(onHeight: (v) => _heroH.value = v, child: heading)),
                  ...widget.slivers,
                  SliverToBoxAdapter(child: SizedBox(height: widget.bottomPadding + MediaQuery.paddingOf(context).bottom)),
                ],
              ),
            ),
            // Kaydırınca beliren buzlu başlık çubuğu.
            ValueListenableBuilder<double>(
              valueListenable: _offset,
              builder: (context, off, _) {
                final double t = ((off - 36) / 56).clamp(0.0, 1.0);
                if (t == 0) return const SizedBox.shrink();
                return Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Opacity(
                    opacity: t,
                    child: _FrostedBar(title: widget.title, top: top, showBack: widget.showBack, color: widget.glow, editorial: widget.editorial),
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
  const _FrostedBar({required this.title, required this.top, required this.showBack, required this.color, required this.editorial});

  final String title;
  final double top;
  final bool showBack;
  final Color color;
  final bool editorial;

  @override
  Widget build(BuildContext context) {
    final c = editorial ? context.vc : VColors.hero;
    return VHeaderGlass(tint: editorial ? c.bg : VGlow.deepOf(color),
        child: Container(
          height: top + 46,
          padding: EdgeInsets.only(top: top),

          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(title, style: VText.heading(c)),
              if (showBack)
                Positioned(
                  left: 8,
                  child: IconButton(
                    onPressed: () => Navigator.maybePop(context),
                    tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                    icon: Icon(VIconsLine.caretLeft, color: c.text, size: 22),
                  ),
                ),
            ],
          ),
        ),
    );
  }
}

/// Renkli üst bölümün içeriği: arkasında [VGlow] durur, içindeki parçalar
/// `context.vc` ile [VColors.hero] renklerini (beyaz yazı) alır.
class VHeroBand extends StatelessWidget {
  const VHeroBand({super.key, required this.child, this.padding = EdgeInsets.zero});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(extensions: const [VColors.hero]),
      child: Padding(padding: padding, child: SizedBox(width: double.infinity, child: child)),
    );
  }
}

/// Kart ışığı: üstte koyu, ortada rengin kendisi, altta sayfa zeminine
/// çizgisiz akan zemin. Sağ üstte ve solda yumuşak ışık.
class VGlow extends StatelessWidget {
  const VGlow({super.key, required this.color, required this.solid, this.tail = 240});

  /// Ana renk (kartın ya da sayfanın rengi).
  final Color color;

  /// Rengin tam olduğu yükseklik ([lead] hariç).
  final double solid;

  /// Rengin zemine aktığı yükseklik.
  final double tail;

  /// Aşağı çekince görünen, üstteki koyu pay.
  static const double lead = 400;

  /// Uygulamanın kendi mavisi: kartsız sayfalarda.
  static const Color brand = Color(0xFF2456C2);

  /// Beyaz yazının okunacağı kadar koyulaştırılmış ana renk.
  static Color baseOf(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withLightness(math.min(hsl.lightness, 0.44)).toColor();
  }

  /// En üstteki koyu ton.
  static Color deepOf(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl.withLightness(math.min(hsl.lightness, 0.44) * 0.42).toColor();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size(double.infinity, lead + solid + tail),
          painter: _GlowPainter(color: color, bg: c.bg, dark: c.isDark, solid: solid, tail: tail),
        ),
      ),
    );
  }
}

class _GlowPainter extends CustomPainter {
  const _GlowPainter({required this.color, required this.bg, required this.dark, required this.solid, required this.tail});

  final Color color;
  final Color bg;
  final bool dark;
  final double solid;
  final double tail;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width, total = VGlow.lead + solid + tail;
    final hsl = HSLColor.fromColor(color);
    final Color base = VGlow.baseOf(color), deep = VGlow.deepOf(color);
    final double top = VGlow.lead, end = top + solid;
    // Zemine akış: açıkta rengin açık tonlarından, koyuda karanlığa.
    final List<Color> flow = dark
        ? [Color.lerp(base, bg, 0.3)!, Color.lerp(base, bg, 0.62)!, Color.lerp(base, bg, 0.86)!]
        : [
            hsl.withSaturation(math.min(hsl.saturation, 0.62)).withLightness(0.62).toColor(),
            hsl.withSaturation(math.min(hsl.saturation, 0.55)).withLightness(0.84).toColor(),
            Color.lerp(hsl.withSaturation(math.min(hsl.saturation, 0.5)).withLightness(0.92).toColor(), bg, 0.55)!,
          ];
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [deep, deep, Color.lerp(deep, base, 0.55)!, base, flow[0], flow[1], flow[2], bg],
          stops: [0, top / total, (top + solid * 0.55) / total, end / total, (end + tail * 0.16) / total, (end + tail * 0.48) / total, (end + tail * 0.78) / total, 1],
        ).createShader(rect),
    );
    // Yumuşak ışık: sağ üstte açık, solda rengin kendisi.
    final Color shine = hsl.withLightness(math.min(0.66, hsl.lightness + 0.22)).toColor();
    void blob(Offset c, double r, Color tone, double alpha) {
      final area = Rect.fromCircle(center: c, radius: r);
      canvas.drawRect(
        Rect.fromLTRB(0, top - 40, w, math.min(total, c.dy + r)),
        Paint()..shader = RadialGradient(colors: [tone.withValues(alpha: alpha), tone.withValues(alpha: 0)]).createShader(area),
      );
    }

    blob(Offset(w * 0.86, top), w * 0.95, shine, 0.5);
    blob(Offset(w * 0.04, top + solid * 0.5), w * 0.72, base, 0.45);
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.color != color || old.bg != bg || old.solid != solid || old.tail != tail || old.dark != dark;
}

/// Çocuğunun yüksekliğini bildirir (yerleşimden sonra).
class VMeasure extends SingleChildRenderObjectWidget {
  const VMeasure({super.key, required this.onHeight, super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMeasure(onHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasure renderObject) => renderObject.onHeight = onHeight;
}

class _RenderMeasure extends RenderProxyBox {
  _RenderMeasure(this.onHeight);

  ValueChanged<double> onHeight;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final double h = size.height;
    if (h == _last) return;
    _last = h;
    WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(h));
  }
}

/// Banka kartlarındaki ince çizgili dalga deseni.
void paintWaves(Canvas canvas, Size size, {double seed = 0, double strength = 1}) {
  final double kx = size.width / 318, ky = size.height / 200;
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.6;
  for (int j = 0; j < 16; j++) {
    final path = Path();
    for (double x = -8; x <= 328; x += 8) {
      final double y = 124 + math.sin(x / 61 + seed + j * 0.07) * (52 - j * 1.2) + math.cos(x / 32 + j * 0.12) * (5 + j * 0.3) + j * 2.1;
      x < 0 ? path.moveTo(x * kx, y * ky) : path.lineTo(x * kx, y * ky);
    }
    canvas.drawPath(path, paint..color = Colors.white.withValues(alpha: (0.035 + 0.0045 * j) * strength));
  }
}

/// Canlı renkli kutu: tek bilgi, büyük rakam.
class VBoldTile extends StatelessWidget {
  const VBoldTile({super.key, required this.color, required this.child, this.onTap, this.height = 164, this.padding = const EdgeInsets.all(16)});

  final Color color;
  final Widget child;
  final VoidCallback? onTap;
  final double? height;
  final EdgeInsetsGeometry padding;

  /// Zeminin üstünde okunan yazı rengi.
  static Color inkOn(Color color) => color.computeLuminance() > 0.4 ? Colors.black : Colors.white;

  static TextStyle title(Color ink) => TextStyle(fontFamily: VText.systemFamily(15), fontSize: 15, height: 1.25, letterSpacing: -0.1, fontWeight: FontWeight.w600, color: ink);

  static TextStyle figure(Color ink, {double size = 30}) => TextStyle(
        fontFamily: VText.systemFamily(size),
        fontSize: size,
        height: 1.12,
        letterSpacing: -size * 0.018,
        fontWeight: FontWeight.w600,
        color: ink,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(VRadius.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(height: height, width: double.infinity, child: Padding(padding: padding, child: child)),
        ),
      ),
    );
  }
}

/// Buzlu cam yüzey: arkasını bulanıklaştırır.
class VGlass extends StatelessWidget {
  const VGlass({super.key, required this.child, required this.radius, this.color, this.width, this.height, this.padding, this.blur = 20});

  final Widget child;
  final double radius;
  final Color? color;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final double blur;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    final r = BorderRadius.circular(radius);
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          width: width,
          height: height,
          padding: padding,
          decoration: BoxDecoration(
            color: color ?? c.glass,
            borderRadius: r,
            border: Border.all(color: c.glassEdge, width: 0.7),
          ),
          child: child,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// ORTAK PARÇALAR
// ---------------------------------------------------------------------------

/// Kart.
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
          Expanded(child: Text(title, style: VText.title(c))),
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

/// Düz renkli, yuvarlak köşeli karede beyaz simge (iOS Ayarlar'daki gibi).
class VTile extends StatelessWidget {
  const VTile({super.key, required this.icon, required this.color, this.size = 40, this.iconColor = Colors.white, this.iconScale = 0.56});

  final IconData icon;
  final Color color;
  final double size;
  final Color iconColor;
  final double iconScale;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size * 0.25)),
      alignment: Alignment.center,
      child: Icon(icon, color: iconColor, size: size * iconScale),
    );
  }
}

/// [VTile]'ın satır başlarında kullanılan kısa yazımı.
class VIconBox extends StatelessWidget {
  const VIconBox(this.icon, {super.key, required this.color, this.size = 36});

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => VTile(icon: icon, color: color, size: size);
}

/// Cam görünümlü yuvarlak düğme.
class VGlassIconButton extends StatelessWidget {
  const VGlassIconButton({super.key, required this.icon, required this.onTap, this.size = 44, this.label});

  final IconData icon;
  final VoidCallback? onTap;
  final double size;

  /// Ekran okuyucu için ad.
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: VGlass(
          radius: size / 2,
          width: size,
          height: size,
          child: Center(child: SystemSymbol(<IconData, String>{
            VIconsLine.plus: 'plus', VIconsLine.bell: 'bell',
            VIconsLine.calendarBlank: 'calendar', VIconsLine.userCircle: 'person.crop.circle',
            VIconsLine.caretLeft: 'chevron.left', VIconsLine.pencilSimple: 'pencil',
          }[icon], icon, color: context.vc.text, size: size * 0.48)),
        ),
      ),
    );
  }
}

/// Küçük bilgi hapı ("%8 geçen aya göre").
class VChip extends StatelessWidget {
  const VChip({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = context.vc;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: c.card(radius: 999),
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
    final c = context.vc;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: c.surfaceAlt, borderRadius: BorderRadius.circular(22)),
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
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: values[i] == selected ? (identical(c, VColors.hero) ? const Color(0x47FFFFFF) : (c.isDark ? const Color(0xFF636366) : c.surface)) : c.surfaceAlt.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: values[i] == selected ? const [BoxShadow(color: Color(0x1F000000), blurRadius: 8, offset: Offset(0, 2))] : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (locked.contains(values[i])) ...[
                        Icon(VIcons.lock, size: 12, color: c.textMuted),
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
                            color: values[i] == selected ? c.text : c.textMuted,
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
  const VLedgerRow({super.key, required this.leading, required this.title, this.subtitle, this.amount, this.amountColor, this.amountSub, this.onTap, this.trailing, this.featured = false, this.inset = 16});

  final bool featured;
  final double inset;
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
        padding: EdgeInsets.symmetric(horizontal: inset, vertical: featured ? 7 : 10),
        child: LayoutBuilder(builder: (context, constraints) => Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: featured ? VText.heading(c) : VText.body(c, weight: FontWeight.w600)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, maxLines: featured ? 2 : 1, overflow: TextOverflow.ellipsis, style: featured ? VText.label(c) : VText.caption(c)),
                  ],
                ],
              ),
            ),
            if (amount != null) ...[
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.hasBoundedWidth ? constraints.maxWidth * 0.46 : 180),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(amount!, style: VText.amount(c, size: featured ? 18 : 16, color: amountColor))),
                    if (amountSub != null) ...[
                      const SizedBox(height: 2),
                      Text(amountSub!, style: VText.caption(c, color: c.textSubtle).copyWith(fontSize: 11)),
                    ],
                  ],
                ),
              ),
            ],
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ],
        )),
      ),
    );
  }
}

/// Satırları ince çizgilerle ayrılmış tek kart.
class VGroup extends StatelessWidget {
  const VGroup({super.key, required this.children, this.indent = 64});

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
        color: context.vc.track,
        child: LayoutBuilder(
          builder: (context, box) {
            double used = 0;
            final children = <Widget>[];
            for (final (ratio, color) in parts) {
              final double r = ratio.clamp(0.0, 1.0 - used);
              // Aradaki 2 piksellik boşluklar çubuğu taşırmasın.
              final double w = r * (box.maxWidth - 2 * (parts.length - 1));
              if (w <= 0.5) continue;
              used += r;
              if (children.isNotEmpty) children.add(const SizedBox(width: 2));
              children.add(Container(
                width: w,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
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
          Icon(icon, size: 44, color: c.textSubtle),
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

/// Keep keyboard clearance outside the scrollable viewport, including the Done bar.
class VAmountSheet extends StatelessWidget {
  const VAmountSheet({super.key, required this.child, this.scroll = false});
  final Widget child;
  final bool scroll;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final inset = mq.viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: math.max(inset, mq.padding.bottom)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mq.size.height * (inset > 0 ? .5 : .9)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: scroll ? SingleChildScrollView(child: child) : child,
        ),
      ),
    );
  }
}

class VHeaderGlass extends StatelessWidget {
  const VHeaderGlass({super.key, required this.tint, required this.child});
  final Color tint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final strong = tint.computeLuminance() < .4 ? .62 : .76;
    return Stack(fit: StackFit.passthrough, clipBehavior: Clip.none, children: [
      ClipRect(child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [tint.withValues(alpha: strong), tint.withValues(alpha: strong * .72)],
        )), child: child),
      )),
      Positioned(left: 0, right: 0, bottom: -18, height: 18,
        child: IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [tint.withValues(alpha: strong * .72), tint.withValues(alpha: 0)]),
        )))),
    ]);
  }
}
