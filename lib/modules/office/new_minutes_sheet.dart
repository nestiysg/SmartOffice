import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../office/minutes_templates.dart';

class NewMinutes {
  NewMinutes(this.name, this.when, this.template);
  final String name;
  final DateTime when;
  final MinutesTemplate template;
}

/// Name, date, time and template for new meeting minutes (the website's "New minutes" dialog).
Future<NewMinutes?> showNewMinutesSheet(BuildContext context) {
  return showModalBottomSheet<NewMinutes>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => const _NewMinutesSheet(),
  );
}

class _NewMinutesSheet extends StatefulWidget {
  const _NewMinutesSheet();

  @override
  State<_NewMinutesSheet> createState() => _NewMinutesSheetState();
}

class _NewMinutesSheetState extends State<_NewMinutesSheet> {
  late final TextEditingController _name;
  DateTime _when = DateTime.now();
  MinutesTemplate _template = kMinutesTemplates.first;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: 'Meeting — ${DateFormat('dd MMM').format(_when)}');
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
            Text('New meeting minutes', style: heading(20)),
            const SizedBox(height: 16),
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
            const Text(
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
                Navigator.of(context).pop(NewMinutes(name, _when, _template));
              },
              child: const Text('Create minutes'),
            ),
          ],
        ),
      ),
    );
  }
}
