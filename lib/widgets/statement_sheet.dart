import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../categories.dart';
import '../finance.dart';
import '../l10n/labels.dart';
import '../market.dart';
import '../statement/merchants.dart';
import '../statement/statement.dart';
import '../statement/statement_import.dart';
import '../statement/statement_reader.dart';
import '../theme/app_theme.dart';
import 'premium_gate.dart';

/// Ekstre yükleme akışı: PDF seç → okunuyor → kontrol et → deftere ekle.
/// Eklendiyse kartın kimliğini döner, vazgeçildiyse null.
Future<String?> uploadStatement(BuildContext context) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final result = await showModalBottomSheet<({ImportUndo undo, int count})>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const FractionallySizedBox(heightFactor: 0.96, child: _StatementSheet()),
  );
  if (result == null) return null;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(l.stAdded(result.count)),
      persist: false,
      duration: const Duration(seconds: 7),
      action: SnackBarAction(label: l.undo, onPressed: () async {
        if (!await result.undo.run() && messenger.mounted) {
          messenger.showSnackBar(SnackBar(content: Text(l.localeName.startsWith('tr')
              ? 'Kayıtlar değiştiği için aktarım geri alınamadı.'
              : 'The records changed. Import could not be undone.')));
        }
      }),
    ));
  return result.undo.cardId;
}

enum _Step { intro, reading, locked, error, check }

class _StatementSheet extends StatefulWidget {
  const _StatementSheet();

  @override
  State<_StatementSheet> createState() => _StatementSheetState();
}

class _StatementSheetState extends State<_StatementSheet> with SingleTickerProviderStateMixin {
  _Step _step = _Step.intro;
  ReadStatus _status = ReadStatus.ok;
  StatementPlan? _plan;
  bool _busy = false;
  bool _wrongPassword = false;

  /// Kategorisi sorulan harcamalar; cevaplanınca da ekranda kalır.
  List<PlannedSpending> _asked = const [];
  bool _reviewExceptions = false;
  final Map<String, String> _answers = {};

  final TextEditingController _password = TextEditingController();

