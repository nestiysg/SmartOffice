import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../api/api_client.dart';
import '../models/user.dart';
import '../services/auth_service.dart';
import '../services/plan_rules.dart';
import '../app/theme.dart';
import 'fairy.dart';

/// Which of the account's limits was reached. The website sets the limits for each
/// account and enforces them on every save; the app only says which one was reached.
///
/// The app is the free companion of nestiy.com (App Store guideline 3.1.3(f)): these
/// texts are made here and never mention plans, prices or buying. The server's own
/// message is never shown, because it can.
enum AccountLimit {
  notes(ItemKind.note),
  designs(ItemKind.design),
  minutes(ItemKind.minutes),
  calendars(ItemKind.calendar),
  storage(null),
  unknown(null);

  const AccountLimit(this.kind);
  final ItemKind? kind;

  static AccountLimit forKind(ItemKind kind) => values.firstWhere((l) => l.kind == kind);

  /// From the website's `limit` value (`notes`, `designs`, `minutes`, `calendars`, `storage`), if it sends one.
  static AccountLimit? fromKey(Object? key) {
    if (key == 'storage' || key == 'storageMb' || key == 'bytes') return storage;
    for (final l in values) {
      if (l.kind != null && (l.kind!.limitKey == key || l.kind!.id == key)) return l;
    }
    return null;
  }

  /// Which limit a `plan_limit` answer from the server is about: the `limit` it names,
  /// otherwise the one the open Office is over by the app's own count.
  static AccountLimit fromError(ApiException e, PlanRules? rules) {
    final named = fromKey(e.data?['limit']);
    if (named != null) return named;
    if (rules != null) {
      for (final kind in ItemKind.limited) {
        final limit = rules.plan.limitFor(kind);
        if (limit != null && rules.used(kind) > limit) return forKind(kind);
      }
      if (!rules.fits(0)) return storage;
    }
    return unknown;
  }

  String get title => this == storage ? 'Storage is full' : 'Limit reached';

  String get message => switch (this) {
    storage => 'Your account has reached its storage limit.',
    unknown => 'Your account has reached one of its limits.',
    _ => 'Your account has reached its limit for ${kind!.plural}.',
  };

  String get hint => switch (this) {
    storage => 'Remove some photos or pages you no longer need to make room.',
    unknown => 'Remove something you no longer need to make room.',
    _ => 'Delete one you no longer need to make room.',
  };
}

/// The one extra line under the limit notice (owner's decision, Dec 2026, for every Nestiy
/// app): plain text, not a link or a button, and no buy, upgrade, plan or price words.
const limitNoticeAccountLine = 'Manage your account at nestiy.com';

/// The notice shown when one of the account's limits is reached; nothing else in the app
/// mentions limits.
Future<void> showLimitNotice(AccountLimit limit) {
  final guest = Get.isRegistered<AuthService>() && Get.find<AuthService>().isGuest;
  return Get.dialog(
    barrierColor: kDialogBarrier,
    AlertDialog(
      key: const ValueKey('limit-notice'),
      icon: const Nestiy(NestiyPose.oops, size: 120),
      title: Text(limit.title, textAlign: TextAlign.center),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${limit.message} ${limit.hint}${guest ? '\n\nCreate an account to keep your work.' : ''}'),
          if (!guest) ...[
            const SizedBox(height: 12),
            // plain text on purpose: not tappable (App Store 3.1.1 / 3.1.3(f), Google Play)
            Text(
              limitNoticeAccountLine,
              key: const ValueKey('limit-account-line'),
              style: TextStyle(color: AppColors.muted, fontSize: 13.5),
            ),
          ],
        ],
      ),
      actions: [TextButton(onPressed: () => Get.back(), child: const Text('OK'))],
    ),
  );
}
