import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../office/minutes_followup.dart';
import '../../office/minutes_templates.dart';
import '../../office/office_doc.dart';

class NewMinutes {
  NewMinutes(this.name, this.when, this.template, [this.previous]);
  final String name;
  final DateTime when;
  final MinutesTemplate template;

  /// The minutes this meeting continues (attached below it), if any.
  final Map<String, dynamic>? previous;
}

/// Name, date, time and template for new meeting minutes (the website's "New minutes" dialog).
/// [earlier]: the Office's meeting minutes, to continue a meeting series from.
Future<NewMinutes?> showNewMinutesSheet(BuildContext context, {List<Map<String, dynamic>> earlier = const []}) {
  return showModalBottomSheet<NewMinutes>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.sheet,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _NewMinutesSheet(earlier: minutesForFollowUp(earlier)),
  );
}

class _NewMinutesSheet extends StatefulWidget {
  const _NewMinutesSheet({required this.earlier});
  final List<Map<String, dynamic>> earlier;

  @override
  State<_NewMinutesSheet> createState() => _NewMinutesSheetState();
}

class _NewMinutesSheetState extends State<_NewMinutesSheet> {
  late final TextEditingController _name;
  DateTime _when = DateTime.now();
  MinutesTemplate _template = kMinutesTemplates.first;
  Map<String, dynamic>? _prev;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: 'Meeting — ${DateFormat('dd MMM').format(_when)}');
    // Like the website: the latest minutes are offered to continue from.
    if (widget.earlier.isNotEmpty) _pickPrevious(widget.earlier.first);
  }

  void _pickPrevious(Map<String, dynamic>? prev) {
    _prev = prev;
    if (prev == null) return;
    // the next meeting's date / time from the previous minutes, if they were filled in
    final next = nextMeetingOf(prev, _when);
    if (next != null) _when = next;
    _name.text = followUpName(strOf(prev['name']), _when);
    _template = kMinutesTemplates.firstWhere((t) => t.key == prev['template'], orElse: () => _template);
  }

  String _hint(Map<String, dynamic> prev) {
    final n = meetingCount(prev);
    return 'Attendees, meeting details, open action items and pending decisions are copied from “${strOf(prev['name'])}”. '
        'It ${n > 1 ? '(with its ${n - 1} earlier meeting${n > 2 ? 's' : ''}) ' : ''}is attached below the new meeting, '
        'so the series stays in one file of ${n + 1} meetings.';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _when, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d != null) setState(() => _when = DateTime(d.year, d.month, d.day, _when.hour, _when.minute));
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
    if (t != null) setState(() => _when = DateTime(_when.year, _when.month, _when.day, t.hour, t.minute));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        builder: (_, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            Text('Start a meeting', style: heading(20)),
            const SizedBox(height: 16),
            if (widget.earlier.isNotEmpty) ...[
              DropdownButtonFormField<String>(
                key: const ValueKey('continue-from'),
                initialValue: strOf(_prev?['id']),
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Continue from an earlier meeting?'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('No, start a new meeting series')),
                  for (final m in widget.earlier)
                    DropdownMenuItem(
                      value: strOf(m['id']),
                      child: Text(
                        [
                          strOf(m['name']),
                          if (minutesDateOf(m).isNotEmpty) minutesDateOf(m),
                          if (meetingCount(m) > 1) '${meetingCount(m)} meetings',
                        ].join(' · '),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (id) => setState(() => _pickPrevious(widget.earlier.where((m) => m['id'] == id).firstOrNull)),
              ),
              if (_prev != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                  child: Text(_hint(_prev!), style: TextStyle(color: AppColors.muted, fontSize: 13)),
                ),
              const SizedBox(height: 14),
            ],
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Meeting name'),
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.event_outlined),
                    label: Text(DateFormat.yMMMd().format(_when)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(onPressed: _pickTime, icon: const Icon(Icons.schedule), label: Text(DateFormat.jm().format(_when))),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              'Template',
              style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.deep),
            ),
            const SizedBox(height: 8),
            RadioGroup<MinutesTemplate>(
              groupValue: _template,
              onChanged: (v) => setState(() => _template = v ?? _template),
              child: Column(
                children: [
                  for (final t in kMinutesTemplates)
                    RadioListTile<MinutesTemplate>(
                      value: t,
                      contentPadding: EdgeInsets.zero,
                      title: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(t.desc),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                final name = _name.text.trim().isEmpty ? 'Meeting' : _name.text.trim();
                Navigator.of(context).pop(NewMinutes(name, _when, _template, _prev));
              },
              child: const Text('Start meeting'),
            ),
          ],
        ),
      ),
    );
  }
}
