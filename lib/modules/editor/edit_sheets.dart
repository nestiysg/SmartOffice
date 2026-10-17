import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../office/page_layout.dart' show kBullets;

Future<T?> _sheet<T>(BuildContext context, Widget child) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    barrierColor: Colors.black12,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: child,
    ),
  );
}

/* ---------------- typed lines ---------------- */

class _LineDraft {
  _LineDraft(this.line, this.text);
  int line;
  String text;
  bool committed = true;
}

/// Types on the page's lines one at a time, like the website: "Next line" (or
/// the keyboard's Enter) saves the line and moves to the one below. Closing the
/// sheet in any way saves the line being typed.
Future<void> showLineEditor(
  BuildContext context, {
  required int lineCount,
  required int startLine,
  required String Function(int line) textOf,
  required void Function(int line, String text) onCommit,
  required void Function(int line) onLineChanged,
}) async {
  final draft = _LineDraft(startLine, textOf(startLine));
  await _sheet<void>(context, _LineEditor(lineCount: lineCount, draft: draft, textOf: textOf, onCommit: onCommit, onLineChanged: onLineChanged));
  if (!draft.committed) onCommit(draft.line, draft.text);
}

class _LineEditor extends StatefulWidget {
  const _LineEditor({required this.lineCount, required this.draft, required this.textOf, required this.onCommit, required this.onLineChanged});
  final int lineCount;
  final _LineDraft draft;
  final String Function(int) textOf;
  final void Function(int, String) onCommit;
  final void Function(int) onLineChanged;

  @override
  State<_LineEditor> createState() => _LineEditorState();
}

class _LineEditorState extends State<_LineEditor> {
  late final _ctrl = TextEditingController(text: widget.draft.text);
  final _focus = FocusNode();

  int get _line => widget.draft.line;

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    widget.onCommit(_line, _ctrl.text);
    widget.draft.committed = true;
  }

  void _go(int to) {
    _commit();
    if (to < 0 || to >= widget.lineCount) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      widget.draft
        ..line = to
        ..text = widget.textOf(to);
      _ctrl.text = widget.draft.text;
      _ctrl.selection = TextSelection.collapsed(offset: _ctrl.text.length);
    });
    widget.onLineChanged(to);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Line ${_line + 1}',
                style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep),
              ),
              const Spacer(),
              IconButton(tooltip: 'Line above', onPressed: _line > 0 ? () => _go(_line - 1) : null, icon: const Icon(Icons.keyboard_arrow_up)),
              IconButton(
                tooltip: 'Line below',
                onPressed: _line < widget.lineCount - 1 ? () => _go(_line + 1) : null,
                icon: const Icon(Icons.keyboard_arrow_down),
              ),
              TextButton(
                onPressed: () {
                  _commit();
                  Navigator.of(context).pop();
                },
                child: const Text('Done'),
              ),
            ],
          ),
          TextField(
            controller: _ctrl,
            focusNode: _focus,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(hintText: 'Type on this line… long text flows onto the next lines'),
            onChanged: (v) => widget.draft
              ..text = v
              ..committed = false,
            onSubmitted: (_) => _go(_line + 1),
          ),
        ],
      ),
    );
  }
}

/* ---------------- text boxes ---------------- */

class TextEditResult {
  TextEditResult(this.text, {this.delete = false});
  final String text;
  final bool delete;
}

Future<TextEditResult?> showTextEditor(BuildContext context, {required String title, required String initial, bool canDelete = true}) {
  final ctrl = TextEditingController(text: initial);
  return _sheet<TextEditResult>(
    context,
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Builder(
            builder: (ctx) => Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep),
                ),
                const Spacer(),
                if (canDelete)
                  IconButton(
                    tooltip: 'Delete',
                    onPressed: () => Navigator.of(ctx).pop(TextEditResult('', delete: true)),
                    icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                  ),
                TextButton(onPressed: () => Navigator.of(ctx).pop(TextEditResult(ctrl.text)), child: const Text('Save')),
              ],
            ),
          ),
          TextField(
            controller: ctrl,
            autofocus: true,
            minLines: 3,
            maxLines: 10,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
          ),
        ],
      ),
    ),
  );
}

/* ---------------- table cells ---------------- */

enum CellAction { save, next, addRow, deleteRow, deleteTable }

class CellEditResult {
  CellEditResult(this.action, this.text);
  final CellAction action;
  final String text;
}

