import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:vultra_clean/theme/app_theme.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  test('editorial ledger text contrast in light and dark', () {
    for (final c in [VColors.light, VColors.dark]) {
      for (final background in [c.bg, c.surface, c.surfaceAlt]) {
        expect(contrast(c.text, background), greaterThanOrEqualTo(4.5));
        expect(contrast(c.textMuted, background), greaterThanOrEqualTo(4.5));
        expect(contrast(c.textSubtle, background), greaterThanOrEqualTo(4.5));
      }
      expect(contrast(c.onAction, c.action), greaterThanOrEqualTo(4.5));
    }
  });

  test('Apple typography uses documented text and display families', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      expect(VText.body(VColors.light).fontFamily, 'CupertinoSystemText');
      expect(VText.display(VColors.dark, size: 40).fontFamily, 'CupertinoSystemDisplay');
      expect(VText.amount(VColors.dark, size: 16).fontFamily, 'CupertinoSystemText');
    } finally { debugDefaultTargetPlatformOverride = null; }
  });

  test('light and dark retain identical structure tokens', () {
    expect(VColors.light.buttonRadius, VColors.dark.buttonRadius);
    expect(VColors.light.isDark, isFalse);
    expect(VColors.dark.isDark, isTrue);
  });
}
