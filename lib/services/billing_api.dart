import '../api/api_client.dart';

/// A Pro plan from the website's catalogue (`billing.php?action=plans`).
class ProPlan {
  ProPlan({required this.id, required this.name, required this.months, required this.limits});

  final String id;
  final String name;
  final int months;

  /// `notes`, `designs`, `minutes`, `calendars`, `storageMb`, `tripsPerMonth` → limit, or null for unlimited.
  final Map<String, int?> limits;

  factory ProPlan.fromJson(Map<String, dynamic> j) {
    int? lim(dynamic v) => v == null ? null : (v as num).toInt();
    return ProPlan(
      id: j['id'] as String? ?? '',
      name: j['name'] as String? ?? 'Pro',
      months: (j['months'] as num?)?.toInt() ?? 1,
      limits: {
        for (final k in ['notes', 'designs', 'minutes', 'calendars', 'storageMb', 'tripsPerMonth'])
          if (j.containsKey(k)) k: lim(j[k]),
      },
    );
  }
}

/// Plans and App Store purchases (`api/billing.php`), shared with the website.
class BillingApi {
  BillingApi(this.api);
  final ApiClient api;

  /// The Pro plans on sale (prices come from the App Store, not from here).
  Future<List<ProPlan>> plans() async {
    final res = await api.get('billing', 'plans');
    return (res['plans'] as List? ?? const []).whereType<Map>().map((p) => ProPlan.fromJson(p.cast<String, dynamic>())).toList();
  }

  /// Sends an App Store transaction to the server, which checks it with Apple's
  /// signature and adds the plan to this account. Returns the account's plan.
  /// Safe to call again for the same transaction.
  Future<Map<String, dynamic>?> appleVerify({required String signedTransaction, required String productId, String? transactionId}) async {
    final res = await api.post('billing', 'apple_verify', {
      'signedTransaction': signedTransaction,
      'productId': productId,
      'transactionId': ?transactionId,
    });
    return (res['plan'] as Map?)?.cast<String, dynamic>();
  }
}