Future<CellEditResult?> showCellEditor(BuildContext context, {required String label, required String initial, required bool canDeleteRow}) {
  final ctrl = TextEditingController(text: initial);
  return _sheet<CellEditResult>(
    context,
    Builder(
      builder: (ctx) {
        void done(CellAction a) => Navigator.of(ctx).pop(CellEditResult(a, ctrl.text));
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep),
                    ),
                  ),
                  PopupMenuButton<CellAction>(
                    tooltip: 'Table',
                    icon: const Icon(Icons.table_rows_outlined),
                    onSelected: done,
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: CellAction.addRow, child: Text('Add row below')),
                      if (canDeleteRow) const PopupMenuItem(value: CellAction.deleteRow, child: Text('Delete this row')),
                      const PopupMenuItem(
                        value: CellAction.deleteTable,
                        child: Text('Delete table', style: TextStyle(color: AppColors.danger)),
                      ),
                    ],
                  ),
                  TextButton(onPressed: () => done(CellAction.next), child: const Text('Next')),
                  TextButton(onPressed: () => done(CellAction.save), child: const Text('Done')),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextField(
                  controller: ctrl,
                  autofocus: true,
                  minLines: 1,
                  maxLines: 6,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/* ---------------- lists ---------------- */

class ListEditResult {
  ListEditResult(this.items, {required this.ordered, this.style, this.delete = false});
  final List<String> items;
  final bool ordered;

  /// `listStyle` to save; null keeps the website's default ("•" or "1.").
  final String? style;
  final bool delete;
}

/// A bullet or numbered list: pick the marker, type one item per line.
Future<ListEditResult?> showListEditor(
  BuildContext context, {
  required bool ordered,
  String? style,
  String initial = '',
  bool canDelete = false,
}) {
  return _sheet<ListEditResult>(
    context,
    _ListEditor(ordered: ordered, style: style, initial: initial, canDelete: canDelete),
  );
}

class _ListEditor extends StatefulWidget {
  const _ListEditor({required this.ordered, required this.style, required this.initial, required this.canDelete});
  final bool ordered;
  final String? style;
  final String initial;
  final bool canDelete;

  @override
  State<_ListEditor> createState() => _ListEditorState();
}

class _ListEditorState extends State<_ListEditor> {
  late final _ctrl = TextEditingController(text: widget.initial);
  late bool _ordered = widget.ordered;
  late String _style = widget.style ?? (widget.ordered ? 'decimal' : 'disc');

  static const _numberLabels = {
    'decimal': '1.',
    'paren': '1)',
    'lower-alpha': 'a.',
    'upper-alpha': 'A.',
    'lower-roman': 'i.',
    'upper-roman': 'I.',
  };

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save() {
    final items = _ctrl.text.split('\n').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    final isDefault = _style == (_ordered ? 'decimal' : 'disc');
    Navigator.of(context).pop(ListEditResult(items, ordered: _ordered, style: isDefault ? null : _style));
  }

  @override
  Widget build(BuildContext context) {
    final styles = _ordered ? _numberLabels : kBullets;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text(
                'List',
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep),
              ),
              const Spacer(),
              if (widget.canDelete)
                IconButton(
                  tooltip: 'Delete',
                  onPressed: () => Navigator.of(context).pop(ListEditResult(const [], ordered: _ordered, delete: true)),
                  icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                ),
              TextButton(onPressed: _save, child: const Text('Save')),
            ],
          ),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, icon: Icon(Icons.format_list_bulleted), label: Text('Bullets')),
              ButtonSegment(value: true, icon: Icon(Icons.format_list_numbered), label: Text('Numbers')),
            ],
            selected: {_ordered},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() {
              _ordered = s.first;
              _style = _ordered ? 'decimal' : 'disc';
            }),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final e in styles.entries)
                ChoiceChip(
                  label: Text(e.value, style: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w600)),
                  selected: _style == e.key,
                  onSelected: (_) => setState(() => _style = e.key),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('list-items'),
            controller: _ctrl,
            autofocus: true,
            minLines: 4,
            maxLines: 10,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'One item per line'),
          ),
        ],
      ),
    );
  }
}

/* ---------------- tables ---------------- */

/// Rows, columns and whether the first row is a heading row.
Future<({int rows, int cols, bool header})?> showTablePicker(BuildContext context) {
  return _sheet<({int rows, int cols, bool header})>(context, const _TablePicker());
}

class _TablePicker extends StatefulWidget {
  const _TablePicker();

  @override
  State<_TablePicker> createState() => _TablePickerState();
}

class _TablePickerState extends State<_TablePicker> {
  int _rows = 4, _cols = 3;
  bool _header = true;

  Widget _stepper(String label, int value, int min, int max, ValueChanged<int> set) {
    return Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink))),
        IconButton.outlined(onPressed: value > min ? () => set(value - 1) : null, icon: const Icon(Icons.remove)),
        SizedBox(
          width: 44,
          child: Text('$value', textAlign: TextAlign.center, style: heading(18)),
        ),
        IconButton.outlined(onPressed: value < max ? () => set(value + 1) : null, icon: const Icon(Icons.add)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Insert table', style: heading(19)),
          const SizedBox(height: 12),
          _stepper('Rows', _rows, 1, 30, (v) => setState(() => _rows = v)),
          const SizedBox(height: 8),
          _stepper('Columns', _cols, 1, 8, (v) => setState(() => _cols = v)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('First row is a heading'),
            value: _header,
            onChanged: (v) => setState(() => _header = v),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () => Navigator.of(context).pop((rows: _rows, cols: _cols, header: _header)),
            child: const Text('Insert table'),
          ),
        ],
      ),
    );
  }
}
