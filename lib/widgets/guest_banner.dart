import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../app/theme.dart';
import '../modules/auth/login_page.dart';
import '../services/auth_service.dart';
import 'fairy.dart';

/// Opens sign-in from guest mode (what was made as a guest is kept).
Future<void> signInFromGuest() => Get.to(() => const LoginPage())!;

/// The warning shown while using the app without an account.
class GuestBanner extends StatelessWidget {
  const GuestBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Get.find<AuthService>();
    return Obx(() {
      if (!auth.isGuest) return const SizedBox.shrink();
      return Container(
        key: const ValueKey('guest-banner'),
        margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        decoration: BoxDecoration(
          color: AppColors.notice,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.amber.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.amber),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Sign in to keep your data safe. As a guest, your work may be lost when you close the app.',
                style: TextStyle(color: AppColors.ink, fontSize: 13.5, height: 1.3),
              ),
            ),
            TextButton(onPressed: signInFromGuest, child: const Text('Sign in')),
          ],
        ),
      );
    });
  }
}

/// For things that need an account (email, Nestiy Support, plans): true if signed in,
/// otherwise explains and offers sign-in.
Future<bool> requireAccount(String what) async {
  final auth = Get.find<AuthService>();
  if (!auth.isGuest) return true;
  final go = await Get.dialog<bool>(
    barrierColor: kDialogBarrier,
    AlertDialog(
      icon: const Nestiy(NestiyPose.hello, size: 90),
      title: const Text('Sign in to use this'),
      content: Text('$what needs a free Nestiy account. Sign in or create one; what you made as a guest is kept.'),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: const Text('Not now')),
        TextButton(onPressed: () => Get.back(result: true), child: const Text('Sign in')),
      ],
    ),
  );
  if (go == true) await signInFromGuest();
  return false;
}
