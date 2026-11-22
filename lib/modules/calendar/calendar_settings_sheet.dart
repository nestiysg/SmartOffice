import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../office/calendar_doc.dart';
import '../../office/minutes_share.dart' show emailRe;
import '../../office/office_doc.dart';
import '../../widgets/fairy.dart';
import '../office/office_session.dart';

/// Per-calendar settings: send this calendar's events to another calendar
/// (Google, Outlook, Apple…) by email invitation, and when.
Future<void> showCalendarSettings(BuildContext context, {required OfficeSession session, required String itemId}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.sheet,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _CalendarSettings(session: session, itemId: itemId),
  );
}

class _CalendarSettings extends StatefulWidget {
  const _CalendarSettings({required this.session, required this.itemId});
  final OfficeSession session;
  final String itemId;

  @override
  State<_CalendarSettings> createState() => _CalendarSettingsState();
}

class _CalendarSettingsState extends State<_CalendarSettings> {
  late final Map<String, dynamic> _s = Map.of(syncSettings(widget.session.itemById(widget.itemId)!));
  late final _email = TextEditingController(text: strOf(_s['email']));
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _save() {
    final email = _email.text.trim();
    if (_s['enabled'] == true && !emailRe.hasMatch(email)) {
      setState(() => _error = 'Enter the email address of your other calendar.');
      return;
    }
    final it = widget.session.itemById(widget.itemId);
    if (it == null) return;
    syncSettings(it)
      ..addAll(_s)
      ..['email'] = email.toLowerCase();
    widget.session.changed(item: it);
    Navigator.of(context).pop();
  }

  Widget _when(String key, String title, String subtitle) => CheckboxListTile(
    key: ValueKey('sync-$key'),
    contentPadding: EdgeInsets.zero,
    controlAffinity: ListTileControlAffinity.leading,
    value: _s[key] != false,
    onChanged: _s['enabled'] == true ? (v) => setState(() => _s[key] = v ?? false) : null,
    title: Text(title),
    subtitle: Text(subtitle, style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
  );

  @override
  Widget build(BuildContext context) {
    final on = _s['enabled'] == true;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Nestiy(NestiyPose.working, size: 60),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Calendar settings', style: heading(21, weight: FontWeight.w900)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              key: const ValueKey('sync-enabled'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Send events to another calendar'),
              subtitle: Text(
                'I email an invitation to your other calendar (Google, Outlook, Apple…), so these events show there too.',
                style: TextStyle(color: AppColors.muted, fontSize: 12.5),
              ),
              value: on,
              onChanged: (v) => setState(() {
                _s['enabled'] = v;
                _error = null;
              }),
            ),
            const SizedBox(height: 6),
            TextField(
              key: const ValueKey('sync-email'),
              controller: _email,
              enabled: on,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: InputDecoration(labelText: 'Other calendar’s email', hintText: 'you@gmail.com', errorText: _error),
            ),
            const SizedBox(height: 12),
            Text(
              'Send an invitation when',
              style: TextStyle(fontWeight: FontWeight.w700, color: on ? AppColors.deep : AppColors.muted),
            ),
            _when('onCreate', 'I add an event', 'It’s added to the other calendar.'),
            _when('onUpdate', 'I change an event', 'The other calendar updates the same event.'),
            _when('onDelete', 'I delete an event', 'A cancellation removes it from the other calendar.'),
            const SizedBox(height: 12),
            FilledButton(onPressed: _save, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}
