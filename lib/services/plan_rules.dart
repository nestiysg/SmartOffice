import 'dart:convert';

import '../models/user.dart';
import '../office/office_doc.dart';

/// The same checks the website makes before creating something (canCreate() in
/// workplace.js). The server checks again on every save, so these only save the
/// person a wasted step; they are not what enforces the plan.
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

  /// Null when allowed, otherwise the message to show.
  String? blockCreate(ItemKind kind) {
    final limit = plan.limitFor(kind);
    if (limit == null) return null;
    final n = used(kind);
    if (n < limit) return null;
    return 'You’ve used $n of $limit ${kind.plural} on the ${plan.name} plan. '
        'Delete one you no longer need to make room.';
  }

  /// Null when [extraBytes] more still fits in the plan's storage.
  String? blockStorage(int extraBytes) {
    final limit = plan.storageLimitBytes;
    if (limit == null) return null;
    if (usedBytes() + extraBytes <= limit) return null;
    return 'This would go over the ${plan.limits['storageMb']} MB of storage on the ${plan.name} plan. '
        'Remove some photos or pages to make room.';
  }
}

int officeBytes(Map<String, dynamic> office) => utf8.encode(jsonEncode(office)).length;
