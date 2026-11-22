import 'package:flutter_test/flutter_test.dart';
import 'package:smart_office/api/api_client.dart';
import 'package:smart_office/models/user.dart';
import 'package:smart_office/office/office_doc.dart';
import 'package:smart_office/services/plan_rules.dart';
import 'package:smart_office/widgets/limit_notice.dart';

import 'screens_test.dart' show freePlan;

void main() {
  // the website's own text names the plan: the app must never show it
  ApiException limitError([Map<String, dynamic>? data]) => ApiException(
    'Your Free plan allows 2 notes. Upgrade to Pro for more.',
    status: 402,
    code: 'plan_limit',
    data: {'ok': false, 'code': 'plan_limit', ...?data},
  );

  test('the notice says which limit was reached, in neutral words', () {
    expect(AccountLimit.notes.message, 'Your account has reached its limit for notes.');
    expect(AccountLimit.minutes.message, 'Your account has reached its limit for meeting minutes.');
    expect(AccountLimit.storage.message, 'Your account has reached its storage limit.');
    for (final l in AccountLimit.values) {
      expect('${l.title} ${l.message} ${l.hint}', isNot(matches(RegExp(r'\b(pro|plans?|upgrade|buy|price)\b', caseSensitive: false))));
    }
  });

  test('a limit the server names is used as it is', () {
    expect(AccountLimit.fromError(limitError({'limit': 'designs'}), null), AccountLimit.designs);
    expect(AccountLimit.fromError(limitError({'limit': 'storage'}), null), AccountLimit.storage);
  });

  test('otherwise the app works out which limit the Office is over', () {
    final office = newOffice('Head office');
    (office['items'] as List)
      ..add(newItem(ItemKind.note, 'a'))
      ..add(newItem(ItemKind.note, 'b'));
    // 1 note saved elsewhere + 2 here = 3 of 2
    final rules = PlanRules(freePlan(notes: 1), office);
    expect(AccountLimit.fromError(limitError(), rules), AccountLimit.notes);
    expect(AccountLimit.fromError(limitError(), null), AccountLimit.unknown);
  });

  test('a website "Pro trial" plan only changes the limits; the app shows nothing about it', () {
    final p = Plan.fromJson({
      'id': 'trial',
      'name': 'Pro trial',
      'paid': true,
      'trial': true,
      'unlimited': false,
      'expiresAt': DateTime(2026, 12, 22).millisecondsSinceEpoch,
      'limits': {'notes': 50, 'designs': 50, 'minutes': 50, 'calendars': 5, 'storageMb': 1000},
    });
    expect(p.limitFor(ItemKind.note), 50);
    expect(p.limitFor(ItemKind.calendar), 5);
    // the neutral notice never names the plan
    expect(AccountLimit.notes.message, isNot(contains('trial')));
    expect(AccountLimit.notes.message, isNot(contains('Pro')));
  });
}
