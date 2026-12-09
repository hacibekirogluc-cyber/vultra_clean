import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/labels.dart';
import '../legal.dart';
import '../premium.dart';
import '../theme/app_theme.dart';

/// Premium satın alma ekranı.
///
/// App Store kuralı 3.1.2 gereği: fiyat ve dönem açıkça yazılır, deneme bitince
/// ücret alınacağı ve otomatik yenileme belirtilir, Gizlilik ve Kullanım
/// Koşulları bağlantıları ile "Satın Alımları Geri Yükle" düğmesi bulunur.
class PremiumScreen extends StatefulWidget {
  const PremiumScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const PremiumScreen()));

  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  final PremiumService _premium = PremiumService.instance;

  bool _loading = true;
  bool _busy = false;
  List<Package> _packages = [];
  Package? _selected;
  Map<String, bool> _trialEligible = {};

  @override
  void initState() {
    super.initState();
    _premium.addListener(_onPremiumChanged);
    _load();
  }

  @override
  void dispose() {
    _premium.removeListener(_onPremiumChanged);
    super.dispose();
  }

  void _onPremiumChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    try {
      final offering = await _premium.currentOffering();
      final List<Package> packages = [
        if (offering?.annual != null) offering!.annual!,
        if (offering?.monthly != null) offering!.monthly!,
      ];
      final eligible = await _premium.trialEligibility(packages.map((p) => p.storeProduct.identifier).toList());
      if (!mounted) return;
      setState(() {
        _packages = packages;
        _selected = packages.isNotEmpty ? packages.first : null;
        _trialEligible = eligible;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Teklifler alınamadı: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _hasTrial(Package p) {
    final intro = p.storeProduct.introductoryPrice;
    if (intro == null || intro.price > 0) return false;
    // Uygunluk bilinmiyorsa (ör. Android) denemeyi göster; mağaza zaten karar verir.
    return _trialEligible[p.storeProduct.identifier] ?? true;
  }

  int _trialDays(Package p) {
    final intro = p.storeProduct.introductoryPrice;
    if (intro == null) return 0;
    switch (intro.periodUnit) {
      case PeriodUnit.day:
        return intro.periodNumberOfUnits;
      case PeriodUnit.week:
        return intro.periodNumberOfUnits * 7;
      case PeriodUnit.month:
        return intro.periodNumberOfUnits * 30;
      default:
        return 7;
    }
  }

  String _periodLabel(Package p) {
    final l = context.l10n;
    return p.packageType == PackageType.annual ? l.perYear : l.perMonth;
  }

  Future<void> _buy() async {
    final pkg = _selected;
    if (pkg == null || _busy) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      final ok = await _premium.buy(pkg);
      if (ok) {
        messenger.showSnackBar(SnackBar(content: Text(l.premiumWelcome)));
        navigator.pop();
      }
    } on PurchaseFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.purchaseFailed(e.toString()))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.purchaseFailed(e.toString()))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    if (_busy) return;
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final found = await _premium.restore();
      messenger.showSnackBar(SnackBar(content: Text(found ? l.restoreSuccess : l.restoreNothing)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.purchaseFailed(e.toString()))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final c = context.vc;
    final bool onHero = c.heroGradient != null;
    return Scaffold(
      body: Stack(
        children: [
          const VHeroBackground(height: 330),
          SafeArea(
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: IconButton(
                    icon: Icon(Icons.close_rounded, color: onHero ? Colors.white : c.textMuted),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _premium.isPremium ? _buildActive(l) : _buildOffer(l),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(AppLocalizations l, String subtitle) {
    final c = context.vc;
    final bool onHero = c.heroGradient != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: onHero ? Colors.white.withValues(alpha: 0.18) : c.accentSoft,
            borderRadius: BorderRadius.circular(VRadius.card),
            border: Border.all(color: onHero ? Colors.white.withValues(alpha: 0.35) : c.accent.withValues(alpha: 0.4)),
          ),
          child: Icon(CupertinoIcons.star_fill, color: onHero ? Colors.white : c.accent, size: 22),
        ),
        const SizedBox(height: 18),
        Text("Vultra Premium", style: VText.display(c, size: 36).copyWith(color: onHero ? Colors.white : c.text)),
        const SizedBox(height: 8),
        Text(subtitle, style: TextStyle(color: onHero ? Colors.white.withValues(alpha: 0.85) : c.textMuted, fontSize: 15, height: 1.45)),
      ],
    );
  }

  Widget _benefits(AppLocalizations l) {
    final c = context.vc;
    final items = [
      (CupertinoIcons.nosign, l.benefitNoAds),
      (CupertinoIcons.creditcard_fill, l.benefitUnlimitedCards),
      (CupertinoIcons.chart_bar_alt_fill, l.benefitFullAnalysis),
      (CupertinoIcons.bell_fill, l.benefitReminders),
    ];
    return VCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          for (final (icon, text) in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                VIconBox(icon, color: c.accent, size: 32),
                const SizedBox(width: 12),
                Expanded(child: Text(text, style: VText.body(c, weight: FontWeight.w500))),
                Icon(Icons.check_rounded, size: 18, color: c.success),
              ]),
            ),
        ],
      ),
    );
  }

  Widget _buildOffer(AppLocalizations l) {
    final c = context.vc;
    final Package? sel = _selected;
    final bool trial = sel != null && _hasTrial(sel);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(l, l.premiumSubtitle),
        const SizedBox(height: 40),
        _benefits(l),
        const SizedBox(height: 16),
        if (_loading)
          const Padding(padding: EdgeInsets.all(30), child: CupertinoActivityIndicator())
        else if (_packages.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(l.premiumUnavailable, textAlign: TextAlign.center, style: VText.body(c, color: c.textMuted)),
          )
        else ...[
          for (final p in _packages) _packageTile(l, p),
          const SizedBox(height: 8),
          SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _busy ? null : _buy,
              child: _busy
                  ? CupertinoActivityIndicator(color: c.onAccent)
                  : Text(trial ? l.startFreeTrial(_trialDays(sel)) : l.subscribeNow),
            ),
          ),
          const SizedBox(height: 12),
          if (sel != null)
            Text(
              trial
                  ? l.trialDisclosure(_trialDays(sel), sel.storeProduct.priceString, _periodLabel(sel))
                  : l.renewDisclosure(sel.storeProduct.priceString, _periodLabel(sel)),
              textAlign: TextAlign.center,
              style: VText.caption(c).copyWith(height: 1.45),
            ),
        ],
        const SizedBox(height: 8),
        _footer(l),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _packageTile(AppLocalizations l, Package p) {
    final c = context.vc;
    final bool isSel = identical(p, _selected);
    final bool annual = p.packageType == PackageType.annual;
    final String? perMonth = annual ? p.storeProduct.pricePerMonthString : null;
    return GestureDetector(
      onTap: () => setState(() => _selected = p),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSel ? (c.isDark ? c.raised : c.surface) : c.surface,
          borderRadius: BorderRadius.circular(VRadius.card),
          border: Border.all(color: isSel ? c.accent : c.border, width: isSel ? 1.5 : 1),
          boxShadow: isSel ? c.shadow : null,
        ),
        child: Row(
          children: [
            Icon(isSel ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: isSel ? c.accent : c.textSubtle, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text(annual ? l.planYearly : l.planMonthly, style: VText.body(c, weight: FontWeight.w600)),
                    if (annual) ...[
                      const SizedBox(width: 8),
                      VBadge(l.bestValue, color: c.accent),
                    ],
                  ]),
                  if (_hasTrial(p))
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(l.freeTrialDays(_trialDays(p)), style: VText.caption(c, color: c.success)),
                    ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(p.storeProduct.priceString, style: VText.amount(c, size: 16)),
                Text(perMonth != null ? l.pricePerMonth(perMonth) : _periodLabel(p), style: VText.caption(c)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActive(AppLocalizations l) {
    final ent = _premium.entitlement;
    final DateTime? until = ent?.expirationDate != null ? DateTime.tryParse(ent!.expirationDate!)?.toLocal() : null;
    final String? dateText = until != null ? DateFormat.yMMMMd(context.dateLocale).format(until) : null;
    final bool inTrial = ent?.periodType == PeriodType.trial;

    String status;
    if (dateText == null) {
      status = l.premiumActive;
    } else if (inTrial) {
      status = l.trialEndsOn(dateText);
    } else if (ent?.willRenew == true) {
      status = l.renewsOn(dateText);
    } else {
      status = l.expiresOn(dateText);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(l, status),
        const SizedBox(height: 40),
        _benefits(l),
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: OutlinedButton(
            onPressed: () => _open(_premium.managementUrl ?? LegalLinks.manageSubscriptions),
            child: Text(l.manageSubscription),
          ),
        ),
        const SizedBox(height: 8),
        _footer(l),
      ],
    );
  }

  Widget _footer(AppLocalizations l) {
    final style = VText.caption(context.vc).copyWith(fontWeight: FontWeight.w500);
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        TextButton(onPressed: _busy ? null : _restore, child: Text(l.restorePurchases, style: style)),
        TextButton(onPressed: () => _open(LegalLinks.terms), child: Text(l.termsOfUse, style: style)),
        TextButton(onPressed: () => _open(LegalLinks.privacy), child: Text(l.privacyPolicy, style: style)),
      ],
    );
  }
}
