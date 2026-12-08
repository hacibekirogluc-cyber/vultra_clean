import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/labels.dart';
import '../legal.dart';
import '../premium.dart';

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
  static const Color _blue = Color(0xFF4361EE);
  static const Color _dark = Color(0xFF0F1222);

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
    return Scaffold(
      backgroundColor: _dark,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                icon: const Icon(CupertinoIcons.xmark_circle_fill, color: Colors.white38, size: 30),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: _premium.isPremium ? _buildActive(l) : _buildOffer(l),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(AppLocalizations l, String subtitle) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(colors: [Color(0xFFFFC857), Color(0xFFFF8A3D)]),
            boxShadow: [BoxShadow(color: Colors.orange.withValues(alpha: 0.35), blurRadius: 30)],
          ),
          child: const Icon(CupertinoIcons.star_fill, color: Colors.white, size: 36),
        ),
        const SizedBox(height: 18),
        Text("Vultra Premium", style: GoogleFonts.plusJakartaSans(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60, fontSize: 15, height: 1.4)),
      ],
    );
  }

  Widget _benefits(AppLocalizations l) {
    final items = [
      (CupertinoIcons.nosign, l.benefitNoAds),
      (CupertinoIcons.creditcard_fill, l.benefitUnlimitedCards),
      (CupertinoIcons.chart_bar_alt_fill, l.benefitFullAnalysis),
      (CupertinoIcons.bell_fill, l.benefitReminders),
    ];
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(22)),
      child: Column(
        children: [
          for (final (icon, text) in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Icon(icon, color: const Color(0xFFFFC857), size: 22),
                const SizedBox(width: 14),
                Expanded(child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600))),
              ]),
            ),
        ],
      ),
    );
  }

  Widget _buildOffer(AppLocalizations l) {
    final Package? sel = _selected;
    final bool trial = sel != null && _hasTrial(sel);
    return Column(
      children: [
        _header(l, l.premiumSubtitle),
        const SizedBox(height: 24),
        _benefits(l),
        const SizedBox(height: 24),
        if (_loading)
          const Padding(padding: EdgeInsets.all(30), child: CupertinoActivityIndicator(color: Colors.white))
        else if (_packages.isEmpty)
          Padding(
            padding: const EdgeInsets.all(20),
            child: Text(l.premiumUnavailable, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white60)),
          )
        else ...[
          for (final p in _packages) _packageTile(l, p),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 58,
            child: ElevatedButton(
              onPressed: _busy ? null : _buy,
              style: ElevatedButton.styleFrom(
                backgroundColor: _blue,
                disabledBackgroundColor: _blue.withValues(alpha: 0.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              ),
              child: _busy
                  ? const CupertinoActivityIndicator(color: Colors.white)
                  : Text(trial ? l.startFreeTrial(_trialDays(sel)) : l.subscribeNow,
                      style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(height: 12),
          if (sel != null)
            Text(
              trial
                  ? l.trialDisclosure(_trialDays(sel), sel.storeProduct.priceString, _periodLabel(sel))
                  : l.renewDisclosure(sel.storeProduct.priceString, _periodLabel(sel)),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white38, fontSize: 11.5, height: 1.4),
            ),
        ],
        const SizedBox(height: 8),
        _footer(l),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _packageTile(AppLocalizations l, Package p) {
    final bool isSel = identical(p, _selected);
    final bool annual = p.packageType == PackageType.annual;
    final String? perMonth = annual ? p.storeProduct.pricePerMonthString : null;
    return GestureDetector(
      onTap: () => setState(() => _selected = p),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: isSel ? _blue.withValues(alpha: 0.18) : Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isSel ? _blue : Colors.white12, width: 2),
        ),
        child: Row(
          children: [
            Icon(isSel ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle, color: isSel ? _blue : Colors.white38),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text(annual ? l.planYearly : l.planMonthly,
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                    if (annual) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFFFFC857), borderRadius: BorderRadius.circular(8)),
                        child: Text(l.bestValue, style: const TextStyle(color: Colors.black, fontSize: 10, fontWeight: FontWeight.w900)),
                      ),
                    ],
                  ]),
                  if (_hasTrial(p))
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(l.freeTrialDays(_trialDays(p)), style: const TextStyle(color: Colors.greenAccent, fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(p.storeProduct.priceString, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
                Text(perMonth != null ? l.pricePerMonth(perMonth) : _periodLabel(p),
                    style: const TextStyle(color: Colors.white54, fontSize: 11)),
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
      children: [
        _header(l, status),
        const SizedBox(height: 24),
        _benefits(l),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: OutlinedButton(
            onPressed: () => _open(_premium.managementUrl ?? LegalLinks.manageSubscriptions),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Colors.white24),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            ),
            child: Text(l.manageSubscription, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ),
        const SizedBox(height: 8),
        _footer(l),
      ],
    );
  }

  Widget _footer(AppLocalizations l) {
    const style = TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w600);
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
