import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../api/api_client.dart';
import '../../app/theme.dart';
import '../../office/minutes_share.dart';
import '../../services/minutes_api.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/fairy.dart';
import '../editor/pdf_export.dart';
import '../office/office_session.dart';
import '../../models/user.dart';
import '../../office/calendar_doc.dart';
import '../../office/office_doc.dart';
import '../../services/auth_service.dart';
import '../calendar/calendar_sync.dart';
import '../office/office_page.dart';
import '../../widgets/bottom_actions.dart';
import 'ask_nestiy_sheet.dart';

/// "Finish meeting & share": email the minutes as a PDF to the attendees, send
/// each task owner a calendar reminder for the due date, and ask Nestiy for
/// help with an action item. Same server actions as the website.
class ShareMinutesPage extends StatefulWidget {
  const ShareMinutesPage({super.key, required this.session, required this.itemId});

  final OfficeSession session;
  final String itemId;

  @override
  State<ShareMinutesPage> createState() => _ShareMinutesPageState();
}

class _TaskChoice {
  _TaskChoice(this.task) : remind = task.email.isNotEmpty && task.due.isNotEmpty;
  final MinutesTask task;
  bool remind;
}

class _ShareMinutesPageState extends State<ShareMinutesPage> {
  late MinutesShareData _data;
  late List<bool> _to;
  late List<_TaskChoice> _tasks;
  final _extra = TextEditingController();
  final _note = TextEditingController();
  bool _sendMinutes = true;
  MinutesCaps? _caps;
  String? _capsError;
  bool _sending = false;

  Map<String, dynamic>? get item => widget.session.itemById(widget.itemId);

  /// This Office's calendars, latest first; your own tasks also go into the chosen one.
  List<Map<String, dynamic>> get _calendars =>
      widget.session.items.where((i) => i['kind'] == ItemKind.calendar.id).toList()
        ..sort((a, b) => numOr(b['updatedAt'], 0).compareTo(numOr(a['updatedAt'], 0)));
  String? _calendarId;

  /// A task owned by the person taking the minutes (their email, or their name).
  bool _isMine(MinutesTask t) {
    final u = Get.find<AuthService>().user.value;
    if (u == null) return false;
    if (u.email.isNotEmpty && t.email.toLowerCase() == u.email.toLowerCase()) return true;
    final owner = t.owner.trim().toLowerCase(), name = u.name.trim().toLowerCase();
    if (owner.isEmpty || name.isEmpty) return false;
    return owner == name || owner == name.split(RegExp(r'\s+')).first;
  }

  @override
  void initState() {
    super.initState();
    _data = collectMinutes(item!);
    _to = [for (final a in _data.attendees) a.email.isNotEmpty];
    _tasks = [for (final t in _data.tasks) _TaskChoice(t)];
    // Your own tasks: reminders go to your email, and they go into your calendar.
    final me = Get.find<AuthService>().user.value;
    for (final c in _tasks) {
      if (_isMine(c.task) && me != null && c.task.email.isEmpty) c.task.email = me.email;
      if (_isMine(c.task) && c.task.due.isNotEmpty) c.remind = true;
    }
    final cals = _calendars;
    if (cals.isNotEmpty) _calendarId = strOf(cals.first['id']);
    Get.find<MinutesApi>().capabilities().then(
      (c) => mounted ? setState(() => _caps = c) : null,
      onError: (Object e) => mounted ? setState(() => _capsError = e is ApiException ? e.message : 'Could not check what the server can send.') : null,
    );
  }

  @override
  void dispose() {
    _extra.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _canEmail => _caps?.email == true;

  void _attendeeEmail(int i, String v) {
    final a = _data.attendees[i];
    a.email = v.trim();
    if (emailRe.hasMatch(a.email)) _to[i] = true;
    // Owners with this name get the same address.
    for (final c in _tasks) {
      if (c.task.owner.isNotEmpty && emailFor(c.task.owner, [a]).isNotEmpty) {
        c.task.email = a.email;
        if (c.task.due.isNotEmpty) c.remind = true;
      }
    }
    setState(() {});
  }

  Future<void> _pickDue(_TaskChoice c) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: c.task.due.isNotEmpty ? DateTime.parse(c.task.due) : now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (d != null) setState(() => c.task.due = ymd(d));
  }

