import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../api/api_client.dart';
import '../../app/theme.dart';
import '../../office/minutes_share.dart';
import '../../services/minutes_api.dart';
import '../../widgets/fairy.dart';
import '../office/office_session.dart';

/// "Ask Nestiy" about one action item: Nestiy Support researches or drafts it
/// and writes a report (also emailed to the owner, or to you). The report is
/// kept with the minutes, like on the website.
Future<void> showAskNestiy(BuildContext context, {required OfficeSession session, required String itemId, required MinutesTask task}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _AskNestiy(session: session, itemId: itemId, task: task),
  );
}

/// A saved report for [task], if Nestiy wrote one before.
Map<String, dynamic>? savedReport(Map<String, dynamic> item, String key) {
  final all = item['supportReports'];
  final r = all is Map ? all[key] : null;
  return r is Map ? r.cast<String, dynamic>() : null;
}

class _AskNestiy extends StatefulWidget {
  const _AskNestiy({required this.session, required this.itemId, required this.task});
  final OfficeSession session;
  final String itemId;
  final MinutesTask task;

  @override
  State<_AskNestiy> createState() => _AskNestiyState();
}

class _AskNestiyState extends State<_AskNestiy> {
  final _question = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _report;

  static const _ideas = ['Draft an email for this', 'Make a step-by-step plan', 'Research the options and prices', 'Write a checklist'];

  @override
  void initState() {
    super.initState();
    final item = widget.session.itemById(widget.itemId);
    if (item != null) _report = savedReport(item, widget.task.key);
  }

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final item = widget.session.itemById(widget.itemId);
    if (item == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final t = widget.task;
    final data = collectMinutes(item);
    try {
      final rep = await Get.find<MinutesApi>().support(
        title: data.title,
        meetingDate: data.meetingDate,
        task: t.text,
        owner: t.owner,
        email: emailRe.hasMatch(t.email) ? t.email : '',
        due: t.due.isNotEmpty ? t.due : t.dueText,
        context: data.context,
        question: _question.text.trim(),
      );
      final saved = <String, dynamic>{'markdown': rep.markdown, 'html': rep.html, 'sentTo': rep.sentTo, 'at': DateTime.now().millisecondsSinceEpoch};
      final reports = item['supportReports'] is Map ? (item['supportReports'] as Map) : (item['supportReports'] = <String, dynamic>{});
      reports[t.key] = saved;
      widget.session.changed(item: item);
      if (mounted) setState(() => _report = saved);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.task;
    final report = _report;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: report != null ? 0.9 : 0.75,
        maxChildSize: 0.95,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          children: [
            Row(
              children: [
                Nestiy(_busy ? NestiyPose.thinking : (report != null ? NestiyPose.celebrate : NestiyPose.idea), size: 64),
                const SizedBox(width: 8),
                Expanded(child: Text('Ask Nestiy', style: heading(22, weight: FontWeight.w900))),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.text, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep)),
                  if (t.owner.isNotEmpty || t.dueText.isNotEmpty)
                    Text(
                      [if (t.owner.isNotEmpty) 'Owner: ${t.owner}', if (t.dueText.isNotEmpty) 'Due: ${t.dueText}'].join('  ·  '),
                      style: const TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_busy)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 14),
                    Text(
                      'Nestiy is working on it: researching, drafting and checking.\nThis can take a minute or two.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
              )
            else ...[
              TextField(
                controller: _question,
                minLines: 1,
                maxLines: 4,
                maxLength: 1000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'What do you need help with? (optional)'),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [for (final i in _ideas) ActionChip(label: Text(i), onPressed: () => setState(() => _question.text = i))],
              ),
              const SizedBox(height: 12),
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFFDECEA), borderRadius: BorderRadius.circular(14)),
                  child: Text(_error!, style: const TextStyle(color: AppColors.danger)),
                ),
              FilledButton.icon(
                onPressed: _ask,
                icon: const Icon(Icons.auto_awesome),
                label: Text(report != null ? 'Ask again' : 'Ask Nestiy'),
              ),
              const SizedBox(height: 6),
              Text(
                emailRe.hasMatch(t.email)
                    ? 'The report is also emailed to ${t.email}.'
                    : 'The report is also emailed to you. Add the owner’s email in the Attendees table to send it to them.',
                style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
            ],
            if (report != null && !_busy) ...[
              const Divider(height: 32),
              Text('Nestiy’s report', style: heading(18)),
              if (report['sentTo'] != null)
                Text('Emailed to ${report['sentTo']}', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              const SizedBox(height: 8),
              MarkdownBody(
                data: (report['markdown'] as String?) ?? 'This report was written on the website. Open the minutes there to read it.',
                selectable: true,
                onTapLink: (_, href, _) {
                  final uri = href == null ? null : Uri.tryParse(href);
                  if (uri != null) launchUrl(uri, mode: LaunchMode.externalApplication);
                },
              ),
              const SizedBox(height: 10),
              const Text(
                'Prepared by an AI assistant. Please check important details before acting on them.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
