import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/api_client.dart';
import '../../app/config.dart';
import '../../app/theme.dart';
import '../../services/auth_service.dart';
import '../../services/billing_api.dart';
import '../../services/store_service.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/fairy.dart';

/// Opens the Pro page (iPhone / iPad only; elsewhere there is nothing to buy in the app).
Future<void> openPro() async {
  if (!inAppPurchaseAvailable || !Get.isRegistered<StoreService>()) return;
  await Get.to(() => const ProPage());
}

/// Nestiy Pro, bought with In-App Purchase. Each option buys a fixed time of Pro
/// (it never renews by itself) for the signed-in account, so it also works on
/// nestiy.com and on the person's other devices.
class ProPage extends StatefulWidget {
  const ProPage({super.key});

  @override
  State<ProPage> createState() => _ProPageState();
}

class _ProPageState extends State<ProPage> {
  final _store = Get.find<StoreService>();
  final _auth = Get.find<AuthService>();
  List<ProPlan>? _plans;
  Map<String, StoreProduct> _products = {};
  String? _error;
  final _subs = <StreamSubscription<String>>[];

  @override
  void initState() {
    super.initState();
    _load();
    _subs
      ..add(_store.completed.stream.listen((_) {
        if (!mounted) return;
        final exp = _auth.user.value?.plan.expiresAt;
        showMessage(exp == null ? 'Thank you! Pro is on your account.' : 'Thank you! Pro is on your account until ${DateFormat.yMMMd().format(exp)}.');
      }))
      ..add(_store.problems.stream.listen((m) => showMessage(m, error: true)));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final plans = (await Get.find<BillingApi>().plans()).where((p) => kAppleProducts.containsKey(p.id)).toList();
      final products = await _store.store.products({for (final p in plans) kAppleProducts[p.id]!});
      if (!mounted) return;
      setState(() {
        _plans = plans..sort((a, b) => a.months.compareTo(b.months));
        _products = {for (final p in products) p.id: p};
        if (products.isEmpty) _error = 'The App Store is not available right now. Please try again later.';
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'The App Store is not available right now. Please try again later.');
    }
  }

  String _limit(int? v, String what) => v == null ? 'Unlimited $what' : '$v $what';

  List<String> _benefits(ProPlan p) {
    final l = p.limits;
    final mb = l['storageMb'];
    return [
      _limit(l['notes'], 'notes'),
      _limit(l['minutes'], 'meeting minutes'),
      _limit(l['designs'], 'designs'),
      if (l.containsKey('calendars')) _limit(l['calendars'], 'calendars'),
      mb == null ? 'Unlimited storage' : '${mb >= 1024 ? '${(mb / 1024).toStringAsFixed(mb % 1024 == 0 ? 0 : 1)} GB' : '$mb MB'} of storage',
      'The same plan on nestiy.com and your other devices',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final plans = _plans;
    return Scaffold(
      appBar: AppBar(title: const Text('Nestiy Pro')),
      body: FairyBackdrop(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 32),
          children: [
            const Center(child: Nestiy(NestiyPose.celebrate, size: 140)),
            Text('More room for your work', textAlign: TextAlign.center, style: heading(24)),
            const SizedBox(height: 6),
            Obx(() {
              final plan = _auth.user.value?.plan;
              final exp = plan?.expiresAt;
              return Text(
                plan != null && plan.paid && exp != null
                    ? 'You have ${plan.name} until ${DateFormat.yMMMd().format(exp)}. Buying more adds to it.'
                    : 'Pro lifts the limits on your account, here and on nestiy.com.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, height: 1.4),
              );
            }),
            const SizedBox(height: 18),
            if (_error != null)
              NestiyMessage(
                pose: NestiyPose.oops,
                title: 'Pro isn’t available right now',
                message: _error,
                action: OutlinedButton(onPressed: _load, child: const Text('Try again')),
              )
            else if (plans == null)
              const Padding(
                padding: EdgeInsets.only(top: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              if (plans.isNotEmpty) ...[
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pro includes', style: heading(17)),
                      const SizedBox(height: 8),
                      for (final b in _benefits(plans.last))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Icon(Icons.check_circle_rounded, size: 20, color: AppColors.success),
                              const SizedBox(width: 10),
                              Expanded(child: Text(b)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],
              for (final p in plans)
                if (_products[kAppleProducts[p.id]] case final product?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _option(p, product),
                  ),
              const SizedBox(height: 6),
              Text(
                'One-time purchase, charged to your Apple Account. Pro does not renew automatically; when the time ends, '
                'your account goes back to the free limits and keeps everything you made. Pro stays with your Nestiy account, '
                'so sign in with the same account on other devices to use it there.',
                style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.45),
              ),
              const SizedBox(height: 6),
              Wrap(
                children: [
                  TextButton(onPressed: () => launchUrl(Uri.parse(AppConfig.termsUrl)), child: const Text('Terms of use')),
                  TextButton(onPressed: () => launchUrl(Uri.parse(AppConfig.privacyUrl)), child: const Text('Privacy policy')),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _option(ProPlan p, StoreProduct product) {
    final yearly = p.months >= 12;
    return Obx(() {
      final busy = _store.busy.value;
      return GlassCard(
        padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.months == 1 ? '1 month of Pro' : '${p.months} months of Pro', style: heading(17)),
                  const SizedBox(height: 2),
                  Text(product.price, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.primaryDeep)),
                  if (yearly) Text('Best value', style: TextStyle(fontSize: 12.5, color: AppColors.success, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            FilledButton(
              key: ValueKey('buy-${p.id}'),
              style: FilledButton.styleFrom(minimumSize: const Size(96, 46)),
              onPressed: busy ? null : () => _store.buy(product.id),
              child: busy
                  ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.onPrimary))
                  : const Text('Buy'),
            ),
          ],
        ),
      );
    });
  }
}
