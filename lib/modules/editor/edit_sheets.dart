import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../office/calc.dart';
import '../../office/page_layout.dart' show kBullets;

Future<T?> _sheet<T>(BuildContext context, Widget child) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.sheet,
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
  void Function(int line)? onInsertLine,
  void Function(int line, String text)? onPasteLines,
}) async {
  final draft = _LineDraft(startLine, textOf(startLine));
  await _sheet<void>(
    context,
    _LineEditor(
      lineCount: lineCount,
      draft: draft,
      textOf: textOf,
      onCommit: onCommit,
      onLineChanged: onLineChanged,
      onInsertLine: onInsertLine,
      onPasteLines: onPasteLines,
    ),
  );
  if (!draft.committed) onCommit(draft.line, draft.text);
}

class _LineEditor extends StatefulWidget {
  const _LineEditor({
    required this.lineCount,
    required this.draft,
    required this.textOf,
    required this.onCommit,
    required this.onLineChanged,
    this.onInsertLine,
    this.onPasteLines,
  });
  final int lineCount;
  final void Function(int)? onInsertLine;

  /// Text with several lines pasted in: the first stays on this line, the rest go below.
  final void Function(int line, String text)? onPasteLines;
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

  /// Several lines were pasted: the first goes on this line, the others below it.
  void _pasted(String v) {
    final cut = v.indexOf('\n');
    _ctrl.text = v.substring(0, cut);
    _commit();
    widget.onPasteLines!(_line, v.substring(cut + 1));
    Navigator.of(context).pop();
  }

  /// An empty line here: this line and the ones below move down (onto a new page if needed).
  void _insert() {
    _commit();
    widget.onInsertLine!(_line);
    setState(() {
      widget.draft.text = widget.textOf(_line);
      _ctrl.text = widget.draft.text;
    });
    widget.onLineChanged(_line);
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
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep),
              ),
              const Spacer(),
              if (widget.onInsertLine != null)
                IconButton(key: const ValueKey('insert-line'), tooltip: 'Add an empty line here', onPressed: _insert, icon: const Icon(Icons.playlist_add)),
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
            // several lines, so pasted text keeps its line breaks (the keyboard's key still goes to the next line)
            minLines: 1,
            maxLines: 3,
            keyboardType: TextInputType.text,
            decoration: const InputDecoration(hintText: 'Type on this line… long text flows onto the next lines'),
            onChanged: (v) {
              if (v.contains('\n') && widget.onPasteLines != null) return _pasted(v);
              widget.draft
                ..text = v
                ..committed = false;
            },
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
                  style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep),
                ),
                const Spacer(),
                if (canDelete)
                  IconButton(
                    tooltip: 'Delete',
                    onPressed: () => Navigator.of(ctx).pop(TextEditResult('', delete: true)),
                    icon: Icon(Icons.delete_outline, color: AppColors.danger),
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

Future<CellEditResult?> showCellEditor(
  BuildContext context, {
  required String label,
  required String initial,
  required bool canDeleteRow,
  List<String> suggestions = const [],
}) {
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
                      style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep),
                    ),
                  ),
                  PopupMenuButton<CellAction>(
                    tooltip: 'Table',
                    icon: const Icon(Icons.table_rows_outlined),
                    onSelected: done,
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: CellAction.addRow, child: Text('Add row below')),
                      if (canDeleteRow) const PopupMenuItem(value: CellAction.deleteRow, child: Text('Delete this row')),
                      PopupMenuItem(
                        value: CellAction.deleteTable,
                        child: Text('Delete table', style: TextStyle(color: AppColors.danger)),
                      ),
                    ],
                  ),
                  TextButton(onPressed: () => done(CellAction.next), child: const Text('Next')),
                  TextButton(onPressed: () => done(CellAction.save), child: const Text('Done')),
                ],
              ),
              if (suggestions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6, right: 8),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final n in suggestions)
                        ActionChip(avatar: const Icon(Icons.person_outline, size: 16), label: Text(n), onPressed: () => ctrl.text = n),
                    ],
                  ),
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
Future<ListEditResult?> showListEditor(BuildContext context, {required bool ordered, String? style, String initial = '', bool canDelete = false}) {
  return _sheet<ListEditResult>(context, _ListEditor(ordered: ordered, style: style, initial: initial, canDelete: canDelete));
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

  static const _numberLabels = {'decimal': '1.', 'paren': '1)', 'lower-alpha': 'a.', 'upper-alpha': 'A.', 'lower-roman': 'i.', 'upper-roman': 'I.'};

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
              Text(
                'List',
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep),
              ),
              const Spacer(),
              if (widget.canDelete)
                IconButton(
                  tooltip: 'Delete',
                  onPressed: () => Navigator.of(context).pop(ListEditResult(const [], ordered: _ordered, delete: true)),
                  icon: Icon(Icons.delete_outline, color: AppColors.danger),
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
                  label: Text(
                    e.value,
                    style: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w600),
                  ),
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
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink),
          ),
        ),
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
          FilledButton(onPressed: () => Navigator.of(context).pop((rows: _rows, cols: _cols, header: _header)), child: const Text('Insert table')),
        ],
      ),
    );
  }
}

