import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:vultra_clean/cash_calendar.dart';
import 'package:vultra_clean/debt.dart';
import 'package:vultra_clean/finance.dart';
import 'package:vultra_clean/market.dart';
import 'package:vultra_clean/l10n/labels.dart';
import 'package:vultra_clean/screens/analysis_screen.dart';
import 'package:vultra_clean/screens/banka_screen.dart';
import 'package:vultra_clean/screens/dashboard_screen.dart';
import 'package:vultra_clean/screens/home_screen.dart';
import 'package:vultra_clean/screens/login_screen.dart';
import 'package:vultra_clean/screens/onboarding_screen.dart';
import 'package:vultra_clean/screens/quick_setup_screen.dart';
import 'package:vultra_clean/screens/transactions_screen.dart';
import 'package:vultra_clean/theme/app_theme.dart';
import 'package:vultra_clean/theme/vultra.dart';
import 'package:vultra_clean/widgets/bank_card.dart';
import 'package:vultra_clean/widgets/bank_wallet.dart';
import 'package:vultra_clean/widgets/month_summary.dart';
import 'package:vultra_clean/widgets/expense_sheet.dart';

/// Ekranları telefon boyutunda açar; taşma ya da hata varsa test düşer.
/// Görüntüler build/ekranlar klasörüne yazılır. Veriler uydurmadır.

const Key _shot = Key('ekran');
final bool _save = Platform.environment.containsKey('CI');

/// Paketin bu bilgisayardaki dosyası (pub get'in yazdığı listeden).
String? _packageFile(String package, String path) {
  final config = File('.dart_tool/package_config.json');
  if (!config.existsSync()) return null;
  for (final p in (jsonDecode(config.readAsStringSync()) as Map)['packages'] as List) {
    if (p['name'] == package) return config.absolute.uri.resolve('${p['rootUri']}/$path').toFilePath();
  }
  return null;
}

Future<void> _loadFonts() async {
  final String? root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  Future<ByteData> read(String path) async => ByteData.sublistView(await File(path).readAsBytes());
  final dir = '$root/bin/cache/artifacts/material_fonts';
  if (File('$dir/Roboto-Regular.ttf').existsSync()) {
    for (final family in ['Roboto', 'CupertinoSystemText', 'CupertinoSystemDisplay', '.SF UI Text', '.SF UI Display', 'FlutterTest']) {
      final loader = FontLoader(family);
      for (final weight in ['Regular', 'Medium', 'Bold']) {
        loader.addFont(read('$dir/Roboto-$weight.ttf'));
      }
      await loader.load();
    }
  }
  final cupertino = _packageFile('cupertino_icons', 'assets/CupertinoIcons.ttf');
  if (cupertino != null) await (FontLoader('packages/cupertino_icons/CupertinoIcons')..addFont(read(cupertino))).load();
  for (final (family, file) in [('PhosphorFill', 'Phosphor-Fill'), ('PhosphorRegular', 'Phosphor-Regular')]) {
    await (FontLoader(family)..addFont(read('assets/fonts/phosphor/$file.ttf'))).load();
  }
}

Future<void> _seed({bool empty = false}) async {
  final now = DateTime.now();
  String at(int day) => DateTime(now.year, now.month, day, 12).toIso8601String();
  for (final name in ['incomes', 'investments', 'spending', 'settings', 'transactions']) {
    await Hive.openBox(name, bytes: Uint8List(0));
  }
  SharedPreferences.setMockInitialValues({});
  if (empty) return;
  final due = DateTime(now.year, now.month, DateTime(now.year, now.month + 1, 0).day);
  await Hive.box('incomes').add({'title': 'Maaş', 'amount': '52000', 'isRecurring': true, 'isGross': false, 'date': DateTime(now.year, now.month).toIso8601String()});
  await Hive.box('spending').addAll([
    {'category': 'Kahve', 'note': '', 'amount': 165, 'date': at(1)},
    {'category': 'Market', 'note': 'Migros', 'amount': 5310.4, 'date': at(1), 'card': 'g', 'statementId': 's'},
    {'category': 'Yemek', 'note': 'Örnek Lokanta', 'amount': 3480, 'date': at(1), 'card': 'g', 'statementId': 's'},
    {
      'category': 'Giyim',
      'note': 'Örnek Giyim Mağazası Uzun İsimli Şube',
      'amount': 1520,
      'date': at(1),
      'card': 'g',
      'statementId': 's',
      'installmentNo': 2,
      'installmentOf': 6,
      'installmentEach': 1520,
    },
  ]);
  SharedPreferences.setMockInitialValues({
    Finance.debtsKey: jsonEncode([
      Debt(
        id: 'g',
        bankName: 'Garanti BBVA',
        amount: 14250,
        limit: 40000,
        payDay: due.day,
        type: 'Kredi Kartı',
        last4: '0000',
        statement: CardStatement(id: 's', cut: DateTime(now.year, now.month), due: due, debt: 14250, minimum: 2850, rate: 3.08),
      ).toJson(),
      Debt(id: 'i', bankName: 'İş Bankası', amount: 127380, monthlyInstallment: 5790, payDay: 17, type: 'Kredi', totalMonths: 36, paidMonths: 14).toJson(),
      Debt(id: 'a', bankName: 'Akbank', amount: 0, limit: 30000, payDay: 9, type: 'Kredi Kartı', isPaidThisMonth: true, paidAmount: 8910).toJson(),
      Debt(id: 't', bankName: 'TEB', amount: 5000, limit: 12000, interestRate: 4.25, payDay: 28, type: 'Ek Hesap').toJson(),
    ]),
  });
}