  Future<void> _send() async {
    final it = item;
    if (it == null || _sending) return;
    final recipients = <({String name, String email})>[
      for (var i = 0; i < _data.attendees.length; i++)
        if (_to[i] && emailRe.hasMatch(_data.attendees[i].email)) (name: _data.attendees[i].name, email: _data.attendees[i].email),
      for (final e in _extra.text.split(RegExp(r'[,;\s]+')))
        if (emailRe.hasMatch(e)) (name: '', email: e.trim()),
    ];
    final reminders = _tasks.where((c) => c.remind).toList();
    if (!(_sendMinutes && recipients.isNotEmpty) && reminders.isEmpty) {
      showMessage('Choose people to email the minutes to, or turn on a calendar reminder.', error: true);
      return;
    }
    if (writeBackEmails(it, _data.attendees)) widget.session.changed(item: it);
    setState(() => _sending = true);
    final log = <(String, bool)>[];
    final api = Get.find<MinutesApi>();
    try {
      if (_sendMinutes && recipients.isNotEmpty) {
        try {
          final file = await buildPdf(it);
          final res = await api.sendMinutes(
            title: _data.title,
            meetingDate: _data.meetingDate,
            filename: _data.title.replaceAll(RegExp(r'[^\w\- ]+'), '').trim(),
            pdfBase64: base64Encode(await file.readAsBytes()),
            recipients: recipients,
            note: _note.text.trim(),
          );
          log.add(('Minutes emailed to ${res.sent.join(', ')}${res.failed.isNotEmpty ? ' (failed: ${res.failed.join(', ')})' : ''}', res.failed.isEmpty));
        } on ApiException catch (e) {
          log.add(('Minutes not sent: ${e.message}', false));
        }
      }
      for (final c in reminders) {
        final t = c.task;
        if (!emailRe.hasMatch(t.email)) {
          log.add(('No reminder for “${t.text}”: add the owner’s email.', false));
        } else if (t.due.isEmpty) {
          log.add(('No reminder for “${t.text}”: pick a due date.', false));
        } else {
          try {
            await api.sendReminder(title: _data.title, meetingDate: _data.meetingDate, task: t.text, owner: t.owner, email: t.email, due: t.due);
            log.add((
              'Calendar reminder sent to ${t.owner.isNotEmpty ? t.owner : t.email} for ${DateFormat('d MMM').format(DateTime.parse(t.due))}: “${t.text}”',
              true,
            ));
          } on ApiException catch (e) {
            log.add(('Reminder not sent for “${t.text}”: ${e.message}', false));
          }
        }
      }
      // Your own tasks also go into your calendar (and on to your other calendar, if it is set to).
      final cal = _calendarId == null ? null : widget.session.itemById(_calendarId!);
      if (cal != null) {
        for (final c in reminders.where((c) => _isMine(c.task) && c.task.due.isNotEmpty)) {
          final t = c.task;
          final (ev, isNew) = upsertTaskEvent(cal, key: t.key, task: t.text, due: t.due, meeting: _data.title);
          widget.session.changed(item: cal);
          log.add((
            '${isNew ? 'Added to' : 'Updated in'} your calendar “${strOf(cal['name'])}” on ${DateFormat('d MMM').format(DateTime.parse(t.due))}: “${t.text}”',
            true,
          ));
          final synced = await syncEvent(cal, ev, isNew ? CalendarChange.create : CalendarChange.update);
          if (synced != null) log.add((synced, !synced.startsWith('Not sent')));
          widget.session.changed(item: cal);
        }
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
    if (!mounted) return;
    await Get.dialog<void>(
      AlertDialog(
        icon: Nestiy(log.every((l) => l.$2) ? NestiyPose.celebrate : NestiyPose.oops, size: 90),
        title: Text(log.every((l) => l.$2) ? 'All sent!' : 'Sent, with some problems'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (text, ok) in log)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(ok ? Icons.check_circle : Icons.error_outline, size: 18, color: ok ? AppColors.success : AppColors.danger),
                      const SizedBox(width: 8),
                      Expanded(child: Text(text)),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Get.back(), child: const Text('OK'))],
      ),
      barrierColor: kDialogBarrier,
    );
    // Sent: back to the Office (if something failed, stay here to fix it and send again).
    if (mounted && log.every((l) => l.$2)) Get.until((r) => r.settings.name == OfficePage.route || r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final caps = _caps;
    return Scaffold(
      appBar: AppBar(title: const Text('Share & reminders')),
      body: FairyBackdrop(
        sparkles: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  NestiyBubble(
                    pose: NestiyPose.wink,
                    text: 'I’ll email the minutes to everyone, send each owner a calendar reminder for their task, and help with any action item.',
                  ),
                  if (_capsError != null || (caps != null && !caps.email))
                    Card(
                      color: AppColors.notice,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          _capsError ?? 'Email isn’t set up on the Nestiy website yet, so minutes and reminders can’t be sent. (The site owner adds a mailbox in api/config.php.)',
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text('Email the minutes', style: heading(19)),
                  const SizedBox(height: 6),
                  GlassCard(
                    padding: const EdgeInsets.fromLTRB(8, 4, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SwitchListTile(
                          contentPadding: const EdgeInsets.only(left: 8),
                          title: const Text('Email the minutes as a PDF'),
                          value: _sendMinutes && _canEmail,
                          onChanged: _canEmail ? (v) => setState(() => _sendMinutes = v) : null,
                        ),
                        if (_data.attendees.isEmpty)
                          Padding(
                            padding: EdgeInsets.fromLTRB(8, 0, 0, 8),
                            child: Text('No attendees yet. Add people in Take minutes, or type emails below.', style: TextStyle(color: AppColors.muted)),
                          ),
                        for (var i = 0; i < _data.attendees.length; i++)
                          Row(
                            children: [
                              Checkbox(value: _to[i], onChanged: (v) => setState(() => _to[i] = v ?? false)),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  _data.attendees[i].name,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.deep),
                                ),
                              ),
                              Expanded(
                                flex: 3,
                                child: TextFormField(
                                  initialValue: _data.attendees[i].email,
                                  keyboardType: TextInputType.emailAddress,
                                  autocorrect: false,
                                  decoration: const InputDecoration(hintText: 'email', isDense: true),
                                  onChanged: (v) => _attendeeEmail(i, v),
                                ),
                              ),
                            ],
                          ),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: TextField(
                            controller: _extra,
                            keyboardType: TextInputType.emailAddress,
                            autocorrect: false,
                            decoration: const InputDecoration(labelText: 'Also send to (emails)', isDense: true),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: TextField(
                            controller: _note,
                            minLines: 1,
                            maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(labelText: 'Message (optional)', isDense: true),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('Action items', style: heading(19)),
                  const SizedBox(height: 6),
                  if (_tasks.isEmpty) Text('No action items yet. Add them in Take minutes → Action items.', style: TextStyle(color: AppColors.muted)),
                  if (_tasks.any((c) => _isMine(c.task))) _myCalendarRow(),
                  for (final c in _tasks) ...[_taskCard(c, caps), const SizedBox(height: 10)],
                ],
              ),
            ),
            BottomActions(
              primary: FilledButton.icon(
                onPressed: _sending || !_canEmail ? null : _send,
                icon: _sending
                    ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.onPrimary))
                    : const Icon(Icons.send),
                label: Text(_sending ? 'Sending…' : 'Send'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Where your own tasks go: one of this Office's calendars.
  Widget _myCalendarRow() {
    final cals = _calendars;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: cals.isEmpty
            ? Row(
                children: [
                  Icon(Icons.event_note_outlined, color: AppColors.muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Add a Calendar to this Office and your own tasks will go into it too.',
                      style: TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  Icon(Icons.event_available, color: AppColors.blue),
                  const SizedBox(width: 10),
                  Expanded(
                    child: cals.length == 1
                        ? Text('Your own tasks also go into “${strOf(cals.first['name'])}”.', style: TextStyle(color: AppColors.ink))
                        : DropdownButtonFormField<String>(
                            key: const ValueKey('my-calendar'),
                            initialValue: _calendarId,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Your own tasks also go into', isDense: true),
                            items: [for (final c in cals) DropdownMenuItem(value: strOf(c['id']), child: Text(strOf(c['name'])))],
                            onChanged: (v) => setState(() => _calendarId = v),
                          ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _taskCard(_TaskChoice c, MinutesCaps? caps) {
    final t = c.task;
    final names = [for (final a in _data.attendees) a.name];
    final hasReport = savedReport(item!, t.key) != null;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  t.text,
                  style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep),
                ),
              ),
              if (_isMine(t))
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: AppColors.blue.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    'You',
                    style: TextStyle(fontSize: 12, color: AppColors.ink, fontWeight: FontWeight.w700),
                  ),
                ),
              if (t.status.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(10)),
                  child: Text(t.status, style: TextStyle(fontSize: 12, color: AppColors.ink)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: names.isEmpty
                    ? TextFormField(
                        initialValue: t.owner,
                        decoration: const InputDecoration(labelText: 'Owner', isDense: true),
                        onChanged: (v) => t.owner = v.trim(),
                      )
                    : DropdownButtonFormField<String>(
                        initialValue: names.contains(t.owner) ? t.owner : null,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Owner', isDense: true),
                        hint: Text(t.owner.isEmpty ? 'Choose' : t.owner),
                        items: [
                          for (final n in names)
                            DropdownMenuItem(
                              value: n,
                              child: Text(n, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (v) => setState(() {
                          t.owner = v ?? '';
                          t.email = emailFor(t.owner, _data.attendees);
                          if (t.email.isNotEmpty && t.due.isNotEmpty) c.remind = true;
                        }),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  onTap: () => _pickDue(c),
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'Due date', isDense: true, suffixIcon: Icon(Icons.event_outlined, size: 20)),
                    child: Text(t.due.isEmpty ? (t.dueText.isEmpty ? 'Pick' : '“${t.dueText}”?') : DateFormat('d MMM y').format(DateTime.parse(t.due))),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextFormField(
            key: ValueKey('email-${t.key}-${t.owner}'),
            initialValue: t.email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Owner’s email', isDense: true),
            onChanged: (v) => setState(() => t.email = v.trim()),
          ),
          Row(
            children: [
              Expanded(
                child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                  title: const Text('Calendar reminder'),
                  value: c.remind && _canEmail,
                  onChanged: _canEmail ? (v) => setState(() => c.remind = v ?? false) : null,
                ),
              ),
              TextButton.icon(
                onPressed: caps?.support == true
                    ? () async {
                        await showAskNestiy(context, session: widget.session, itemId: widget.itemId, task: t);
                        if (mounted) setState(() {});
                      }
                    : () => showMessage('Nestiy Support isn’t switched on for the website yet (the site owner adds an API key).', error: true),
                icon: const Icon(Icons.auto_awesome, size: 18),
                label: Text(hasReport ? 'Nestiy’s report' : 'Ask Nestiy'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