/* ---------------- calculation boxes ---------------- */

class CalcEditResult {
  CalcEditResult(this.label, this.expr, {this.delete = false});
  final String label, expr;
  final bool delete;
}

/// A sum with a live answer; [measurements] are numbers on the page to tap in.
Future<CalcEditResult?> showCalcEditor(
  BuildContext context, {
  String label = '',
  String expr = '',
  List<({String label, String value})> measurements = const [],
  bool canDelete = false,
}) {
  return _sheet<CalcEditResult>(context, _CalcEditor(label: label, expr: expr, measurements: measurements, canDelete: canDelete));
}

class _CalcEditor extends StatefulWidget {
  const _CalcEditor({required this.label, required this.expr, required this.measurements, required this.canDelete});
  final String label, expr;
  final List<({String label, String value})> measurements;
  final bool canDelete;

  @override
  State<_CalcEditor> createState() => _CalcEditorState();
}

class _CalcEditorState extends State<_CalcEditor> {
  late final _label = TextEditingController(text: widget.label);
  late final _expr = TextEditingController(text: widget.expr);

  @override
  void dispose() {
    _label.dispose();
    _expr.dispose();
    super.dispose();
  }

  void _insert(String t) {
    final sel = _expr.selection;
    final text = _expr.text;
    final at = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final pad = RegExp(r'^[0-9.π√]').hasMatch(t) || t == '(' || t == ')' ? t : ' $t ';
    _expr.value = TextEditingValue(
      text: text.replaceRange(at, end, pad),
      selection: TextSelection.collapsed(offset: at + pad.length),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final v = evaluate(_expr.text);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.calculate_outlined, color: AppColors.primaryDeep),
              const SizedBox(width: 8),
              Text(
                'Calculation',
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep),
              ),
              const Spacer(),
              if (widget.canDelete)
                IconButton(
                  tooltip: 'Delete',
                  onPressed: () => Navigator.of(context).pop(CalcEditResult('', '', delete: true)),
                  icon: Icon(Icons.delete_outline, color: AppColors.danger),
                ),
              TextButton(
                onPressed: _expr.text.trim().isEmpty ? null : () => Navigator.of(context).pop(CalcEditResult(_label.text, _expr.text)),
                child: const Text('Save'),
              ),
            ],
          ),
          TextField(
            controller: _label,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Label (optional), e.g. Floor area', isDense: true),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('calc-expr'),
            controller: _expr,
            autofocus: widget.expr.isEmpty,
            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
            style: const TextStyle(fontSize: 20, fontFeatures: [FontFeature.tabularFigures()]),
            decoration: const InputDecoration(labelText: 'Sum', hintText: '4.2 × 3.5 + 2'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final op in ['+', '−', '×', '÷', '(', ')', '%', '^', '√', 'π'])
                SizedBox(
                  width: 46,
                  height: 40,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () => _insert(op),
                    child: Text(op, style: const TextStyle(fontSize: 18)),
                  ),
                ),
              SizedBox(
                width: 46,
                height: 40,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                  onPressed: () => setState(() => _expr.clear()),
                  child: const Text('C', style: TextStyle(fontSize: 16)),
                ),
              ),
            ],
          ),
          if (widget.measurements.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Measurements on this page', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final m in widget.measurements)
                  ActionChip(avatar: const Icon(Icons.straighten, size: 16), label: Text(m.label), onPressed: () => _insert(m.value)),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(14)),
            child: Text(
              _expr.text.trim().isEmpty ? '= ' : (v == null ? 'Check the sum' : '= ${formatNumber(v)}'),
              key: const ValueKey('calc-result'),
              style: heading(24, color: v == null && _expr.text.trim().isNotEmpty ? AppColors.danger : AppColors.deep),
            ),
          ),
        ],
      ),
    );
  }
}
