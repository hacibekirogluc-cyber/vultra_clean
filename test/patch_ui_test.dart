import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vultra_clean/theme/app_theme.dart';
import 'package:vultra_clean/theme/vultra.dart';
import 'package:vultra_clean/categories.dart';

void main() {
  test('every selectable category has a unique system symbol', () {
    final names = SpendCategories.pickable.map((c) => CategoryTile.symbols[c.id]);
    expect(names, everyElement(isNotNull));
    expect(names.toSet(), hasLength(names.length));
  });

  for (final size in [const Size(320, 568), const Size(440, 956)]) {
    testWidgets('amount form is scrollable above keyboard on $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final keyboard = size.height * .4;
      await tester.pumpWidget(MaterialApp(home: MediaQuery(
        data: MediaQueryData(size: size, viewInsets: EdgeInsets.only(bottom: keyboard)),
        child: const Align(alignment: Alignment.bottomCenter, child: VAmountSheet(
          scroll: true, child: Column(children: [Text('Amount'), SizedBox(height: 900), Text('Save')]),
        )),
      )));
      final view = find.byType(SingleChildScrollView);
      expect(tester.getTopLeft(view).dy, greaterThan(24));
      expect(tester.getSize(view).height, lessThanOrEqualTo(size.height / 2));
      expect(tester.getBottomLeft(view).dy, lessThanOrEqualTo(size.height - keyboard));
      await tester.ensureVisible(find.text('Save'));
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(find.text('Save')).dy, lessThanOrEqualTo(size.height - keyboard));
    });
  }

  testWidgets('launch completes once and respects reduced motion', (tester) async {
    Widget app(bool reduce) => MaterialApp(home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduce),
      child: const VultraLaunch(child: SizedBox.expand()),
    ));
    await tester.pumpWidget(app(false));
    expect(find.text('Vultra'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Vultra'), findsNothing);
    await tester.pumpWidget(app(false));
    expect(find.text('Vultra'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(true));
    expect(find.text('Vultra'), findsNothing);
  });
}
