import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/config.dart';
import '../app/theme.dart';
import 'dialogs.dart';

/// "Report AI content": anyone can flag something the AI wrote (Google Play's AI-generated
/// content policy, and App Store guideline 1.2). It opens an email to Nestiy support with the
/// reason, where it was and a short excerpt.
Future<void> reportAiContent({required String where, String excerpt = ''}) async {
  final reason = await optionSheet<String>([
    Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      child: Text('Report AI content', style: heading(18)),
    ),
    Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Text('What is wrong with what Nestiy wrote?', style: TextStyle(color: AppColors.muted)),
    ),
    for (final r in const ['Offensive or harmful', 'Wrong or misleading', 'Private information that shouldn’t be there', 'Something else'])
      ListTile(
        key: ValueKey('report-ai-$r'),
        leading: const Icon(Icons.flag_outlined),
        title: Text(r),
        onTap: () => Get.back(result: r),
      ),
  ]);
  if (reason == null) return;
  final short = excerpt.trim().length > 600 ? '${excerpt.trim().substring(0, 600)}…' : excerpt.trim();
  final uri = Uri(
    scheme: 'mailto',
    path: AppConfig.supportEmail,
    query: _query({
      'subject': 'Report AI content (My Office): $reason',
      'body': 'Reason: $reason\nWhere: $where\n${short.isEmpty ? '' : '\nWhat Nestiy wrote:\n$short\n'}\nAnything else you’d like to tell us:\n',
    }),
  );
  var opened = false;
  try {
    opened = await launchUrl(uri);
  } catch (_) {}
  if (!opened) showMessage('Please email ${AppConfig.supportEmail} with what Nestiy wrote and why. Thank you!');
}

String _query(Map<String, String> q) => q.entries.map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}').join('&');
