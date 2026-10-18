/// A Smart Office account, as returned by `auth.php` (`public_user()` on the server).
class AppUser {
  AppUser({
    required this.id,
    required this.email,
    required this.name,
    required this.role,
    required this.mustChangePassword,
    required this.plan,
    this.country = '',
    this.guest = false,
  });

  final int id;
  final String email;
  final String name;
  final String role;
  final bool mustChangePassword;
  final Plan plan;

  /// ISO country code ("SG"); empty for older accounts and Google / Apple sign-ups until asked.
  final String country;

  /// Using the app without an account: nothing is saved to the server.
  final bool guest;

  bool get isAdmin => role == 'admin';
  String get displayName => name.isNotEmpty ? name : email;

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
    id: (j['id'] as num).toInt(),
    email: j['email'] as String? ?? '',
    name: j['name'] as String? ?? '',
    role: j['role'] as String? ?? 'user',
    mustChangePassword: j['mustChangePassword'] == true,
    plan: Plan.fromJson((j['plan'] as Map?)?.cast<String, dynamic>() ?? const {}),
    country: j['country'] as String? ?? '',
  );

  AppUser copyWith({Plan? plan, String? name, String? email, bool? mustChangePassword, String? country}) => AppUser(
    id: id,
    email: email ?? this.email,
    name: name ?? this.name,
    role: role,
    mustChangePassword: mustChangePassword ?? this.mustChangePassword,
    plan: plan ?? this.plan,
    country: country ?? this.country,
    guest: guest,
  );
}

/// The kinds of item an Office holds, with the keys the plan limits use.
enum ItemKind {
  note('note', 'notes', 'Note', 'notes'),
  design('design', 'designs', 'Design', 'designs'),
  minutes('minutes', 'minutes', 'Meeting minutes', 'meeting minutes'),
  calendar('calendar', 'calendars', 'Calendar', 'calendars');

  const ItemKind(this.id, this.limitKey, this.label, this.plural);

  /// Value of `kind` in the saved JSON.
  final String id;

  /// Key in the plan's `limits` and `usage`.
  final String limitKey;
  final String label;
  final String plural;

  /// The kinds the plan limits (calendars too, when the website sets a limit for them).
  static List<ItemKind> get limited => values;

  static ItemKind fromId(String? id) => ItemKind.values.firstWhere((k) => k.id == id, orElse: () => ItemKind.note);
}

/// Plan limits and usage (`plan_summary()` in `api/plans.php`). A null limit means unlimited.
class Plan {
  Plan({
    required this.id,
    required this.name,
    required this.paid,
    required this.unlimited,
    required this.expiresAt,
    required this.limits,
    required this.usage,
    required this.usageByOffice,
    this.expiredPlan,
  });

  final String id;
  final String name;
  final bool paid;
  final bool unlimited;
  final DateTime? expiresAt;
  final String? expiredPlan;

  /// `notes`, `designs`, `minutes`, `calendars`, `storageMb` → limit, or null for unlimited.
  /// (A website that doesn't send `calendars` yet leaves calendars unlimited.)
  final Map<String, int?> limits;

  /// `notes`, `designs`, `minutes`, `calendars`, `bytes` across all of this account's Offices.
  final Map<String, int> usage;

  /// The same counts for each saved Office, by Office id.
  final Map<String, Map<String, int>> usageByOffice;

  bool get isFree => id == 'free';

  int? limitFor(ItemKind kind) => unlimited ? null : limits[kind.limitKey];
  int? get storageLimitBytes {
    final mb = unlimited ? null : limits['storageMb'];
    return mb == null ? null : mb * 1024 * 1024;
  }

  factory Plan.fromJson(Map<String, dynamic> j) {
    int? lim(dynamic v) => v == null ? null : (v as num).toInt();
    final rawLimits = (j['limits'] as Map?)?.cast<String, dynamic>() ?? const {};
    final rawUsage = (j['usage'] as Map?)?.cast<String, dynamic>() ?? const {};
    final byOffice = <String, Map<String, int>>{};
    final rawBy = rawUsage['byWorkplace'];
    if (rawBy is Map) {
      rawBy.forEach((k, v) {
        if (v is Map) {
          byOffice[k.toString()] = v.map((kk, vv) => MapEntry(kk.toString(), (vv as num?)?.toInt() ?? 0));
        }
      });
    }
    final exp = j['expiresAt'];
    return Plan(
      id: j['id'] as String? ?? 'free',
      name: j['name'] as String? ?? 'Free',
      paid: j['paid'] == true,
      unlimited: j['unlimited'] == true,
      expiresAt: exp is num ? DateTime.fromMillisecondsSinceEpoch(exp.toInt()) : null,
      expiredPlan: j['expiredPlan'] as String?,
      limits: {
        'notes': lim(rawLimits['notes']),
        'designs': lim(rawLimits['designs']),
        'minutes': lim(rawLimits['minutes']),
        'calendars': lim(rawLimits['calendars']),
        'storageMb': lim(rawLimits['storageMb']),
      },
      usage: {
        for (final k in ['notes', 'designs', 'minutes', 'calendars', 'bytes']) k: (rawUsage[k] as num?)?.toInt() ?? 0,
      },
      usageByOffice: byOffice,
    );
  }
}
