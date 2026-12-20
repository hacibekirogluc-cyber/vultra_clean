import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vultra_clean/update_notice.dart';

void main() {
  test('sürüm karşılaştırması', () {
    expect(UpdateNotice.isNewer('1.2.1', '1.2.0'), isTrue);
    expect(UpdateNotice.isNewer('1.10.0', '1.9.2'), isTrue);
    expect(UpdateNotice.isNewer('1.2', '1.2.0'), isFalse);
    expect(UpdateNotice.isNewer('1.1.2', '1.2.0'), isFalse);
  });

  test('koddaki sürüm pubspec ile aynı', () {
    final line = File('pubspec.yaml').readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
    expect(line.split(':')[1].trim().split('+').first, UpdateNotice.appVersion);
  });
}
