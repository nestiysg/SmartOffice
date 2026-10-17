import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/theme.dart';
import 'office_session.dart';

/// "Saved" / "Saving…" chip for the app bar; tap it to see why a save failed.
class SaveStatus extends StatelessWidget {
  const SaveStatus({super.key, required this.session});
  final OfficeSession session;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final (IconData icon, String label, Color color) = switch (session.saveState.value) {
        SaveState.saved => (Icons.cloud_done_rounded, 'Saved', AppColors.success),
        SaveState.pending => (Icons.cloud_queue, 'Editing', AppColors.muted),
        SaveState.saving => (Icons.cloud_upload_outlined, 'Saving…', AppColors.muted),
        SaveState.error => (Icons.error_outline, 'Not saved', AppColors.danger),
        SaveState.conflict => (Icons.sync_problem, 'Changed elsewhere', AppColors.amber),
      };
      return InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: session.saveMessage.value.isEmpty
            ? null
            : () => Get.dialog(
                barrierColor: kDialogBarrier,
                AlertDialog(
                  title: Text(label),
                  content: Text(session.saveMessage.value),
                  actions: [TextButton(onPressed: () => Get.back(), child: const Text('OK'))],
                ),
              ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
    });
  }
}
