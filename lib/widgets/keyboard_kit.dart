import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/labels.dart';
import '../theme/app_theme.dart';

/// Uygulama genelinde klavye davranışı (MaterialApp.builder içinde sarılır):
/// - Boş bir yere dokununca klavye kapanır.
/// - Bir listeyi parmakla aşağı kaydırınca klavye kapanır.
/// - iOS sayı klavyesinde "Bitti/Done" tuşu olmadığı için klavyenin üstüne
///   "Bitti" çubuğu eklenir.
class KeyboardKit extends StatefulWidget {
  const KeyboardKit({super.key, required this.child});

  final Widget child;

  static const double barHeight = 44;

  static void dismiss() => FocusManager.instance.primaryFocus?.unfocus();

  @override
  State<KeyboardKit> createState() => _KeyboardKitState();
}

class _KeyboardKitState extends State<KeyboardKit> {
  bool _numericFocused = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocusChange);
    super.dispose();
  }

  void _onFocusChange() {
    final numeric = _isNumericField(FocusManager.instance.primaryFocus);
    if (numeric != _numericFocused && mounted) setState(() => _numericFocused = numeric);
  }

  static bool _isNumericField(FocusNode? node) {
    final ctx = node?.context;
    if (ctx == null) return false;
    final editable = ctx.findAncestorWidgetOfExactType<EditableText>();
    if (editable == null || editable.focusNode != node) return false;
    final name = editable.keyboardType.toJson()['name'];
    return name == 'TextInputType.number' || name == 'TextInputType.phone';
  }

  bool _onScroll(ScrollUpdateNotification n) {
    // Yalnızca parmakla sürüklenirken ve içerik aşağı çekilirken (parmak aşağı).
    if (n.dragDetails != null && n.scrollDelta != null && n.scrollDelta! < 0) {
      KeyboardKit.dismiss();
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final keyboardUp = mq.viewInsets.bottom > 0;
    final showBar = keyboardUp && _numericFocused && defaultTargetPlatform == TargetPlatform.iOS;

    final child = NotificationListener<ScrollUpdateNotification>(
      onNotification: _onScroll,
      child: GestureDetector(
        // Düğmeler ve metin alanları dokunuşu kendileri alır; buraya yalnızca
        // boş alana yapılan dokunuşlar düşer.
        behavior: HitTestBehavior.translucent,
        onTap: KeyboardKit.dismiss,
        child: widget.child,
      ),
    );

    final c = context.vc;
    // Ağaç yapısı her zaman aynı kalır (yoksa sayfaların durumu sıfırlanır);
    // çubuk yalnızca görünür/gizli olur.
    return Stack(
      children: [
        Positioned.fill(
          child: MediaQuery(
            // Sayfalar çubuğun arkasında kalmasın diye klavye yüksekliğine çubuğu ekle.
            data: showBar
                ? mq.copyWith(viewInsets: mq.viewInsets.copyWith(bottom: mq.viewInsets.bottom + KeyboardKit.barHeight))
                : mq,
            child: child,
          ),
        ),
        if (showBar)
          Positioned(
            left: 0,
            right: 0,
            bottom: mq.viewInsets.bottom,
            height: KeyboardKit.barHeight,
            child: Container(
              decoration: BoxDecoration(
                color: c.surface,
                border: Border(top: BorderSide(color: c.border)),
              ),
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: TextButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  KeyboardKit.dismiss();
                },
                child: Text(
                  context.l10n.keyboardDone,
                  style: VText.body(c, color: c.accent, weight: FontWeight.w600),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
