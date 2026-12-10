import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../ads.dart';
import '../categories.dart';
import '../l10n/labels.dart';
import '../market.dart';
import '../theme/app_theme.dart';

/// Harcama ekleme / düzenleme sayfası (Ana sayfa ve Harcamalar ortak).
/// [existingKey] verilirse kayıt düzenlenir; silme düğmesi de çıkar.
Future<void> showExpenseSheet(BuildContext context, {dynamic existingKey, Map? existing}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ExpenseSheet(existingKey: existingKey, existing: existing),
  );
}

class _ExpenseSheet extends StatefulWidget {
  const _ExpenseSheet({this.existingKey, this.existing});

  final dynamic existingKey;
  final Map? existing;

  @override
  State<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends State<_ExpenseSheet> {
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late String _category;

  MarketSettings get _m => MarketSettings.instance;
  bool get _editing => widget.existingKey != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _amount = TextEditingController(text: e != null ? _m.plain(((e['amount'] ?? 0) as num).round()) : '');
    _note = TextEditingController(text: (e?['note'] ?? '').toString());
    _category = (e?['category'] ?? 'Market').toString();
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final double amount = MarketSettings.parseWhole(_amount.text);
    if (amount <= 0) return;
    final box = Hive.box('spending');
    final data = {
      'category': _category,
      'note': _note.text.trim(),
      'amount': amount,
      'date': widget.existing?['date'] ?? DateTime.now().toIso8601String(),
    };
    if (_editing) {
      await box.put(widget.existingKey, data);
    } else {
      await box.add(data);
    }
    HapticFeedback.lightImpact();
    if (mounted) Navigator.pop(context);
    if (!_editing) InterstitialAds.instance.naturalBreak();
  }

  Future<void> _delete() async {
    await Hive.box('spending').delete(widget.existingKey);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;
    final cats = SpendCategories.pickable;
    // Eski kayıtta seçilemeyen bir kategori varsa listede yine görünsün.
    if (!cats.any((x) => x.id == _category)) cats.insert(0, SpendCategories.of(_category));

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.viewInsetsOf(context).bottom + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const VSheetHandle(),
            Row(
              children: [
                Expanded(child: Text(_editing ? l.editTransaction : l.newExpense, style: VText.title(c))),
                if (_editing)
                  IconButton(
                    onPressed: _delete,
                    icon: Icon(VIcons.trash, color: c.danger, size: 22),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            // Büyük tutar
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
              decoration: c.inset(radius: VRadius.card),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(_m.symbol, style: VText.display(c, size: 34).copyWith(color: c.textSubtle)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _amount,
                      autofocus: !_editing,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, GroupedAmountFormatter()],
                      style: VText.display(c, size: 40),
                      cursorColor: c.accent,
                      decoration: InputDecoration(
                        hintText: '0',
                        hintStyle: VText.display(c, size: 40).copyWith(color: c.textSubtle),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(hintText: l.noteHint, prefixIcon: const Icon(VIconsLine.pencilSimple, size: 18)),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 20),
            Text(l.selectCategory.toUpperCase(), style: VText.overline(c)),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 14,
              crossAxisSpacing: 8,
              childAspectRatio: 0.92,
              children: [
                for (final cat in cats)
                  GestureDetector(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _category = cat.id);
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Column(
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(17),
                            border: Border.all(color: cat.id == _category ? cat.light : Colors.transparent, width: 2),
                          ),
                          child: VTile(icon: cat.icon, colors: cat.colors, size: 44),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          categoryLabel(l, cat.id),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: VText.caption(c, color: cat.id == _category ? c.text : c.textMuted).copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            ElevatedButton(onPressed: _save, child: Text(_editing ? l.update : l.saveTransaction)),
          ],
        ),
      ),
    );
  }
}