Future<void> _open(WidgetTester tester, Widget screen, {Size size = const Size(390, 844), bool dark = false, String lang = 'tr', bool settle = true, double textScale = 1.0}) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  tester.view.padding = const FakeViewPadding(top: 94, bottom: 68);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(RepaintBoundary(
    key: _shot,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: Locale(lang),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: _withFont(dark ? VTheme.dark() : VTheme.light()),
      builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)), child: child!),
      home: Scaffold(body: screen),
    ),
  ));
  // Kısayol rehberindeki çizim hiç durmaz; orada tek kare yeter.
  settle ? await tester.pumpAndSettle() : await tester.pump(const Duration(milliseconds: 1400));
}

/// Düğme yazıları telefonda sistem yazı tipini alır; testte kutu çıkmasın.
ThemeData _withFont(ThemeData t) {
  ButtonStyle? font(ButtonStyle? s) => s?.copyWith(textStyle: WidgetStatePropertyAll(s.textStyle?.resolve({})?.copyWith(fontFamily: 'Roboto')));
  return t.copyWith(
    elevatedButtonTheme: ElevatedButtonThemeData(style: font(t.elevatedButtonTheme.style)),
    textButtonTheme: TextButtonThemeData(style: font(t.textButtonTheme.style)),
  );
}

/// Testler gölgeleri düz şerit çizer; görüntüde gerçek gölge görünsün.
Future<void> _shadows(WidgetTester tester, {required bool real}) async {
  debugDisableShadows = !real;
  void repaint(RenderObject o) {
    o.markNeedsPaint();
    o.visitChildren(repaint);
  }

  repaint(tester.renderObject(find.byKey(_shot)));
  await tester.pump();
}

/// Hata varsa hangi satırdan geldiğini de yazar.
void _noErrors(WidgetTester tester) {
  final Object? e = tester.takeException();
  expect(e, isNull, reason: e is FlutterError ? e.toStringDeep() : null);
}

Future<void> _capture(WidgetTester tester, String name) async {
  _noErrors(tester);
  if (!_save) return;
  await _shadows(tester, real: true);
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_shot));
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory('build/ekranlar').create(recursive: true);
    await File('build/ekranlar/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
  });
  await _shadows(tester, real: false);
}