  late final AnimationController _scan = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));

  MarketSettings get _m => MarketSettings.instance;

  @override
  void dispose() {
    StatementReader.discard();
    _password.dispose();
    _scan.dispose();
    super.dispose();
  }

  // --- AKIŞ ----------------------------------------------------------------

  Future<void> _pick() => _run(StatementReader.pick());

  Future<void> _unlock() {
    if (_password.text.isEmpty) return Future.value();
    return _run(StatementReader.unlock(_password.text));
  }

  Future<void> _run(Future<(ReadStatus, Statement?)> reading) async {
    if (_busy) return;
    setState(() => _busy = true);
    final (status, statement) = await reading;
    if (!mounted) return;
    setState(() => _busy = false);

    switch (status) {
      case ReadStatus.cancelled:
        return;
      case ReadStatus.locked:
        setState(() {
          _wrongPassword = _step == _Step.locked;
          _step = _Step.locked;
        });
        _password.clear();
      case ReadStatus.ok:
        await _showResult(statement!);
      case ReadStatus.unreadable || ReadStatus.noText || ReadStatus.unknownBank:
        setState(() {
          _status = status;
          _step = _Step.error;
        });
    }
  }

  Future<void> _showResult(Statement statement) async {
    _password.clear();
    FocusScope.of(context).unfocus();
    final plan = await StatementPlan.prepare(statement);
    if (!mounted) return;
    final seen = <String>{};
    setState(() {
      _plan = plan;
      _asked = [
        for (final s in plan.unanswered)
          if (seen.add(merchantKey(s.entry.title))) s,
      ];
      _answers.clear();
      _reviewExceptions = false;
      _step = _Step.reading;
    });
    if (!MediaQuery.disableAnimationsOf(context)) await _scan.forward(from: 0);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() => _step = _Step.check);
  }

  /// Kategoriyi aynı işyerinin bütün satırlarına uygular ve hatırlanacaklara yazar.
  void _categorize(PlannedSpending spending, String category) {
    final String key = merchantKey(spending.entry.title);
    HapticFeedback.selectionClick();
    setState(() {
      _answers[key] = category;
      for (final s in _plan!.spending) {
        if (merchantKey(s.entry.title) == key) s.category = category;
      }
    });
  }

  Future<void> _add() async {
    final plan = _plan!;
    if (_busy || !plan.canApply) return;
    setState(() => _busy = true);
    final String interestNote = context.l10n.stInterest;
    if (plan.card == null) {
      final int count = (await Finance.loadDebtMaps()).where((d) => d['closedLoan'] != true).length;
      if (!mounted) return;
      if (!FreeLimits.canAddAccount(count)) {
        setState(() => _busy = false);
        await showPremiumGate(context, context.l10n.limitAccountsReached(FreeLimits.maxAccounts));
        return;
      }
    }
    try {
      final undo = await plan.apply(interestNote: interestNote);
      // Kategori hafızasındaki hata finansal kaydın sonucunu değiştirmez.
      try { await plan.remember(_answers); } catch (_) {}
      if (mounted) Navigator.pop(context, (undo: undo, count: plan.spending.length));
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.stErrTitle)),
      );
    }
  }

  // --- EKRAN ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;
    final String title = switch (_step) {
      _Step.intro || _Step.locked || _Step.error => '',
      _Step.reading => l.stReading,
      _Step.check => l.stCheck,
    };
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(children: [
              VGlassIconButton(icon: VIconsLine.x, label: l.close, onTap: () => Navigator.pop(context)),
              Expanded(child: Text(title, textAlign: TextAlign.center, style: VText.title(c, size: 17))),
              const SizedBox(width: 44),
            ]),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              child: KeyedSubtree(
                // Kâğıt, seçimden okumaya geçerken yerinde kalsın.
                key: ValueKey(_step == _Step.reading ? _Step.intro : _step),
                child: switch (_step) {
                  _Step.intro || _Step.reading => _introView(l, c),
                  _Step.locked => _lockedView(l, c),
                  _Step.error => _errorView(l, c),
                  _Step.check => _checkView(l, c),
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// İçerik ortada, düğme en altta; küçük ekranda kaydırılır.
  Widget _page({required List<Widget> children, required List<Widget> bottom}) {
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: children),
              ),
            ),
          ),
        ),
        _bottom(bottom),
      ],
    );
  }

  Widget _bottom(List<Widget> children) => Padding(
        padding: EdgeInsets.fromLTRB(18, 10, 18, 14 + MediaQuery.paddingOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );

  Widget _introView(AppLocalizations l, VColors c) {
    final bool reading = _step == _Step.reading;
    return AnimatedBuilder(
      animation: _scan,
      builder: (context, _) {
        final int found = ((_plan?.spending.length ?? 0) * Curves.easeOut.transform(_scan.value)).round();
        return _page(
          children: [
            const SizedBox(height: 16),
            StatementPaper(progress: reading ? _scan.value : 0),
            const SizedBox(height: 30),
            Text(reading ? l.spendingCount(found) : l.stIntroTitle, textAlign: TextAlign.center, style: VText.title(c, size: 30)),
            const SizedBox(height: 10),
            Text(reading ? l.stReadingBody : l.stIntroBody, textAlign: TextAlign.center, style: VText.body(c, color: c.textMuted).copyWith(fontSize: 16)),
            const SizedBox(height: 16),
          ],
          bottom: [
            if (!reading) ...[
              Text.rich(
                TextSpan(children: [
                  WidgetSpan(alignment: PlaceholderAlignment.middle, child: Icon(VIcons.lock, size: 13, color: c.textMuted)),
                  TextSpan(text: ' ${l.stPrivacy}'),
                ]),
                textAlign: TextAlign.center,
                style: VText.label(c),
              ),
              const SizedBox(height: 14),
              _mainButton(c, l.stPick, _pick),
            ],
          ],
        );
      },
    );
  }

  Widget _lockedView(AppLocalizations l, VColors c) {
    return _page(
      children: [
        const VTile(icon: VIcons.lock, color: Color(0xFF3478F6), size: 64),
        const SizedBox(height: 20),
        Text(l.stLockedTitle, textAlign: TextAlign.center, style: VText.title(c, size: 30)),
        const SizedBox(height: 10),
        Text(l.stLockedBody, textAlign: TextAlign.center, style: VText.body(c, color: c.textMuted).copyWith(fontSize: 16)),
        const SizedBox(height: 22),
        TextField(
          controller: _password,
          autofocus: true,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          textAlign: TextAlign.center,
          onSubmitted: (_) => _unlock(),
          decoration: InputDecoration(errorText: _wrongPassword ? l.stWrongPassword : null),
        ),
      ],
      bottom: [_mainButton(c, l.stOpen, _unlock)],
    );
  }

  Widget _errorView(AppLocalizations l, VColors c) {
    final String body = switch (_status) {
      ReadStatus.noText => l.stErrNoText,
      ReadStatus.unknownBank => l.stErrBank,
      _ => l.stErrUnreadable,
    };
    return _page(
      children: [
        VTile(icon: VIcons.warningCircle, color: c.warning, size: 64),
        const SizedBox(height: 20),
        Text(l.stErrTitle, textAlign: TextAlign.center, style: VText.title(c, size: 30)),
        const SizedBox(height: 10),
        Text(body, textAlign: TextAlign.center, style: VText.body(c, color: c.textMuted).copyWith(fontSize: 16)),
      ],
      bottom: [_mainButton(c, l.stRetry, _pick)],
    );
  }

  Widget _mainButton(VColors c, String label, VoidCallback? onTap) => SizedBox(
        height: 54,
        child: ElevatedButton(
          onPressed: _busy ? null : onTap,
          child: _busy
              ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: c.accent))
              : Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        ),
      );

  Widget _notice(VColors c, IconData icon, Color color, String text, {String? title}) => VCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        radius: 22,
        child: Row(children: [
          Icon(icon, size: 26, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title != null) Text(title, style: VText.heading(c)),
              Text(text, style: VText.body(c, color: title == null ? c.text : c.textMuted).copyWith(fontSize: 14.5)),
            ]),
          ),
        ]),
      );

  // --- KONTROL -------------------------------------------------------------

  Widget _checkView(AppLocalizations l, VColors c) {
    final plan = _plan!;
    final st = plan.statement;
    final duplicates = plan.spending.where((s) => s.duplicate != null).toList();
    final int uncategorized = plan.unanswered.length;
    String money(int cents) => _m.money(cents / 100);
    final tr = l.localeName.startsWith('tr');
    final forecast = plan.forecast;
    final int others = st.sum(EntryKind.payment).abs() + st.sum(EntryKind.cash).abs() + st.sum(EntryKind.carried).abs() + st.sum(EntryKind.adjustment).abs();

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            children: [
              const SizedBox(height: 6),
              Text(st.last4 == null ? st.bank : '${st.bank} •••• ${st.last4}', textAlign: TextAlign.center, style: VText.body(c, color: c.textMuted)),
              FittedBox(fit: BoxFit.scaleDown, child: Text(money(st.debt), style: VText.display(c, size: 48))),
              const SizedBox(height: 6),
              if (!plan.validDetails)
                _notice(c, VIcons.warningCircle, c.warning, tr
                    ? 'Kart, tutar veya taksit bilgileri doğrulanamadı. Kayıt yapılmadı.'
                    : 'Card, amount or installment data could not be verified. Nothing saved.')
              else if (st.difference == 0)
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(VIcons.checkCircle, size: 18, color: c.success),
                  const SizedBox(width: 6),
                  Flexible(child: Text(l.stBalancedShort(plan.spending.length), style: VText.body(c, color: c.success, weight: FontWeight.w500))),
                ])
              else
                _notice(c, VIcons.warningCircle, c.warning, l.stUnbalancedBody(money(st.difference.abs())), title: l.stUnbalanced),
              const SizedBox(height: 8),
              if (plan.ambiguousCard) ...[
                const SizedBox(height: 12),
                _notice(c, VIcons.warningCircle, c.warning, l.stAmbiguousCard),
              ],
              if (plan.alreadyImported) ...[
                const SizedBox(height: 12),
                _notice(c, VIcons.info, c.accent, l.stAlready),
              ],
              const SizedBox(height: 12),
              VCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Column(children: [
                  _line(c, l.statementDay, DateFormat('d MMMM', context.dateLocale).format(st.cut), divider: false),
                  _line(c, l.stDue, DateFormat('d MMMM', context.dateLocale).format(st.due)),
                  if (st.limit != null) _line(c, l.cardLimit, money(st.limit!)),
                  if (st.minimum != null) _line(c, l.stMinimum, money(st.minimum!)),
                  if (st.rate != null) _line(c, l.stRate, '%${NumberFormat.decimalPatternDigits(locale: _m.numberLocale, decimalDigits: 2).format(st.rate)}'),
                ]),
              ),
              if (plan.canApply) ...[
                const SizedBox(height: 12),
                VCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(children: [
                    _line(c, tr ? 'Net harcama' : 'Net spending', money(plan.netSpendingCents), divider: false),
                    if (st.sum(EntryKind.refund) < 0)
                      _line(c, l.stRefunds, money(st.sum(EntryKind.refund))),
                    if (forecast.isNotEmpty)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text(l.futureInstallments, style: VText.body(c)),
                        trailing: Text(_m.money(forecast.fold<double>(0, (sum, f) => sum + f.$2)), style: VText.amount(c)),
                        children: [
                          for (final f in forecast)
                            _line(c, DateFormat('MMMM yyyy', context.dateLocale).format(f.$1), _m.money(f.$2)),
                        ],
                      ),
                  ]),
                ),
              ],
              for (final s in duplicates) ...[const SizedBox(height: 12), _duplicateCard(l, c, s)],
              const SizedBox(height: 12),
              VCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.stCategoryProgress(plan.spending.length - uncategorized, plan.spending.length),
                        style: VText.heading(c)),
                    if (uncategorized > 0) ...[
                      const SizedBox(height: 6),
                      Text(l.stOptionalOther(uncategorized), style: VText.body(c, color: c.textMuted)),
                    ],
                    if (_asked.isNotEmpty)
                      TextButton.icon(
                        onPressed: () => setState(() => _reviewExceptions = !_reviewExceptions),
                        icon: Icon(_reviewExceptions ? VIconsLine.caretUp : VIconsLine.caretDown, size: 16, color: c.text),
                        label: Text(_reviewExceptions ? l.stHideReview : l.stReviewOptional, style: VText.label(c, color: c.text).copyWith(fontWeight: FontWeight.w600)),
                        style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                      ),
                  ],
                ),
              ),
              if (_reviewExceptions)
                for (final s in _asked) ...[const SizedBox(height: 12), _categoryCard(l, c, s)],
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 24, 6, 2),
                child: Text(l.stAllSpending, style: VText.title(c)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
                child: Text(l.stTapToChange, style: VText.label(c)),
              ),
              VGroup(children: [
                for (final s in plan.spending) _spendingRow(l, c, s),
                if (plan.interestCents > 0)
                  VLedgerRow(
                    leading: const VTile(icon: VIcons.percent, color: Color(0xFF8E8E93), size: 36),
                    title: l.stInterest,
                    subtitle: categoryLabel(l, 'Diğer'),
                    amount: money(plan.interestCents),
                  ),
              ]),
              if (others > 0) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 24, 6, 10),
                  child: Text(l.stOthers, style: VText.title(c)),
                ),
                VCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(children: [
                    for (final (i, (label, cents)) in [
                      (l.stCarried, st.sum(EntryKind.carried)),
                      (l.stPayments, st.sum(EntryKind.payment)),
                      (l.stCash, st.sum(EntryKind.cash)),
                      (l.stAdjustment, st.sum(EntryKind.adjustment)),
                    ].where((e) => e.$2 != 0).indexed)
                      _line(c, label, money(cents), divider: i > 0),
                  ]),
                ),
              ],
            ],
          ),
        ),
        _bottom([_mainButton(c, plan.canApply ? l.stAdd : l.stRetry, plan.canApply ? _add : _pick)]),
      ],
    );
  }

  Widget _line(VColors c, String label, String value, {bool divider = true}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: divider ? BoxDecoration(border: Border(top: BorderSide(color: c.border, width: 0.7))) : null,
        child: Row(children: [
          Expanded(child: Text(label, style: VText.body(c, color: c.textMuted))),
          const SizedBox(width: 12),
          Text(value, style: VText.amount(c)),
        ]),
      );

  Widget _duplicateCard(AppLocalizations l, VColors c, PlannedSpending s) {
    final String date = DateFormat('d MMMM', context.dateLocale).format(Finance.dateOf(s.duplicate)!);
    return VCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.stDupTitle(s.title, _m.money(s.amount)), style: VText.heading(c)),
          const SizedBox(height: 3),
          Text(l.stDupBody(date), style: VText.label(c)),
          const SizedBox(height: 12),
          VSegmented<bool>(
            values: const [true, false],
            labels: [l.stDupSame, l.stDupDifferent],
            selected: s.merge,
            onChanged: (v) {
              HapticFeedback.selectionClick();
              setState(() => s.merge = v);
            },
          ),
        ],
      ),
    );
  }

  Widget _categoryCard(AppLocalizations l, VColors c, PlannedSpending s) {
    return VCard(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(l.stAskTitle(s.title, _m.money(s.amount)), style: VText.heading(c)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 3, 16, 12),
            child: Text(l.stAskBody, style: VText.label(c)),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(children: [
              for (final cat in SpendCategories.pickable)
                SizedBox(width: 72, child: _categoryButton(l, c, cat, selected: s.category == cat.id, onTap: () => _categorize(s, cat.id))),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _categoryButton(AppLocalizations l, VColors c, SpendCategory cat, {required bool selected, required VoidCallback onTap}) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(15), border: Border.all(color: c.text.withValues(alpha: selected ? 1 : 0), width: 2)),
              child: VTile(icon: cat.icon, color: cat.color, size: 44),
            ),
            const SizedBox(height: 4),
            Text(categoryLabel(l, cat.id), maxLines: 1, overflow: TextOverflow.ellipsis, style: VText.label(c, color: selected ? c.text : c.textMuted)),
          ],
        ),
      ),
    );
  }

  Widget _spendingRow(AppLocalizations l, VColors c, PlannedSpending s) {
    final e = s.entry;
    final String category = categoryLabel(l, s.category ?? 'Diğer');
    final String detail = e.kind == EntryKind.refund ? l.stRefunds : e.installmentNo != null && e.installmentOf != null
        ? l.stInstallment(e.installmentNo!, e.installmentOf!)
        : (e.foreign ?? (e.date == null ? '' : DateFormat('d MMMM', context.dateLocale).format(e.date!)));
    return VLedgerRow(
      leading: SpendTile(categoryId: s.category, note: s.title, size: 36),
      title: s.title,
      subtitle: detail.isEmpty ? category : l.dateAndWhen(category, detail),
      amount: _m.money(s.amount),
      onTap: () => _pickCategory(s),
    );
  }

  Future<void> _pickCategory(PlannedSpending s) async {
    final String? id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final l = sheetContext.l10n;
        final c = sheetContext.vc;
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const VSheetHandle(),
                Text(l.stAskTitle(s.title, _m.money(s.amount)), textAlign: TextAlign.center, style: VText.title(c)),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 6,
                  runSpacing: 14,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final cat in SpendCategories.pickable)
                      SizedBox(
                        width: 78,
                        child: _categoryButton(l, c, cat, selected: s.category == cat.id, onTap: () => Navigator.pop(sheetContext, cat.id)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (id != null && mounted) _categorize(s, id);
  }
}

