import 'dart:convert';

import '../models/user.dart';
import '../office/office_doc.dart';

/// The same checks the website makes before creating something (canCreate() in
/// workplace.js). The server checks again on every save, so these only save the
/// person a wasted step; they are not what enforces the account's limits.
/// What to show when one is reached is in widgets/limit_notice.dart.
class PlanRules {
  PlanRules(this.plan, this.office);

  final Plan plan;

  /// The open Office, including changes that are not saved yet.
  final Map<String, dynamic> office;

  Map<String, int> get _savedHere => plan.usageByOffice[strOf(office['id'])] ?? const {};

  /// Usage across every Office, counting this one as it is now.
  int used(ItemKind kind) {
    final key = kind.limitKey;
    return (plan.usage[key] ?? 0) - (_savedHere[key] ?? 0) + (countKinds(office)[key] ?? 0);
  }

  int usedBytes() => (plan.usage['bytes'] ?? 0) - (_savedHere['bytes'] ?? 0) + officeBytes(office);

  /// Whether one more [kind] fits in the account's limit.
  bool canCreate(ItemKind kind) {
    final limit = plan.limitFor(kind);
    return limit == null || used(kind) < limit;
  }

  /// Whether [extraBytes] more still fit in the account's storage.
  bool fits(int extraBytes) {
    final limit = plan.storageLimitBytes;
    return limit == null || usedBytes() + extraBytes <= limit;
  }
}

int officeBytes(Map<String, dynamic> office) => utf8.encode(jsonEncode(office)).length;