void main() {
  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();
    await _loadFonts();
  });
  tearDown(Hive.close);

  for (final dark in [false, true]) {
    testWidgets('Yeni Harcama klavyenin üstünde yarım ekran ($dark)', variant: ios, (tester) async {
      await _seed(empty: true);
      await _open(tester, Builder(builder: (context) => TextButton(
        onPressed: () => showExpenseSheet(context), child: const Text('Open'),
      )), dark: dark);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 720);
      await tester.pumpAndSettle();
      final heading = find.text('Yeni Harcama');
      final field = find.byType(TextField).first;
      expect(tester.getTopLeft(heading).dy, greaterThanOrEqualTo(844 - 360 - 422));
      expect(tester.getBottomLeft(field).dy, lessThanOrEqualTo(844 - 360));
      await tester.enterText(field, '554');
      await tester.pump();
      expect(find.text('554'), findsOneWidget);
      await _capture(tester, dark ? 'expense_keyboard_dark' : 'expense_keyboard_light');
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.text('554'), findsOneWidget);
      final save = find.byType(ElevatedButton);
      expect(tester.getBottomLeft(save).dy, lessThanOrEqualTo(844 - 34 - 24));
      await _capture(tester, dark ? 'expense_dark' : 'expense_light');
      Navigator.of(tester.element(heading)).pop();
      await tester.pumpAndSettle();
    });

    testWidgets('beş sekme, bütçe ve vade ($dark)', variant: ios, (tester) async {
      await _seed();
      final mode = dark ? 'koyu' : 'acik';
      final screens = <Widget>[const HomeScreen(), const DashboardScreen(), const TransactionsScreen(), const BankaScreen(), const AnalysisScreen()];
      for (final (i, screen) in screens.indexed) {
        if (i == 1) {
          await Hive.box('investments').addAll([
            for (final (title, amount) in [('Birikim', 45000), ('Yatırım fonu', 30000)])
              {'title': title, 'amount': amount.toString(), 'unit': 'TRY', 'date': DateTime.now().toIso8601String()},
          ]);
        }
        if (i == 3) {
          final rows = await Finance.loadDebtMaps();
          rows[1]['bankName'] = 'Garanti BBVA';
          rows[3]['bankName'] = 'Garanti BBVA';
          rows[2]['amount'] = 3600.25;
          rows.add({...rows[2], 'id': 'yk', 'bankName': 'Yapı Kredi', 'amount': 1200.0});
          await Finance.saveDebtMaps(rows);
        }
        int tapped = -1;
        await _open(tester, Stack(fit: StackFit.expand, children: [
          screen,
          Align(alignment: Alignment.bottomCenter, child: VultraNav(index: i, select: (v) => tapped = v)),
        ]), dark: dark);
        expect(find.byType(Wordmark), findsOneWidget);
        final surface = find.byKey(const Key('nav-surface'));
        expect(tester.getRect(surface).bottom, 844);
        expect(tester.getRect(surface).width, 390);
        expect(tester.widget<ColoredBox>(surface).color.a, 1);
        if (i == 0) {
          expect(tester.widget<MoneyFocus>(find.byType(MoneyFocus).first).value, closeTo(22608.75, .001));
          expect(find.byKey(const Key('upcoming-i')), findsOneWidget);
        }
        if (i == 3) {
          expect(find.text('Yapı Kredi'), findsOneWidget);
          expect(find.text('Akbank'), findsOneWidget);
          expect(find.descendant(of: find.byKey(const Key('wallet-product-i')),
            matching: find.textContaining('5.790 ₺')), findsOneWidget);
          expect(tester.getBottomRight(find.text('Ekstre yükle')).dy,
              lessThan(tester.getTopLeft(find.byType(VultraNav)).dy));
        }
        await _capture(tester, 'vultra_${i}_$mode');
        if (i == 0) {
          expect(find.descendant(of: find.byType(MonthSummary), matching: find.text('9.075 ₺')), findsOneWidget);
          expect(find.descendant(of: find.byType(MonthSummary), matching: find.text('20.316,25 ₺')), findsOneWidget);
          expect(find.descendant(of: find.byType(MonthSummary), matching: find.text('22.608,75 ₺')), findsOneWidget);
          await tester.tap(find.byType(MonthSummary));
          await tester.pumpAndSettle();
          expect(find.text('Net nakit harcama'), findsOneWidget);
          expect(find.text('8.910 ₺'), findsOneWidget);
          await _capture(tester, 'vultra_budget_$mode');
          Navigator.of(tester.element(find.text('Net nakit harcama'))).pop();
          await tester.pumpAndSettle();
        }
        await tester.tap(find.descendant(of: find.byType(VultraNav), matching: find.text('Bankalar')));
        expect(tapped, 3);
        if (i == 2) {
          await tester.enterText(find.byKey(const Key('entry-search')), 'migros');
          await tester.pumpAndSettle();
          expect(find.text('Migros'), findsWidgets);
          expect(find.text('Örnek Lokanta'), findsNothing);
        }
      }
    });

    final String mode = dark ? 'koyu' : 'acik';

    testWidgets('cüzdan ve açık kart ($mode)', variant: ios, (tester) async {
      await _seed();
      await _open(tester, const HomeScreen(), dark: dark);
      expect(find.byType(BankCardFace), findsWidgets);
      expect(tester.widget<BankCardFace>(find.byType(BankCardFace).first).compact, isTrue);
      expect(find.byType(Wordmark), findsOneWidget);
      expect(find.byType(MonthSummary), findsOneWidget);
      expect(find.text('Borçlarım'), findsOneWidget);
      expect(find.text('Ekstre yükle'), findsOneWidget);
      for (final (key, type, amount) in [('card', 'Kredi Kartı', 14250), ('overdraft', 'Ek Hesap', 5000), ('loan', 'Kredi', 127380)]) {
        final row = find.byKey(ValueKey('home-debt-$key'));
        expect(row, findsOneWidget);
        final due = (await DebtStore.load()).where((d) => d.type == type && d.isDueThisMonth(DateTime.now())).fold<double>(0, (sum, d) => sum + d.due);
        expect(tester.widget<Text>(find.byKey(ValueKey('home-debt-$key-remaining'))).data, MarketSettings.instance.moneyWhole(amount));
        expect(tester.widget<Text>(find.byKey(ValueKey('home-debt-$key-due'))).data, MarketSettings.instance.moneyWhole(due));
      }
      await _capture(tester, '1_ana_sayfa_$mode');

      // İlk kart: son ödemesi en yakın olan.
      await Scrollable.ensureVisible(tester.element(find.byType(BankCardFace).first), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BankCardFace).first);
      await tester.pumpAndSettle();
      expect(find.byType(BankCardFace).evaluate().any((e) => !(e.widget as BankCardFace).compact), isTrue);
      await _capture(tester, '2_kart_acik_$mode');
      await tester.tap(find.bySemanticsLabel('Geri'));
      await tester.pumpAndSettle();
      expect(find.byType(BankCardFace), findsWidgets);
      await tester.scrollUntilVisible(find.text('Hareketler'), 240, scrollable: find.byType(Scrollable).first);
      await Scrollable.ensureVisible(tester.element(find.text('Hareketler')), alignment: 0.2);
      await tester.pumpAndSettle();
      await _capture(tester, '1b_hareketler_$mode');
      _noErrors(tester);
    });

    testWidgets('borçlar ve kart ayrıntısı ($mode)', variant: ios, (tester) async {
      await _seed();
      await _open(tester, const BankaScreen(), dark: dark);
      await _capture(tester, '3_borclar_$mode');
      await tester.tap(find.text('Garanti BBVA'));
      await tester.pumpAndSettle();
      expect(find.text('Ne kadar ödeyeceksin?'), findsOneWidget);
      await _capture(tester, '4_kart_ayrinti_$mode');

      await tester.tap(find.text('Asgari'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ElevatedButton).first);
      await tester.pumpAndSettle();
      final paid = (await DebtStore.load()).firstWhere((d) => d.id == 'g');
      expect(paid.paidAmount, 2850);
      expect(paid.amount, 11400);
      _noErrors(tester);
    });

    testWidgets('aynı bankada üç ürün, sabit toplam ($mode)', variant: ios, (tester) async {
      await _seed();
      final rows = await Finance.loadDebtMaps();
      rows[2]['amount'] = 3600.25;
      rows[1]['bankName'] = 'Garanti BBVA';
      rows[3]['bankName'] = 'Garanti BBVA';
      await Finance.saveDebtMaps(rows);
      await _open(tester, const BankaScreen(), dark: dark);
      String amount(String id) => id == 'wallet-total'
          ? MarketSettings.instance.money(tester.widget<MoneyFocus>(find.byKey(Key(id))).value)
          : tester.widget<Text>(find.byKey(Key(id))).data!;
      final total = amount('wallet-total');
      expect(total, MarketSettings.instance.money(150230.25));
      expect(amount('wallet-bank-total'), '146.630 ₺');
      for (final id in ['g', 'i', 't']) {
        expect(find.byKey(Key('wallet-product-$id')), findsOneWidget);
      }
      await _capture(tester, 'wallet_$mode');
      await tester.tap(find.text('Akbank'));
      await tester.pumpAndSettle();
      expect(amount('wallet-total'), total);
      expect(amount('wallet-bank-total'), '3.600,25 ₺');
      expect(find.byKey(const Key('wallet-product-g')), findsNothing);
      expect(find.byKey(const Key('wallet-product-a')), findsOneWidget);
      await tester.fling(find.byKey(const Key('wallet-bank-akbank')), const Offset(-200, 0), 800);
      await tester.pumpAndSettle();
      expect(amount('wallet-bank-total'), '146.630 ₺');
      _noErrors(tester);
    });

    testWidgets('seçili bankaya kredi ekleme formu ($mode)', variant: ios, (tester) async {
      await _seed();
      final rows = await Finance.loadDebtMaps();
      await Finance.saveDebtMaps([rows.first]);
      await _open(tester, const BankaScreen(), dark: dark);
      await tester.tap(find.byKey(const Key('wallet-add-here')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-Kredi')));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsWidgets);
      _noErrors(tester);
    });

    testWidgets('analiz ($mode)', variant: ios, (tester) async {
      await _seed();
      await _open(tester, const AnalysisScreen(), dark: dark);
      // Only the coffee was paid in cash. All three card purchases are in the statement.
      const left = 52000 - 165 - 8910 - (14250 + 5790 + 276.25);
      await _capture(tester, '5_analiz_$mode');
      await tester.scrollUntilVisible(find.byKey(const Key('payment-month-0')), 220, scrollable: find.byType(Scrollable).first);
      await Scrollable.ensureVisible(tester.element(find.byKey(const Key('payment-month-0'))), alignment: .45);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.byKey(const Key('budget-left'))).data, MarketSettings.instance.money(left));
      await tester.tap(find.byKey(const Key('payment-month-0')));
      await tester.pumpAndSettle();
      expect(find.text('Kart taksitleri'), findsOneWidget);
      expect(find.text(MarketSettings.instance.money(7310)), findsWidgets);
      await _capture(tester, 'plan_$mode');
    });

    testWidgets('ekstre yükleme penceresi ($mode)', variant: ios, (tester) async {
      const channel = MethodChannel('vultra/statement');
      final now = DateTime.now();
      String day(DateTime d) => d.toIso8601String().substring(0, 10);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method != 'pick') return null;
        return {
          'status': 'ok',
          'json': jsonEncode({
            'bank': 'Garanti BBVA',
            'last4': '0000',
            'debt': 250000,
            'minimum': 50000,
            'limit': 4000000,
            'rate': 3.5,
            'cut': day(now),
            'due': day(now.add(const Duration(days: 10))),
            'entries': [
              {'title': 'MIGROS ORNEK', 'cents': 100000, 'kind': 'purchase', 'date': day(now), 'section': '', 'card': '0000'},
              {'title': 'XYZ TIC LTD', 'cents': 150000, 'kind': 'purchase', 'date': day(now), 'section': '', 'card': '0000'},
            ],
          }),
        };
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

      await _seed(empty: true);
      await _open(tester, const HomeScreen(), dark: dark);
      await _capture(tester, '6_bos_cuzdan_$mode');
      await tester.tap(find.text('Ekstre yükle'));
      await tester.pumpAndSettle();
      await _capture(tester, '7_ekstre_giris_$mode');
      await tester.tap(find.text('PDF seç'));
      await tester.pumpAndSettle();
      expect(find.text('2 harcama, toplam tutuyor'), findsOneWidget);
      expect(Hive.box('spending').length, 0);
      expect(await DebtStore.load(), isEmpty);
      await _capture(tester, '8_ekstre_ilk_kontrol_$mode');
      final review = find.text('Kategorileri isteğe bağlı kontrol et');
      final hide = find.text('Kategori kontrolünü kapat');
      await tester.ensureVisible(review);
      expect(find.text('2 harcamanın 1 tanesi kategorilendirildi.'), findsOneWidget);
      expect(find.text('1 kategorisiz harcama Diğer olarak kaydedilecek. Kontrol etmek zorunlu değil.'), findsOneWidget);
      expect(find.text('Kategorisi ne olsun? Bir daha sormayız.'), findsNothing);
      await _capture(tester, '8_ekstre_kontrol_$mode');
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(hide, findsOneWidget);
      expect(find.text('Kategorisi ne olsun? Bir daha sormayız.'), findsOneWidget);
      await _capture(tester, '8b_ekstre_istege_bagli_$mode');
      await tester.tap(hide);
      await tester.pumpAndSettle();
      expect(find.text('Kategorisi ne olsun? Bir daha sormayız.'), findsNothing);
      await tester.tap(find.text('Deftere ekle'));
      await tester.pumpAndSettle();
      expect(Hive.box('spending').length, 2);
      final records = Hive.box('spending').values.cast<Map>();
      expect(records.singleWhere((r) => r['note'].toString().contains('Migros'))['category'], 'Market');
      expect(records.singleWhere((r) => r['note'].toString().contains('Xyz'))['category'], 'Diğer');
      final card = (await DebtStore.load()).single;
      expect(card.amount, 2500);
      expect(card.limit, 40000);
      expect(card.statementDay, now.day);
      expect(find.text('2 harcama eklendi'), findsOneWidget);
      _noErrors(tester);
    });
  }

  for (final dark in [false, true]) {
    final String mode = dark ? 'koyu' : 'acik';
    testWidgets('karşılama ve yenilikler ($mode)', variant: ios, (tester) async {
      await _seed();
      await _open(tester, const OnboardingScreen(), dark: dark);
      await _capture(tester, '10_karsilama_1_$mode');
      await tester.tap(find.text('Devam'));
      await tester.pumpAndSettle();
      await _capture(tester, '10_karsilama_2_$mode');
      await tester.tap(find.text('Devam'));
      await tester.pumpAndSettle();
      await _capture(tester, '10_karsilama_3_$mode');
      await _open(tester, const NewsScreen(), dark: dark);
      await _capture(tester, '11_yenilikler_$mode');
    });

    testWidgets('harcama ($mode)', variant: ios, (tester) async {
      await _seed();
      await _open(tester, const TransactionsScreen(), dark: dark);
      await _capture(tester, '12_harcama_$mode');
    });

    testWidgets('ana sayfanın altı, plan ve giriş ($mode)', variant: ios, (tester) async {
      await _seed();
      QuickSetupCard.visible.value = true;
      addTearDown(() => QuickSetupCard.visible.value = false);
      await _open(tester, const HomeScreen(), dark: dark);
      await tester.scrollUntilVisible(find.text('Tek tuşla harcama kur'), 250, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(find.text('Tek tuşla harcama kur'), findsOneWidget);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 2400));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -420));
      await tester.pumpAndSettle();
      await _capture(tester, '15a_ana_sayfa_orta_$mode');
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -520));
      await tester.pumpAndSettle();
      await _capture(tester, '15_ana_sayfa_alt_$mode');
      await _open(tester, const DashboardScreen(), dark: dark);
      await _capture(tester, '16_plan_$mode');
      await _open(tester, const LoginScreen(), dark: dark);
      await _capture(tester, '17_giris_$mode');
    });

    testWidgets('kısayol rehberi ($mode)', variant: ios, (tester) async {
      await _seed();
      for (final method in QuickMethod.values) {
        await _open(tester, QuickSetupScreen(key: ValueKey(method), initial: method), dark: dark, settle: false);
        await _capture(tester, '18_kisayol_${method.name}_$mode');
      }
    });
  }

  test('Maaş öncesi açık, aynı gün önceliği ve kısa ay', () async {
    await _seed(empty: true);
    final box = Hive.box('incomes');
    await box.addAll([
      {'title': 'Maaş', 'date': '2027-01-01', 'isRecurring': true, 'amount': 30000, 'incomeDay': 31},
      {'title': 'Geçmiş', 'date': '2027-02-01', 'amount': 7000, 'incomeDay': 2},
      {'title': 'Belirsiz', 'date': '2027-02-01', 'amount': 9000},
      {'title': 'Alındı', 'date': '2027-02-01', 'amount': 1000, 'incomeDay': 25, 'receivedMonths': [202702]},
    ]);
    Debt card(int day, double amount) => Debt(bankName: 'Test', amount: amount, payDay: day, type: DebtType.creditCard);
    final plan = CashCalendar.build(now: DateTime(2027, 2, 10), cash: 5000, incomes: box,
      debts: [card(4, 1000), card(15, 6000.25), card(28, 500), card(18, 1100)..isPaidThisMonth = true]);
    expect(plan.unscheduled, ['Geçmiş', 'Belirsiz']);
    expect(plan.events.map((e) => e.day), [10, 15, 28, 28]);
    expect(plan.firstGap, 15);
    expect(plan.firstGapAmount, 200025);
    expect(plan.minimum, -250025);
    expect(plan.peakDay, 28);
    expect(plan.end, 2749975);
    final safe = CashCalendar.build(now: DateTime(2027, 2, 10), cash: 1000, incomes: box, debts: [card(12, 1000)]);
    expect(safe.firstGap, isNull);
    expect(safe.minimum, 0);
    expect(safe.end, 3000000);
  });

  for (final dark in [false, true]) {
    testWidgets('Ödeme takvimi tarihi ve tutarı gösterir ($dark)', variant: ios, (tester) async {
      await _seed(empty: true);
      final now = DateTime.now();
      final last = DateTime(now.year, now.month + 1, 0).day;
      final due = (now.day + 2).clamp(1, last);
      await Hive.box('incomes').add({'title': 'Maaş', 'date': DateTime(now.year, now.month).toIso8601String(),
          'isRecurring': true, 'amount': 52000, 'incomeDay': (now.day + 5).clamp(1, last)});
      await Finance.setOpening(now, 8000);
      SharedPreferences.setMockInitialValues({
        Finance.debtsKey: jsonEncode([
          Debt(id: 'one', bankName: 'Garanti BBVA', amount: 12000, payDay: due, type: DebtType.creditCard).toJson(),
          Debt(id: 'two', bankName: 'Yapı Kredi', amount: 3000, payDay: last, type: DebtType.creditCard).toJson(),
        ]),
      });
      await _open(tester, const HomeScreen(), dark: dark);
      await tester.tap(find.text('Takvim'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cash-headline')), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('cash-low'))).data, '4.000 ₺');
      expect(find.text('Maaş'), findsOneWidget);
      expect(find.text('45.000 ₺'), findsWidgets);
      await _capture(tester, dark ? 'vultra_calendar_dark' : 'vultra_calendar_light');
    });
  }

  testWidgets('Gelir onayı yalnızca seçilen ayı etkiler ve geri alınabilir', variant: ios, (tester) async {
    await _seed();
    final now = DateTime.now();
    final next = DateTime(now.year, now.month + 1);
    final box = Hive.box('incomes');
    expect(Finance.incomeStatus(box, now.year, now.month).pending, 52000);
    for (final received in [true, false]) {
      await _open(tester, const DashboardScreen());
      await tester.tap(find.text('Maaş'));
      await tester.pumpAndSettle();
      if (received) {
        await tester.tap(find.byKey(const ValueKey('income-day-true')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Her ayın 3. günü').last);
        await tester.pumpAndSettle();
      }
      final toggle = find.descendant(of: find.byKey(const Key('income-received')), matching: find.byType(Switch));
      expect(tester.widget<Switch>(toggle).value, !received);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      if (received) await _capture(tester, 'vultra_receipt');
      await tester.tap(find.byKey(const Key('entry-save')));
      await tester.pumpAndSettle();
      expect(box.getAt(0)['incomeDay'], 3);
      final status = Finance.incomeStatus(box, now.year, now.month);
      expect(status.planned, 52000);
      expect(status.received, received ? 52000 : 0);
      expect(Finance.incomeStatus(box, next.year, next.month).received, 0);
      await _open(tester, const HomeScreen());
      expect(tester.widget<MoneyFocus>(find.byType(MoneyFocus).first).value, closeTo(22608.75, .001));
      expect(tester.widget<Text>(find.byKey(const Key('income-available'))).data,
          received ? 'Bugün kullanılabilir  22.608,75 ₺' : 'Bugün kullanılabilir  0 ₺');
      if (received) await _capture(tester, 'vultra_received');
    }
  });

  test('Tek seferlik gelir, birden fazla ay ve brüt maaş', () async {
    await _seed(empty: true);
    final box = Hive.box('incomes');
    final salary = {'date': '2026-12-01', 'isRecurring': true, 'isGross': true, 'grossAmount': 65000};
    await box.add({...salary, 'date': '2026-11-01', 'grossAmount': 50000});
    await box.add({...salary, 'receivedMonths': [202612]});
    await box.add({'date': '2026-12-10', 'amount': '3200.50', 'isRecurring': false});
    final dec = Finance.incomeStatus(box, 2026, 12);
    expect(dec.received, Finance.netSalaryTR(box, 65000, 12, 2026));
    expect(dec.pending, 3200.5);
    final jan = Finance.incomeStatus(box, 2027, 1);
    expect(jan.received, 0);
    expect(jan.pending, Finance.netSalaryTR(box, 65000, 1, 2027));
    final both = Finance.receiptMonths(box.getAt(1), 2027, 1, true);
    expect(both, [202612, 202701]);
    expect(Finance.receiptMonths({'receivedMonths': both}, 2026, 12, false), [202701]);
  });

  testWidgets('ek hesap ve kredi ayrıntısı korunuyor', variant: ios, (tester) async {
    await _seed();
    await _open(tester, const BankaScreen());
    await tester.tap(find.byKey(const Key('wallet-browse')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pick-teb')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('TEB'));
    await tester.pumpAndSettle();
    expect(find.text('Bu ayın faizini ödedim'), findsOneWidget);
    expect(find.text('Günlük faiz maliyeti'), findsOneWidget);
    expect(find.text('Faiz oranı'), findsOneWidget);
    await _capture(tester, '13_ek_hesap');
    await tester.tap(find.bySemanticsLabel('Geri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('İş Bankası'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('İş Bankası'));
    await tester.pumpAndSettle();
    expect(find.text('Taksitler'), findsWidgets);
    await _capture(tester, '14_kredi');
  });

  testWidgets('cüzdan küçük ekran ve ana sayfa kısayolu', variant: ios, (tester) async {
    await _seed();
    BankaScreen.segmentRequest.value = DebtType.overdraft;
    await _open(tester, const BankaScreen(), size: const Size(320, 667), lang: 'en', textScale: 1.3);
    expect(find.byKey(const Key('wallet-product-t')), findsOneWidget);
    await _capture(tester, 'wallet_narrow');
  });

  test('Yıl geçişinde yalnız gerçekleşen hareketler bir defa devreder', () async {
    await _seed(empty: true);
    final dec = DateTime(2026, 12);
    final jan = DateTime(2027, 1);
    await Finance.resetMonthlyIfNeeded(at: dec);
    await Finance.setOpening(dec, 2000.50);
    await Hive.box('incomes').addAll([
      {'date': '2026-12-01', 'isRecurring': true, 'amount': 1000, 'receivedMonths': [202612]},
      {'date': '2026-12-02', 'amount': 7000},
    ]);
    await Hive.box('spending').addAll([
      {'date': '2026-12-03', 'amount': 400},
      {'date': '2026-12-04', 'amount': -10},
      {'date': '2026-12-05', 'amount': 500, 'card': 'card'},
      {'date': '2027-01-03', 'amount': 5000},
    ]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(Finance.debtsKey, jsonEncode([
      {'id': 'card', 'type': 'Kredi Kartı', 'paidAmount': 150.25, 'amount': 350,
        'paymentHistory': [{'date': '2026-12-07', 'amount': 150.25}]},
      {'id': 'loan', 'type': 'Kredi', 'amount': 10000, 'monthlyInstallment': 200},
      {'id': 'paid', 'isPaidThisMonth': true, 'paidAmount': 100, 'amount': 0},
    ]));
    await Finance.resetMonthlyIfNeeded(at: jan);
    expect(Finance.opening(jan), 2360.25);
    expect((await Finance.loadDebtMaps()).first.containsKey('paidAmount'), isFalse);
    await Finance.resetMonthlyIfNeeded(at: jan);
    expect(Finance.opening(jan), 2360.25);
    await Finance.resetMonthlyIfNeeded(at: DateTime(2027, 3));
    expect(Finance.opening(DateTime(2027, 3)), -2639.75);
  });

  testWidgets('Devreden bakiye düzeltmesi ve net nakit', variant: ios, (tester) async {
    await _seed();
    await _open(tester, Stack(fit: StackFit.expand, children: [
      const HomeScreen(),
      Align(alignment: Alignment.bottomCenter, child: VultraNav(index: 0, select: (_) {})),
    ]));
    await tester.tap(find.byType(MonthSummary));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('opening-edit')));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('opening-field'));
    await tester.enterText(field, '3,1,2');
    await tester.tap(find.byKey(const Key('opening-save')));
    await tester.pumpAndSettle();
    expect(find.text('Geçerli bir tutar gir.'), findsOneWidget);
    await tester.enterText(field, '35.000,50');
    await tester.tap(find.byKey(const Key('opening-save')));
    await tester.pumpAndSettle();
    expect(Finance.opening(DateTime.now()), 35000.50);
    expect(tester.widget<MoneyFocus>(find.byType(MoneyFocus).first).value, 57609.25);
    expect(find.text('Bugün kullanılabilir  5.609,25 ₺'), findsOneWidget);
    expect(tester.getBottomLeft(find.byKey(const Key('upcoming-g'))).dy,
        lessThanOrEqualTo(tester.getTopLeft(find.byType(VultraNav)).dy));
    await _capture(tester, 'vultra_opening');
    await tester.tap(find.byType(MonthSummary));
    await tester.pumpAndSettle();
    expect(find.text('25.925,50 ₺'), findsOneWidget);
    await _capture(tester, 'vultra_cashflow');
    await Finance.setOpening(DateTime.now(), 100);
    expect(Finance.opening(DateTime.now()), 100);
  });

  testWidgets('gelirsiz hesap yalnız bu ayın ödeme hedefini öne alır', variant: ios, (tester) async {
    await _seed();
    await Hive.box('incomes').clear();
    await _open(tester, const HomeScreen());
    expect(tester.widget<MoneyFocus>(find.byType(MoneyFocus).first).value, closeTo(20316.25, .001));
    expect(find.byType(MonthSummary), findsNothing);
    await _capture(tester, 'vultra_no_income');
  });

  testWidgets('boş cüzdan bütün ürün türlerini sunar', variant: ios, (tester) async {
    await _seed(empty: true);
    await _open(tester, const BankaScreen());
    expect(find.byType(BankWallet), findsNothing);
    await tester.tap(find.byKey(const Key('wallet-add')));
    await tester.pumpAndSettle();
    for (final type in [DebtType.creditCard, DebtType.loan, DebtType.overdraft]) {
      expect(find.byKey(Key('add-$type')), findsOneWidget);
    }
    _noErrors(tester);
  });

  test('cüzdan kapanmış krediyi, limiti ve negatif bakiyeyi borca katmaz', () {
    Debt debt(String name, double balance, {bool closed = false}) => Debt(
      bankName: name, amount: balance, payDay: 3, limit: 9999,
      type: closed ? DebtType.loan : DebtType.creditCard, extra: {'closedLoan': closed},
    );
    final banks = WalletBank.group([debt('QNB', 4.12), debt(' qnb ', 5.05),
      debt('QNB', -100), debt('QNB', 60, closed: true), debt('QNB Özel', 300)]);
    expect(banks, hasLength(2));
    expect(banks.first.total, 9.17);
    expect(banks.first.products, hasLength(3));
    expect(banks.last.total, 300);
  });

  testWidgets('küçük ekranda İngilizce taşma yok', variant: ios, (tester) async {
    await _seed();
    await _open(tester, const HomeScreen(), size: const Size(375, 667), lang: 'en');
    await _capture(tester, '9_kucuk_ekran_en');
  });

  testWidgets('editorial ledger narrow screen larger type', variant: ios, (tester) async {
    await _seed();
    await _open(tester, const HomeScreen(), size: const Size(320, 667), dark: true, lang: 'en', textScale: 1.3);
    expect(find.byType(Wordmark), findsOneWidget);
    await _capture(tester, '10_defter_en_buyuk_yazi');
    await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -520));
    await tester.pumpAndSettle();
    expect(find.byType(BankCardFace), findsWidgets);
    _noErrors(tester);
  });
}