/// Ekstre kâğıdı çizimi: satırlar okundukça yeşile döner. Tutar yerine
/// çubuk vardır; kullanıcının verisi gibi görünen sahte rakam yazılmaz.
class StatementPaper extends StatelessWidget {
  const StatementPaper({super.key, this.progress = 0});

  /// 0: okunmadı, 1: hepsi okundu.
  final double progress;

  static const List<(String, double, double)> _lines = [
    ('Market', 0.52, 44),
    ('Yakıt', 0.40, 54),
    ('Abonelik', 0.46, 38),
    ('Giyim', 0.34, 50),
    ('Yemek', 0.56, 42),
    ('Kahve', 0.38, 34),
  ];

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFFD1D1D6);
    final double height = math.min(290, MediaQuery.sizeOf(context).height * 0.34);
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: FittedBox(
          child: Container(
            width: 232,
            height: 290,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: const Color(0x1F000000), width: 0.5),
              boxShadow: const [BoxShadow(color: Color(0x47000000), blurRadius: 48, spreadRadius: -12, offset: Offset(0, 24))],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [_bar(84, 12, const Color(0xFF000000)), _bar(40, 8, ink)],
                ),
                const SizedBox(height: 14),
                for (final (i, (category, width, amount)) in _lines.indexed)
                  Expanded(
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: progress * _lines.length > i + 0.2 ? const Color(0xFFDDF3E2) : const Color(0x00DDF3E2),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Row(children: [
                        VTile(icon: SpendCategories.of(category).icon, color: SpendCategories.of(category).color, size: 24),
                        const SizedBox(width: 10),
                        Expanded(child: Align(alignment: Alignment.centerLeft, child: FractionallySizedBox(widthFactor: width, child: _bar(double.infinity, 8, ink)))),
                        _bar(amount, 8, const Color(0xFFA1A1A8)),
                      ]),
                    ),
                  ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [_bar(70, 10, const Color(0xFF000000)), _bar(62, 10, const Color(0xFF000000))],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _bar(double width, double height, Color color) =>
      Container(width: width, height: height, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(height)));
}
