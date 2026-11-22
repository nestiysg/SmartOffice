import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../app/theme.dart';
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

/// Explains a plan limit; on iPhone / iPad it offers Pro (In-App Purchase).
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
  /// [status], when given, replaces [label] as it changes (for example upload progress).
  static Future<T> run<T>(Future<T> Function() task, {String label = 'Please wait…', ValueListenable<String>? status}) async {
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
                  if (status == null)
                    Text(label, style: heading(16), textAlign: TextAlign.center)
                  else
                    ValueListenableBuilder<String>(
                      valueListenable: status,
                      builder: (_, v, _) => Text(v.isEmpty ? label : v, style: heading(16), textAlign: TextAlign.center),
                    ),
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
