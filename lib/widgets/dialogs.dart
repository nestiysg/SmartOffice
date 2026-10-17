import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../app/config.dart';
import '../api/api_client.dart';
import '../app/theme.dart';
import '../services/auth_service.dart';
import '../models/user.dart';
import 'fairy.dart';

void showMessage(String message, {bool error = false}) {
  final ctx = Get.context;
  if (ctx == null) return;
  ScaffoldMessenger.of(ctx)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), backgroundColor: error ? AppColors.danger : AppColors.deep, behavior: SnackBarBehavior.floating));
}

Future<bool> confirmDialog(String title, String message, {String confirm = 'Delete', bool danger = true}) async {
  final ok = await Get.dialog<bool>(
    barrierColor: kDialogBarrier,
    AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Get.back(result: true),
          style: TextButton.styleFrom(foregroundColor: danger ? AppColors.danger : AppColors.primary),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return ok == true;
}

Future<String?> textInputDialog(String title, {String initial = '', String label = 'Name', String action = 'Save', int maxLength = 120}) async {
  final ctrl = TextEditingController(text: initial);
  final result = await Get.dialog<String>(
    barrierColor: kDialogBarrier,
    AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLength: maxLength,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: label),
        onSubmitted: (v) => Get.back(result: v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Get.back(result: ctrl.text.trim()),
          child: Text(action),
        ),
      ],
    ),
  );
  return result;
}

/// Explains a plan limit. Plans are bought on the website, never in the app;
/// the "manage" link only shows when [AppConfig.showWebUpgradeLink] is on.
Future<void> showPlanLimit(String message, Plan plan) {
  final auth = Get.find<AuthService>();
  final canBuy = AppConfig.showWebUpgradeLink && !auth.isGuest;
  return Get.dialog(
    barrierColor: kDialogBarrier,
    AlertDialog(
      icon: const Nestiy(NestiyPose.oops, size: 120),
      title: Text('${plan.name} plan limit', textAlign: TextAlign.center),
      content: Text(
        auth.isGuest
            ? '$message\n\nCreate a free account to keep your work, and go Pro on the Nestiy website for more.'
            : canBuy
            ? '$message\n\nGo Pro on the Nestiy website for more, then come back here: your plan works in the app straight away.'
            : message,
      ),
      actions: [
        if (canBuy)
          TextButton(
            onPressed: () async {
              Get.back();
              try {
                await auth.openPlansOnWeb();
              } on ApiException catch (e) {
                showMessage(e.message, error: true);
              }
            },
            child: const Text('Go Pro'),
          ),
        TextButton(onPressed: () => Get.back(), child: const Text('OK')),
      ],
    ),
  );
}

/// A bottom sheet of choices (ListTiles), on a Material surface so taps show.
Future<T?> optionSheet<T>(List<Widget> children) {
  return Get.bottomSheet<T>(
    SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    ),
    isScrollControlled: true,
    backgroundColor: AppColors.sheet,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
  );
}

class BusyOverlay {
  static Future<T> run<T>(Future<T> Function() task, {String label = 'Please wait…'}) async {
    Get.dialog(
      barrierColor: kDialogBarrier,
      PopScope(
        canPop: false,
        child: Center(
          child: Material(
            color: AppColors.sheet,
            borderRadius: BorderRadius.circular(28),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 18, 28, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Nestiy(NestiyPose.thinking, size: 110),
                  Text(label, style: heading(16)),
                  const SizedBox(height: 12),
                  const SizedBox(width: 120, child: LinearProgressIndicator(minHeight: 5, borderRadius: BorderRadius.all(Radius.circular(4)))),
                ],
              ),
            ),
          ),
        ),
      ),
      barrierDismissible: false,
    );
    try {
      return await task();
    } finally {
      if (Get.isDialogOpen == true) Get.back();
    }
  }
}
