import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../office/minutes_form.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/fairy.dart';
import '../office/office_session.dart';
import '../office/save_status.dart';

/// Taking minutes one section at a time: details, attendees, agenda, notes,
/// decisions, actions… Answers go into the same tables as the minutes pages,
/// so the PDF still looks like the template.
class MeetingWizardPage extends StatefulWidget {
  const MeetingWizardPage({super.key, required this.session, required this.itemId});

  final OfficeSession session;
  final String itemId;

  @override
  State<MeetingWizardPage> createState() => _MeetingWizardPageState();
}

class _MeetingWizardPageState extends State<MeetingWizardPage> {
  late MinutesForm _form;
  int _step = 0;
  Timer? _debounce;
  bool _dirty = false;

  OfficeSession get session => widget.session;

  @override
  void initState() {
    super.initState();
    _form = MinutesForm.read(session.itemById(widget.itemId)!);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  /// Something was typed: save a moment later.
  void _edited() {
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 1500), _commit);
  }

  void _commit() {
    _debounce?.cancel();
    if (!_dirty) return;
    // "Load latest" may have swapped the Office for another version.
    if (!identical(session.itemById(widget.itemId), _form.item)) return;
    _dirty = false;
    _form.apply();
    session.changed(item: _form.item);
  }

  void _go(int step) {
    _commit();
    FocusScope.of(context).unfocus();
    setState(() => _step = step.clamp(0, _form.sections.length - 1));
  }

  void _finish() {
    _commit();
    Get.back();
    showMessage('Minutes saved. Share them as a PDF from the menu.');
  }

  @override
  Widget build(BuildContext context) {
    final sections = _form.sections;
    final last = _step == sections.length - 1;
    final sec = sections.isEmpty ? null : sections[_step];
    return PopScope(
      onPopInvokedWithResult: (didPop, _) => _commit(),
      child: Scaffold(
        appBar: AppBar(title: const Text('Take minutes'), actions: [SaveStatus(session: session)]),
        body: FairyBackdrop(
          sparkles: false,
          child: sec == null
              ? const Center(
                  child: NestiyMessage(
                    pose: NestiyPose.oops,
                    title: 'Nothing to fill in',
                    message: 'These minutes have no tables or notes boxes. Type on the pages instead.',
                  ),
                )
              : Column(
                  children: [
                    _StepStrip(sections: sections, step: _step, onTap: _go),
                    Expanded(
                      child: ListView(
                        key: ValueKey('step-$_step'),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        children: [
                          Text('Step ${_step + 1} of ${sections.length}', style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Text(sec.title, style: heading(26, weight: FontWeight.w900)),
                          const SizedBox(height: 10),
                          if (_step == 0) ...[
                            GlassCard(
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                              child: TextFormField(
                                initialValue: _form.name,
                                decoration: const InputDecoration(labelText: 'Meeting title'),
                                textCapitalization: TextCapitalization.sentences,
                                onChanged: (v) {
                                  if (v.trim().isNotEmpty) _form.setName(v.trim());
                                  _edited();
                                },
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          for (final h in sec.hints)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(h, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                            ),
                          for (final p in sec.parts) ...[
                            switch (p) {
                              FieldsPart() => _FieldsCard(part: p, onChanged: _edited),
                              RowsPart() => _RowsCard(part: p, title: sec.title, onChanged: () => setState(_edited)),
                              NotesPart() => _NotesCard(part: p, agenda: _agendaItems(), onChanged: _edited),
                            },
                            const SizedBox(height: 12),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
        ),
        bottomNavigationBar: sec == null
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: Row(
                    children: [
                      if (_step > 0)
                        Expanded(
                          child: OutlinedButton.icon(onPressed: () => _go(_step - 1), icon: const Icon(Icons.arrow_back), label: const Text('Back')),
                        ),
                      if (_step > 0) const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: last ? _finish : () => _go(_step + 1),
                          icon: Icon(last ? Icons.check : Icons.arrow_forward),
                          label: Text(last ? 'Finish' : 'Next: ${sections[_step + 1].title}', overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  /// Agenda items typed so far, offered as headings in the notes.
  List<String> _agendaItems() {
    for (final s in _form.sections) {
      for (final p in s.parts) {
        if (p is RowsPart) {
          final c = p.columns.indexWhere((n) => n.toLowerCase() == 'agenda item');
          if (c >= 0) return [for (final r in p.rows) r[c].trim()].where((t) => t.isNotEmpty).toList();
        }
      }
    }
    return const [];
  }
}

/* ---------------- step strip ---------------- */

class _StepStrip extends StatelessWidget {
  const _StepStrip({required this.sections, required this.step, required this.onTap});
  final List<MinutesSection> sections;
  final int step;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        LinearProgressIndicator(
          value: (step + 1) / sections.length,
          minHeight: 4,
          backgroundColor: AppColors.soft,
          color: AppColors.primary,
        ),
        SizedBox(
          height: 52,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            itemCount: sections.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (_, i) => ChoiceChip(
              label: Text('${i + 1}. ${sections[i].title}'),
              selected: i == step,
              onSelected: (_) => onTap(i),
              visualDensity: VisualDensity.compact,
            ),
          ),
        ),
      ],
    );
  }
}

/* ---------------- answers ---------------- */

final _dateFmt = DateFormat('EEE, d MMMM y');

DateTime? _parseDate(String s) {
  for (final f in [_dateFmt, DateFormat('d MMMM y'), DateFormat.yMMMd(), DateFormat('yyyy-MM-dd')]) {
    try {
      return f.parseLoose(s);
    } catch (_) {}
  }
  return null;
}

/// One answer: text, a date or time picker, or choice chips.
class AnswerField extends StatefulWidget {
  const AnswerField({super.key, required this.label, required this.value, required this.onChanged, this.autofocus = false});
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final bool autofocus;

  @override
  State<AnswerField> createState() => _AnswerFieldState();
}

class _AnswerFieldState extends State<AnswerField> {
  late final _ctrl = TextEditingController(text: widget.value);
  late final _spec = specFor(widget.label);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _set(String v) {
    setState(() => _ctrl.text = v);
    widget.onChanged(v);
  }

  Future<void> _pick() async {
    if (_spec.kind == AnswerKind.date) {
      final d = await showDatePicker(
        context: context,
        initialDate: _parseDate(_ctrl.text) ?? DateTime.now(),
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
      if (d != null) _set(_dateFmt.format(d));
    } else {
      final t = await showTimePicker(context: context, initialTime: TimeOfDay.now());
      if (t != null) _set(DateFormat.jm().format(DateTime(2000, 1, 1, t.hour, t.minute)));
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (_spec.kind) {
      case AnswerKind.choice:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.label, style: const TextStyle(color: AppColors.muted, fontSize: 13, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final c in _spec.choices)
                    ChoiceChip(label: Text(c), selected: _ctrl.text == c, onSelected: (on) => _set(on ? c : '')),
                ],
              ),
            ],
          ),
        );
      case AnswerKind.date || AnswerKind.time:
        return TextField(
          controller: _ctrl,
          readOnly: true,
          onTap: _pick,
          decoration: InputDecoration(
            labelText: widget.label,
            suffixIcon: _ctrl.text.isEmpty
                ? Icon(_spec.kind == AnswerKind.date ? Icons.event_outlined : Icons.schedule)
                : IconButton(icon: const Icon(Icons.close), onPressed: () => _set('')),
          ),
        );
      case AnswerKind.text:
        return TextField(
          controller: _ctrl,
          autofocus: widget.autofocus,
          textCapitalization: TextCapitalization.sentences,
          minLines: 1,
          maxLines: 4,
          decoration: InputDecoration(labelText: widget.label),
          onChanged: widget.onChanged,
        );
    }
  }
}

class _FieldsCard extends StatelessWidget {
  const _FieldsCard({required this.part, required this.onChanged});
  final FieldsPart part;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      child: Column(
        children: [
          for (var i = 0; i < part.fields.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: AnswerField(
                label: part.fields[i].label,
                value: part.valueOf(i),
                onChanged: (v) {
                  part.setValue(i, v);
                  onChanged();
                },
              ),
            ),
        ],
      ),
    );
  }
}

/* ---------------- tables as a list of rows ---------------- */

String _addLabel(RowsPart p) {
  final first = p.columns[p.inputCols.first].toLowerCase();
  if (first == 'name') return 'Add person';
  return 'Add $first';
}

class _RowsCard extends StatelessWidget {
  const _RowsCard({required this.part, required this.title, required this.onChanged});
  final RowsPart part;
  final String title;
  final VoidCallback onChanged;

  Future<void> _edit(BuildContext context, int? index) async {
    final row = index == null ? List<String>.filled(part.columns.length, '', growable: true) : List<String>.from(part.rows[index]);
    final res = await showModalBottomSheet<_RowAction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => _RowSheet(part: part, row: row, isNew: index == null, title: index == null ? _addLabel(part) : 'Edit'),
    );
    if (res == null) return;
    final empty = part.inputCols.every((c) => row[c].trim().isEmpty);
    if (res == _RowAction.delete) {
      if (index != null) part.rows.removeAt(index);
    } else if (!empty) {
      if (index == null) {
        part.rows.add(row);
      } else {
        part.rows[index] = row;
      }
    }
    onChanged();
    if (res == _RowAction.saveAndAdd && context.mounted) await _edit(context, null);
  }

  @override
  Widget build(BuildContext context) {
    final cols = part.inputCols;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (part.rows.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: NestiyBubble(text: 'Nothing here yet. Tap “${_addLabel(part)}” to add the first one.', pose: NestiyPose.idea),
          ),
        for (var i = 0; i < part.rows.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GlassCard(
              padding: EdgeInsets.zero,
              onTap: () => _edit(context, i),
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                leading: part.numberCol >= 0
                    ? CircleAvatar(
                        radius: 15,
                        backgroundColor: AppColors.soft,
                        child: Text('${i + 1}', style: heading(14)),
                      )
                    : null,
                title: Text(
                  part.rows[i][cols.first].isEmpty ? '—' : part.rows[i][cols.first],
                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep),
                ),
                subtitle: cols.length > 1
                    ? Text(
                        [
                          for (final c in cols.skip(1))
                            if (part.rows[i][c].trim().isNotEmpty) '${part.columns[c]}: ${part.rows[i][c]}',
                        ].join('\n'),
                      )
                    : null,
                trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
              ),
            ),
          ),
        OutlinedButton.icon(onPressed: () => _edit(context, null), icon: const Icon(Icons.add), label: Text(_addLabel(part))),
      ],
    );
  }
}

enum _RowAction { save, saveAndAdd, delete }

class _RowSheet extends StatelessWidget {
  const _RowSheet({required this.part, required this.row, required this.isNew, required this.title});
  final RowsPart part;
  final List<String> row;
  final bool isNew;
  final String title;

  @override
  Widget build(BuildContext context) {
    final cols = part.inputCols;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: heading(19))),
                if (!isNew)
                  IconButton(
                    tooltip: 'Delete',
                    onPressed: () => Navigator.of(context).pop(_RowAction.delete),
                    icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                  ),
              ],
            ),
            for (var k = 0; k < cols.length; k++)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: AnswerField(label: part.columns[cols[k]], value: row[cols[k]], autofocus: k == 0, onChanged: (v) => row[cols[k]] = v),
              ),
            const SizedBox(height: 18),
            Row(
              children: [
                if (isNew) ...[
                  Expanded(
                    child: OutlinedButton(onPressed: () => Navigator.of(context).pop(_RowAction.saveAndAdd), child: const Text('Add another')),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: FilledButton(onPressed: () => Navigator.of(context).pop(_RowAction.save), child: const Text('Save')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/* ---------------- notes ---------------- */

class _NotesCard extends StatefulWidget {
  const _NotesCard({required this.part, required this.agenda, required this.onChanged});
  final NotesPart part;
  final List<String> agenda;
  final VoidCallback onChanged;

  @override
  State<_NotesCard> createState() => _NotesCardState();
}

class _NotesCardState extends State<_NotesCard> {
  late final _ctrl = TextEditingController(text: widget.part.text);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _insert(String heading) {
    final t = _ctrl.text;
    final add = '${t.isEmpty || t.endsWith('\n') ? '' : '\n'}$heading: ';
    _ctrl.text = t + add;
    _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
    widget.part.setText(_ctrl.text);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.agenda.isNotEmpty) ...[
            const Text('Start a note on an agenda item', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [for (final a in widget.agenda) ActionChip(label: Text(a), onPressed: () => _insert(a))],
            ),
            const SizedBox(height: 8),
          ],
          TextField(
            controller: _ctrl,
            minLines: 6,
            maxLines: 18,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Type the notes here…', alignLabelWithHint: true),
            onChanged: (v) {
              widget.part.setText(v);
              widget.onChanged();
            },
          ),
        ],
      ),
    );
  }
}
