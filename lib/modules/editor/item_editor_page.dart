import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/theme.dart';
import '../../office/calc.dart';
import '../../office/drawing.dart';
import '../../office/office_doc.dart';
import '../../office/page_edits.dart';
import '../../office/page_layout.dart';
import '../../office/page_painter.dart';
import '../../office/photo_cache.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/limit_notice.dart';
import '../../widgets/fairy.dart';
import '../../widgets/guest_banner.dart';
import '../../widgets/report_ai.dart';
import '../../office/minutes_form.dart' show AnswerKind, specFor;
import '../../office/minutes_share.dart';
import '../minutes/ask_nestiy_sheet.dart';
import '../minutes/meeting_wizard_page.dart';
import '../minutes/share_minutes_page.dart';
import '../../record/nestiy_record_page.dart';
import '../office/office_session.dart';
import '../office/save_status.dart';
import 'draw_toolbar.dart';
import 'edit_sheets.dart';
import 'pdf_export.dart';

const double _pagePad = 12;
const double _headerH = 36;
const _tappable = {'text', 'list', 'table', 'image'};

/// Opens a note, design or meeting minutes: pages as on the website, zoomable,
/// with tap-to-type on lines, text boxes and table cells, drawing tools (pen,
/// highlighter, eraser, shapes), lists, tables, photos and pages.
class ItemEditorPage extends StatefulWidget {
  const ItemEditorPage({super.key, required this.session, required this.itemId, this.startMinutes = false});

  final OfficeSession session;
  final String itemId;

  /// Opens "Take minutes" straight away (new meeting minutes).
  final bool startMinutes;

  @override
  State<ItemEditorPage> createState() => _ItemEditorPageState();
}

/// The stroke or shape being drawn, painted on top of its page until the finger lifts.
class _LiveLayer extends ChangeNotifier {
  int page = -1;
  Map<String, dynamic>? obj;
  Offset? cursor; // eraser ring, page units
  double cursorR = 0;

  void tick() => notifyListeners();

  void clear() {
    page = -1;
    obj = null;
    cursor = null;
    notifyListeners();
  }
}

/// One step that can be undone and redone.
class _Op {
  _Op(this.undo, this.redo);
  final VoidCallback undo, redo;
}

class _ItemEditorPageState extends State<ItemEditorPage> {
  final _zoom = TransformationController();
  int _active = 0;
  ({int page, Rect rect})? _highlight;

  /// "Select lines": the lines picked on one page (tap one, then another for all in between).
  bool _selecting = false;
  ({int page, int anchor, int from, int to})? _sel;
  Size _viewport = Size.zero;

  final _tools = DrawSettings();
  final _live = _LiveLayer();
  int _localRev = 0; // repaints pages changed without a save (while erasing)

  // Pointers on the screen while a drawing tool is on: one finger draws, two scroll and zoom.
  final Map<int, Offset> _pointers = {};
  int? _drawPointer;
  Offset _drawStart = Offset.zero, _lastPoint = Offset.zero;
  final List<(int, Map<String, dynamic>)> _erased = [];
  Map<String, dynamic>? _erasePage;

  final List<_Op> _undo = [], _redo = [];

  /// Area being measured: corners tapped so far, on page [_areaPage].
  final List<Offset> _areaPts = [];
  int _areaPage = -1;

  /// A photo or drawing picked up to move (and resize), with where it was.
  ({int page, Map<String, dynamic> obj})? _selected;
  Map<String, dynamic>? _dragFrom;

  OfficeSession get session => widget.session;
  Map<String, dynamic>? get item => session.itemById(widget.itemId);
  String get kind => strOf(item?['kind']);
  bool get _drawing => _tools.tool != EditorTool.type;

  @override
  void initState() {
    super.initState();
    final it = item;
    if (it != null) PhotoCache.instance.loadAll(itemPages(it)).then((_) => mounted ? setState(() {}) : null);
    if (widget.startMinutes) WidgetsBinding.instance.addPostFrameCallback((_) => _takeMinutes());
  }

  @override
  void dispose() {
    _zoom.dispose();
    _live.dispose();
    super.dispose();
  }

  void _changed() {
    session.changed(item: item);
    setState(() {});
  }

  void _record(_Op op) {
    _undo.add(op);
    if (_undo.length > 60) _undo.removeAt(0);
    _redo.clear();
  }

  void _doUndo() {
    if (_undo.isEmpty) return;
    final op = _undo.removeLast()..undo();
    _redo.add(op);
    _changed();
  }

  void _doRedo() {
    if (_redo.isEmpty) return;
    final op = _redo.removeLast()..redo();
    _undo.add(op);
    _changed();
  }

  /// Undo for objects just added to [page].
  void _recordAdd(Map<String, dynamic> page, List<Map<String, dynamic>> objs) {
    _record(
      _Op(() {
        for (final o in objs) {
          (page['objects'] as List).remove(o);
        }
      }, () => (page['objects'] as List).addAll(objs)),
    );
  }

  double get _pageW => math.max(200, _viewport.width - _pagePad * 2);
  double get _pageH => _pageW * kPageH / kPageW;
  double get _blockH => _headerH + _pageH + _pagePad;
  double get _zoomScale => _zoom.value.getMaxScaleOnAxis();
  double get _contentH => _blockH * itemPages(item!).length + _pagePad;

  void _setView(double z, double tx, double ty) {
    final minX = math.min(0.0, _viewport.width - _viewport.width * z);
    final minY = math.min(0.0, _viewport.height - _contentH * z);
    _zoom.value = Matrix4.diagonal3Values(z, z, 1)..setTranslationRaw(tx.clamp(minX, 0.0).toDouble(), ty.clamp(minY, 0.0).toDouble(), 0);
  }

  /// Scrolls so [rect] (page units) on page [pi] sits near the top of the screen.
  void _reveal(int pi, Rect rect) {
    final z = _zoomScale;
    final s = _pageW / kPageW;
    final cy = _pagePad + pi * _blockH + _headerH + rect.top * s;
    _setView(z, _zoom.value.getTranslation().x, 90 - cy * z);
  }

  /* ---------------- taps (typing mode) ---------------- */

  void _onTap(int pi, Offset pos) {
    final it = item;
    if (it == null) return;
    if (_selecting) {
      _selectAt(pi, pos);
      return;
    }
    setState(() => _active = pi);
    final page = itemPages(it)[pi];
    // Drawings don't get in the way of typing; long-press or the eraser removes them.
    final hit = hitTest(pageObjects(page), pos, tolerance: 10 / math.max(0.2, _pageW / kPageW * _zoomScale), filter: (o) => _tappable.contains(o['type']));
    if (hit != null) {
      switch (hit['type']) {
        case 'text' when hit['calc'] is Map:
          _editCalc(pi, hit);
        case 'text':
          _editText(pi, hit);
        case 'list':
          _editList(pi, hit);
        case 'table':
          final cell = cellAt(hit, pos);
          if (cell != null) _editCell(pi, hit, cell.$1, cell.$2);
        case 'image':
          setState(() => _selected = (page: pi, obj: hit));
          return;
      }
      setState(() => _selected = null);
      return;
    }
    if (_selected != null) {
      setState(() => _selected = null); // a tap beside the photo puts it down
      return;
    }
    final g = LineGeom.of(kind);
    if (pos.dy >= g.ys.first - g.gap && pos.dy <= g.ys.last + 4 && pos.dx >= 30 && pos.dx <= kPageW - 20) {
      _editLine(pi, g.indexAt(pos.dy));
    }
  }

  void _onLongPress(int pi, Offset pos) {
    final it = item;
    if (it == null) return;
    setState(() => _active = pi);
    final hit = hitTest(pageObjects(itemPages(it)[pi]), pos, tolerance: 12 / math.max(0.2, _pageW / kPageW * _zoomScale));
    if (hit != null) {
      _objectMenu(pi, hit);
      return;
    }
    // In a note, a long press on a line selects it; keep the finger down and drag to select more.
    final idx = _lineAt(pos);
    if (kind != 'note' || idx == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selecting = true;
      _sel = (page: pi, anchor: idx, from: idx, to: idx);
      _showSelection();
    });
  }

  void _onLongPressMove(int pi, Offset pos) {
    final s = _sel;
    final idx = _lineAt(pos);
    if (!_selecting || s == null || s.page != pi || idx == null) return;
    final from = math.min(s.anchor, idx), to = math.max(s.anchor, idx);
    if (from == s.from && to == s.to) return;
    setState(() {
      _sel = (page: pi, anchor: s.anchor, from: from, to: to);
      _showSelection();
    });
  }

  /// The ruled line at [pos], or null outside the lines.
  int? _lineAt(Offset pos) {
    final g = LineGeom.of(kind);
    if (pos.dy < g.ys.first - g.gap || pos.dy > g.ys.last + 4) return null;
    return g.indexAt(pos.dy);
  }

  Rect _lineRect(int idx) {
    final g = LineGeom.of(kind);
    return Rect.fromLTRB(g.x0 - 6, g.ys[idx] - g.gap + 2, g.x1, g.ys[idx]);
  }

  /// Picks lines in "Select lines": the first tap starts, the next one selects everything
  /// in between (on the same page); a tap on another page starts again there.
  void _selectAt(int pi, Offset pos) {
    final g = LineGeom.of(kind);
    if (pos.dy < g.ys.first - g.gap || pos.dy > g.ys.last + 4) return;
    final idx = g.indexAt(pos.dy);
    final s = _sel;
    setState(() {
      if (s == null || s.page != pi || s.from != s.to) {
        _sel = (page: pi, anchor: idx, from: idx, to: idx);
      } else {
        _sel = (page: pi, anchor: s.anchor, from: math.min(s.anchor, idx), to: math.max(s.anchor, idx));
      }
      _showSelection();
    });
  }

  void _showSelection() {
    final s = _sel;
    _highlight = s == null ? null : (page: s.page, rect: _lineRect(s.from).expandToInclude(_lineRect(s.to)));
  }

  void _startSelecting() {
    setState(() {
      _selecting = true;
      _sel = null;
      _highlight = null;
      _tools.select(EditorTool.type);
    });
    showMessage('Tap a line, then tap another to select all the lines in between. Or touch and hold a line, then drag.');
  }

  void _stopSelecting() => setState(() {
    _selecting = false;
    _sel = null;
    _highlight = null;
  });

  /// Makes a change to several lines undoable. Older steps are dropped: they may point at
  /// lines that moved.
  void _undoableLines(VoidCallback change) {
    final it = item!;
    final before = jsonEncode(it['pages']);
    change();
    final after = it['pages'];
    void clearSel() {
      _sel = null;
      _highlight = null;
    }

    _undo
      ..clear()
      ..add(
        _Op(
          () {
            it['pages'] = jsonDecode(before);
            clearSel();
          },
          () {
            it['pages'] = after;
            clearSel();
          },
        ),
      );
    _redo.clear();
  }

  void _select(int pi, int from, int to) {
    final count = LineGeom.of(kind).ys.length;
    from = from.clamp(0, count - 1);
    to = to.clamp(from, count - 1);
    setState(() {
      _sel = (page: pi, anchor: from, from: from, to: to);
      _showSelection();
    });
  }

  Future<void> _selectionAction(String action) async {
    final s = _sel;
    if (s == null && action != 'all' && action != 'paste') return;
    final page = itemPages(item!)[s?.page ?? _active];
    final n = s == null ? 0 : s.to - s.from + 1;
    final lines = '$n line${n == 1 ? '' : 's'}';
    switch (action) {
      case 'all':
        final w = writtenRange(itemPages(item!)[s?.page ?? _active]);
        if (w == null) return showMessage('Nothing is written on the lines of this page yet.');
        _select(s?.page ?? _active, w.from, w.to);
      case 'copy':
        await Clipboard.setData(ClipboardData(text: linesText(page, s!.from, s.to)));
        showMessage('Copied $lines.');
      case 'cut':
        await Clipboard.setData(ClipboardData(text: linesText(page, s!.from, s.to)));
        _undoableLines(() => deleteLineBlock(page, kind, s.from, s.to));
        _select(s.page, s.from, s.from);
        _changed();
        showMessage('Cut $lines. Select a line and tap Paste to put them there.');
      case 'paste':
        final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
        if (text.trim().isEmpty) return showMessage('Nothing to paste. Copy some text first.');
        final pi = s?.page ?? _active;
        final at = s?.from ?? (writtenRange(page)?.to ?? -1) + 1;
        late ({int page, int from, int endPage, int to}) done;
        _undoableLines(() {
          // selected empty lines are filled; otherwise the text goes in above the selection
          if (s != null && linesText(page, s.from, s.to).trim().isEmpty) deleteLineBlock(page, kind, s.from, s.to);
          done = pasteLines(item!, kind, pi, at, text);
        });
        if (done.endPage == pi) {
          _select(pi, done.from, done.to);
        } else {
          setState(() {
            _sel = null;
            _highlight = null;
          });
        }
        _changed();
      case 'bullets' || 'numbers':
        var to = s!.to;
        _undoableLines(() => to = setLinesList(item!, kind, s.page, s.from, s.to, numbered: action == 'numbers'));
        _select(s.page, s.from, to);
        _changed();
      case 'up' || 'down':
        final d = action == 'up' ? -1 : 1;
        var moved = false;
        _undoableLines(() => moved = moveLineBlock(page, kind, s!.from, s.to, d));
        if (!moved) return;
        setState(() {
          _sel = (page: s!.page, anchor: s.anchor + d, from: s.from + d, to: s.to + d);
          _showSelection();
        });
        _changed();
      case 'delete':
        _undoableLines(() => deleteLineBlock(page, kind, s!.from, s.to));
        setState(() {
          _sel = null;
          _highlight = null;
        });
        _changed();
        showMessage('Deleted $lines. Tap Undo to bring them back.');
    }
  }

  Future<void> _editLine(int pi, int idx) async {
    final g = LineGeom.of(kind);
    final page = itemPages(item!)[pi];
    void show(int i) {
      setState(() => _highlight = (page: pi, rect: _lineRect(i)));
      _reveal(pi, _lineRect(i));
    }

    show(idx);
    await showLineEditor(
      context,
      lineCount: g.ys.length,
      textOf: (i) {
        final ln = pageLines(page)['$i'];
        return ln is Map ? strOf(ln['t']) : '';
      },
      startLine: idx,
      onCommit: (i, text) {
        final before = pageLines(page)['$i'] is Map ? strOf((pageLines(page)['$i'] as Map)['t']) : '';
        if (before == text) return;
        // what doesn't fit goes onto a new line below; the lines under it move down
        final pagesBefore = itemPages(item!).length;
        typeOnLineShifting(item!, kind, pi, i, text);
        if (itemPages(item!).length != pagesBefore) {
          _undo.clear(); // a page was added; older steps may point at moved pages
          _redo.clear();
        }
        _changed();
      },
      onLineChanged: show,
      onPasteLines: (i, text) {
        late ({int page, int from, int endPage, int to}) done;
        _undoableLines(() => done = pasteLines(item!, kind, pi, i + 1, text));
        _changed();
        final n = text.trimRight().split('\n').length;
        showMessage('Pasted ${n + 1} lines.');
        if (kind == 'note' && done.endPage == pi) {
          _selecting = true;
          _select(pi, i, done.to);
        }
      },
      onInsertLine: (i) {
        final before = itemPages(item!).length;
        insertBlankLine(item!, kind, pi, i);
        if (itemPages(item!).length != before) {
          _undo.clear(); // a page was added; older steps may point at moved pages
          _redo.clear();
        }
        _changed();
      },
    );
    if (mounted) setState(() => _highlight = null);
  }

  Future<void> _editText(int pi, Map<String, dynamic> obj) async {
    final page = itemPages(item!)[pi];
    setState(() => _highlight = (page: pi, rect: bboxOf(obj)));
    _reveal(pi, bboxOf(obj));
    final res = await showTextEditor(context, title: 'Text', initial: strOf(obj['text']), canDelete: obj['keep'] != true);
    if (mounted) setState(() => _highlight = null);
    if (res == null) return;
    if (res.delete) {
      removeObject(page, obj);
    } else {
      setObjectText(page, obj, res.text);
    }
    _changed();
  }

  Future<void> _editList(int pi, Map<String, dynamic> obj) async {
    final page = itemPages(item!)[pi];
    setState(() => _highlight = (page: pi, rect: bboxOf(obj)));
    _reveal(pi, bboxOf(obj));
    final res = await showListEditor(
      context,
      ordered: obj['ordered'] == true,
      style: obj['listStyle'] as String?,
      initial: listOf(obj['items']).map(strOf).join('\n'),
      canDelete: obj['keep'] != true,
    );
    if (mounted) setState(() => _highlight = null);
    if (res == null) return;
    if (res.delete) {
      removeObject(page, obj);
    } else {
      obj['ordered'] = res.ordered;
      if (res.style == null) {
        obj.remove('listStyle');
      } else {
        obj['listStyle'] = res.style;
      }
      setObjectText(page, obj, res.items.join('\n'));
    }
    _changed();
  }

  Future<void> _editCell(int pi, Map<String, dynamic> t, int r, int c) async {
    final page = itemPages(item!)[pi];
    var row = r, col = c;
    while (true) {
      final rect = _cellRect(t, row, col);
      setState(() => _highlight = (page: pi, rect: rect));
      _reveal(pi, rect);
      final cells = tableCells(t);
      final label = cellLabel(t, row, col);
      final res = await showCellEditor(
        context,
        label: label,
        // "Owner", "Presenter"…: offer the attendees' names.
        suggestions: kind == 'minutes' && specFor(label).kind == AnswerKind.person ? [for (final a in collectMinutes(item!).attendees) a.name] : const [],
        initial: row < cells.length && col < cells[row].length ? cells[row][col] : '',
        canDeleteRow: cells.length > 1 && !(t['header'] == true && row == 0),
      );
      if (!mounted) return;
      setState(() => _highlight = null);
      if (res == null) return;
      switch (res.action) {
        case CellAction.save || CellAction.next:
          setCell(t, row, col, res.text);
          _changed();
          if (res.action == CellAction.save) return;
          final next = _nextCell(t, row, col);
          if (next == null) return;
          (row, col) = next;
        case CellAction.addRow:
          setCell(t, row, col, res.text);
          addRowBelow(t, row);
          _changed();
          (row, col) = (row + 1, _firstInputCol(t));
        case CellAction.deleteRow:
          deleteRow(t, row);
          _changed();
          return;
        case CellAction.deleteTable:
          removeObject(page, t);
          _changed();
          return;
      }
    }
  }

  Rect _cellRect(Map t, int r, int c) {
    final L = tableLayout(t);
    final x = numOr(t['x'], 0), y = numOr(t['y'], 0);
    final cc = math.min(c, L.xs.length - 2), rr = math.min(r, L.ys.length - 2);
    return Rect.fromLTRB(x + L.xs[cc], y + L.ys[rr], x + L.xs[cc + 1], y + L.ys[rr + 1]);
  }

  int _firstInputCol(Map t) {
    final labels = listOf(t['labelCols']).map((v) => numOr(v, -1).toInt()).toSet();
    final cols = listOf(t['colW']).length;
    for (var c = 0; c < cols; c++) {
      if (!labels.contains(c)) return c;
    }
    return 0;
  }

  /// Next cell to fill in, skipping heading rows and label columns.
  (int, int)? _nextCell(Map t, int r, int c) {
    final rows = listOf(t['cells']).length, cols = listOf(t['colW']).length;
    final labels = listOf(t['labelCols']).map((v) => numOr(v, -1).toInt()).toSet();
    var rr = r, cc = c;
    while (true) {
      cc++;
      if (cc >= cols) {
        cc = 0;
        rr++;
      }
      if (rr >= rows) return null;
      if (t['header'] == true && rr == 0) continue;
      if (labels.contains(cc)) continue;
      return (rr, cc);
    }
  }

  Future<void> _objectMenu(int pi, Map<String, dynamic> obj) async {
    final page = itemPages(item!)[pi];
    setState(() => _highlight = (page: pi, rect: bboxOf(obj)));
    final type = obj['type'];
    final label = switch (type) {
      'image' => 'photo',
      'table' => 'table',
      'text' => 'text',
      'list' => 'list',
      'path' => 'drawing',
      _ => 'shape',
    };
    final choice = await optionSheet<String>([
      if (obj['keep'] != true)
        ListTile(
          leading: const Icon(Icons.open_with),
          title: Text(isResizable(obj) ? 'Move or resize $label' : 'Move $label'),
          onTap: () => Get.back(result: 'move'),
        ),
      if (type == 'text' || type == 'list')
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: Text('Edit $label'),
          onTap: () => Get.back(result: 'edit'),
        ),
      if (obj['keep'] != true)
        ListTile(
          leading: Icon(Icons.delete_outline, color: AppColors.danger),
          title: Text('Delete $label', style: TextStyle(color: AppColors.danger)),
          onTap: () => Get.back(result: 'delete'),
        ),
    ]);
    if (mounted) setState(() => _highlight = null);
    if (choice == 'move') {
      setState(() => _selected = (page: pi, obj: obj));
    } else if (choice == 'edit') {
      type == 'list' ? _editList(pi, obj) : _editText(pi, obj);
    } else if (choice == 'delete') {
      final list = page['objects'] as List;
      final at = list.indexOf(obj);
      removeObject(page, obj);
      _record(_Op(() => list.insert(math.min(at, list.length), obj), () => list.remove(obj)));
      _changed();
    }
  }

  /* ---------------- drawing ---------------- */

  /// The page under a screen point, in page units. With [page], measures against that page.
  (int, Offset)? _pagePoint(Offset local, {int? page}) {
    final scene = _zoom.toScene(local);
    final i = page ?? ((scene.dy - _pagePad) / _blockH).floor();
    final n = itemPages(item!).length;
    if (i < 0 || i >= n) return null;
    final top = _pagePad + i * _blockH + _headerH;
    final p = Offset(scene.dx - _pagePad, scene.dy - top) * (kPageW / _pageW);
    if (page == null && (p.dx < 0 || p.dy < 0 || p.dx > kPageW || p.dy > kPageH)) return null;
    return (i, Offset(p.dx.clamp(0, kPageW).toDouble(), p.dy.clamp(0, kPageH).toDouble()));
  }

  void _pointerDown(PointerDownEvent e) {
    if (!_drawing || item == null) return;
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 1) {
      final hit = _pagePoint(e.localPosition);
      if (hit != null) {
        _drawPointer = e.pointer;
        _startDraw(hit.$1, hit.$2);
      }
    } else {
      _cancelDraw(); // a second finger: scroll / zoom instead
    }
  }

  void _pointerMove(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    if (_pointers.length >= 2) {
      final before = Map.of(_pointers);
      _pointers[e.pointer] = e.localPosition;
      _panZoom(before);
      return;
    }
    _pointers[e.pointer] = e.localPosition;
    if (e.pointer == _drawPointer && _live.page >= 0) {
      final hit = _pagePoint(e.localPosition, page: _live.page);
      if (hit != null) _continueDraw(hit.$2);
    }
  }

  void _pointerEnd(PointerEvent e, {required bool cancelled}) {
    _pointers.remove(e.pointer);
    if (e.pointer == _drawPointer) {
      _drawPointer = null;
      cancelled ? _cancelDraw() : _endDraw();
    }
  }

  /// Two fingers: move and pinch the pages.
  void _panZoom(Map<int, Offset> before) {
    final ids = before.keys.where(_pointers.containsKey).take(2).toList();
    if (ids.length < 2) return;
    final a0 = before[ids[0]]!, b0 = before[ids[1]]!, a1 = _pointers[ids[0]]!, b1 = _pointers[ids[1]]!;
    final c0 = (a0 + b0) / 2, c1 = (a1 + b1) / 2;
    final d0 = (a0 - b0).distance, d1 = (a1 - b1).distance;
    final z = _zoomScale;
    final nz = (d0 < 1 ? z : z * d1 / d0).clamp(1.0, 4.0).toDouble();
    final f = nz / z;
    final t = _zoom.value.getTranslation();
    _setView(nz, f * (t.x - c0.dx) + c1.dx, f * (t.y - c0.dy) + c1.dy);
  }

  void _startDraw(int pi, Offset p) {
    final page = itemPages(item!)[pi];
    _active = pi;
    _drawStart = _lastPoint = p;
    _live.page = pi;
    switch (_tools.tool) {
      case EditorTool.pen || EditorTool.marker:
        final pen = _tools.tool == EditorTool.pen;
        _live.obj = newStroke(pen ? 'pen' : 'marker', _tools.color, _tools.width, p);
      case EditorTool.shape:
        _live.obj = newShape(_tools.shape, p, p, color: _tools.color, width: _tools.width, fill: _tools.fillValue)..addAll({'w': 0.0, 'h': 0.0});
        updateShape(_live.obj!, p, p);
      case EditorTool.eraser:
        _erased.clear();
        _erasePage = page;
        _live.cursorR = _tools.width;
        _erase(p);
      case EditorTool.measure:
        if (!_tools.measureArea) {
          _live.obj = newDimension(p, p, scaleOf(item!));
        } else if (_areaPage != pi) {
          _areaPts.clear();
          _areaPage = pi;
        }
      case EditorTool.type:
        break;
    }
    _live.tick();
  }

  void _continueDraw(Offset p) {
    switch (_tools.tool) {
      case EditorTool.pen || EditorTool.marker:
        if ((p - _lastPoint).distance < 1.2) return;
        addStrokePoint(_live.obj!, p);
      case EditorTool.shape:
        updateShape(_live.obj!, _drawStart, p);
      case EditorTool.eraser:
        _erase(p);
      case EditorTool.measure:
        if (_tools.measureArea) return; // corners are taps
        updateDimension(_live.obj!, p, scaleOf(item!));
      case EditorTool.type:
        return;
    }
    _lastPoint = p;
    _live.tick();
  }

  void _erase(Offset p) {
    final page = _erasePage!;
    _live.cursor = p;
    final hits = erasableAt(page, p, _tools.width);
    if (hits.isEmpty) return;
    final list = page['objects'] as List;
    for (final o in hits) {
      _erased.add((list.indexOf(o), o));
      list.remove(o);
    }
    setState(() => _localRev++);
  }

  void _endDraw() {
    final pi = _live.page;
    if (pi < 0) return;
    final page = itemPages(item!)[pi];
    switch (_tools.tool) {
      case EditorTool.pen || EditorTool.marker || EditorTool.shape:
        var obj = _live.obj!;
        if (_tools.tool == EditorTool.shape && (_lastPoint - _drawStart).distance < 6) {
          obj = newShape(_tools.shape, _drawStart, _drawStart, color: _tools.color, width: _tools.width, fill: _tools.fillValue);
        }
        (page['objects'] as List).add(obj);
        _recordAdd(page, [obj]);
        _live.clear();
        _changed();
      case EditorTool.eraser:
        _live.clear();
        if (_erased.isNotEmpty) {
          final removed = List.of(_erased);
          final list = page['objects'] as List;
          _record(
            _Op(
              () {
                for (final (at, o) in removed.reversed) {
                  list.insert(math.min(at, list.length), o);
                }
              },
              () {
                for (final (_, o) in removed) {
                  list.remove(o);
                }
              },
            ),
          );
          _erased.clear();
          _changed();
        }
      case EditorTool.measure:
        if (!_tools.measureArea) {
          final o = _live.obj!;
          _live.clear();
          if ((_lastPoint - _drawStart).distance >= 6) {
            (page['objects'] as List).add(o);
            _recordAdd(page, [o]);
            _changed();
          }
        } else {
          _areaTap(pi, _drawStart);
        }
      case EditorTool.type:
        _live.clear();
    }
  }

  /// A tap while measuring an area: add a corner, or close the shape on the first corner.
  void _areaTap(int pi, Offset p) {
    if (_areaPts.length >= 3 && (p - _areaPts.first).distance < 16 / math.max(0.3, _pageW / kPageW * _zoomScale)) {
      _finishArea();
      return;
    }
    setState(() => _areaPts.add(p));
    _live
      ..page = pi
      ..obj = newArea(_areaPts, scaleOf(item!))
      ..tick();
  }

  void _finishArea() {
    if (_areaPts.length < 3 || _areaPage < 0) return;
    final page = itemPages(item!)[_areaPage];
    final o = newArea(_areaPts, scaleOf(item!));
    (page['objects'] as List).add(o);
    _recordAdd(page, [o]);
    _areaPts.clear();
    _areaPage = -1;
    _live.clear();
    _changed();
  }

  void _cancelDraw() {
    _drawPointer = null;
    if (_tools.tool == EditorTool.measure && _tools.measureArea) return; // keep the corners tapped so far
    if (_tools.tool == EditorTool.eraser) {
      _endDraw(); // what was erased stays erased (and can be undone)
    } else {
      _live.clear();
    }
  }

  void _setTool(EditorTool t) {
    setState(() {
      _tools.select(t == _tools.tool && t != EditorTool.type ? EditorTool.type : t);
      _selected = null;
      _areaPts.clear();
      _areaPage = -1;
      _live.clear();
      _pointers.clear();
      _drawPointer = null;
    });
  }

  /* ---------------- insert ---------------- */

  void _placed(int pi, List<Map<String, dynamic>> objs) {
    _active = pi;
    _recordAdd(itemPages(item!)[pi], objs);
    _changed();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(pi, bboxOf(objs.first)));
  }

  Future<void> _insertMenu() async {
    final choice = await optionSheet<String>([
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Text('Insert', style: heading(19)),
      ),
      for (final (key, icon, label) in [
        ('text', Icons.text_fields, 'Text box'),
        ('bullets', Icons.format_list_bulleted, 'Bulleted list'),
        ('numbers', Icons.format_list_numbered, 'Numbered list'),
        ('table', Icons.table_chart_outlined, 'Table'),
        ('calc', Icons.calculate_outlined, 'Calculation'),
        ('shapes', Icons.category_outlined, 'Shapes and arrows'),
        ('photo', Icons.add_a_photo_outlined, 'Photo'),
        ('page', Icons.note_add_outlined, 'New page'),
      ])
        ListTile(
          leading: Icon(icon, color: AppColors.primaryDeep),
          title: Text(label),
          onTap: () => Get.back(result: key),
        ),
    ]);
    switch (choice) {
      case 'text':
        await _addText();
      case 'bullets' || 'numbers':
        await _addList(choice == 'numbers');
      case 'table':
        await _addTable();
      case 'calc':
        await _addCalc();
      case 'shapes':
        _setTool(EditorTool.shape);
      case 'photo':
        await _addPhoto();
      case 'page':
        _addPage();
    }
  }

  Future<void> _addText() async {
    final res = await showTextEditor(context, title: 'New text', initial: '', canDelete: false);
    if (res == null || res.text.trim().isEmpty) return;
    final obj = newTextBox(kind, res.text.trim());
    _placed(placeBlock(item!, _active, [obj]), [obj]);
  }

  Future<void> _addList(bool ordered) async {
    final res = await showListEditor(context, ordered: ordered);
    if (res == null || res.items.isEmpty) return;
    final obj = newList(kind, res.items, ordered: res.ordered, style: res.style);
    _placed(placeBlock(item!, _active, [obj]), [obj]);
  }

  Future<void> _addCalc() async {
    final res = await showCalcEditor(context, measurements: measurementsOn(itemPages(item!)[_active]));
    if (res == null || res.expr.trim().isEmpty) return;
    final obj = newCalcBox(kind, res.label, res.expr);
    _placed(placeBlock(item!, _active, [obj]), [obj]);
  }

  Future<void> _editCalc(int pi, Map<String, dynamic> obj) async {
    final page = itemPages(item!)[pi];
    final calc = obj['calc'] as Map;
    setState(() => _highlight = (page: pi, rect: bboxOf(obj)));
    final res = await showCalcEditor(context, label: strOf(calc['label']), expr: strOf(calc['expr']), measurements: measurementsOn(page), canDelete: true);
    if (mounted) setState(() => _highlight = null);
    if (res == null) return;
    if (res.delete) {
      removeObject(page, obj);
    } else {
      updateCalcBox(obj, res.label, res.expr);
    }
    _changed();
  }

  Future<void> _addTable() async {
    final res = await showTablePicker(context);
    if (res == null) return;
    final t = newInsertTable(kind, res.rows, res.cols, header: res.header);
    final pi = placeBlock(item!, _active, [t]);
    _placed(pi, [t]);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (mounted) _editCell(pi, t, 0, 0);
  }

  Future<void> _addPhoto() async {
    final source = await optionSheet<ImageSource>([
      ListTile(
        leading: const Icon(Icons.photo_camera_outlined),
        title: const Text('Take a photo'),
        onTap: () => Get.back(result: ImageSource.camera),
      ),
      ListTile(
        leading: const Icon(Icons.photo_library_outlined),
        title: const Text('Choose from library'),
        onTap: () => Get.back(result: ImageSource.gallery),
      ),
    ]);
    if (source == null) return;
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(source: source);
    } catch (_) {
      showMessage('Could not open the ${source == ImageSource.camera ? 'camera' : 'photo library'}. Check the app’s permissions in Settings.', error: true);
      return;
    }
    if (file == null) return;
    try {
      final photo = await BusyOverlay.run(() => _preparePhoto(file!.path), label: 'Adding photo…');
      if (!session.rules.fits(photo.dataUrl.length)) {
        await showLimitNotice(AccountLimit.storage);
        return;
      }
      final obj = newPhoto(photo.dataUrl, photo.image.width, photo.image.height);
      PhotoCache.instance.put(strOf(obj['id']), photo.image);
      _placed(placeBlock(item!, _active, [obj]), [obj]);
    } catch (e) {
      showMessage('Could not add that photo.', error: true);
    }
  }

  /// Shrinks a photo like the website (long edge ~2400 px max) and makes a JPEG data URL.
  Future<({String dataUrl, ui.Image image})> _preparePhoto(String path) async {
    final bytes = await FlutterImageCompress.compressWithFile(path, minWidth: 1600, minHeight: 1600, quality: 82, format: CompressFormat.jpeg);
    if (bytes == null) throw Exception('compress failed');
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    return (dataUrl: 'data:image/jpeg;base64,${base64Encode(bytes)}', image: image);
  }

  void _addPage() {
    final pi = addPage(item!, _active);
    _active = pi;
    _undo.clear(); // page changes aren't undoable; older steps may point at moved pages
    _redo.clear();
    _changed();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(pi, Rect.zero));
  }

  Future<void> _pageMenu(int pi, String action) async {
    final it = item!;
    setState(() => _active = pi);
    switch (action) {
      case 'insert':
        await _insertMenu();
      case 'delete':
        if (itemPages(it).length <= 1) {
          showMessage('This is the only page. Delete the whole item from the Office instead.');
          return;
        }
        if (!await confirmDialog('Delete page ${pi + 1}?', 'Everything on this page will be removed.')) return;
        (it['pages'] as List).removeAt(pi);
        relabelMeetings(it);
        _active = math.min(_active, itemPages(it).length - 1);
        _undo.clear();
        _redo.clear();
        _changed();
    }
  }

  Future<void> _menu(String action) async {
    final it = item!;
    switch (action) {
      case 'rename':
        final name = await textInputDialog('Rename', initial: strOf(it['name']));
        if (name == null || name.isEmpty) return;
        it['name'] = name;
        _changed();
      case 'select':
        _startSelecting();
      case 'pdf':
        await sharePdf(it);
      case 'report-ai':
        await reportAiContent(where: 'Meeting minutes: ${strOf(it['name'])}', excerpt: itemPlainText(it));
      case 'delete':
        if (!await confirmDialog('Delete?', 'Delete "${strOf(it['name'])}"? This also removes it from the website and cannot be undone.')) return;
        (session.office['items'] as List).remove(it);
        session.changed();
        if (mounted) await Navigator.of(context).maybePop();
      case 'copy':
        final text = itemPlainText(it);
        if (text.trim().isEmpty) {
          showMessage('Nothing is written here yet.');
          return;
        }
        await Clipboard.setData(ClipboardData(text: text));
        showMessage('Copied all the text.');
      case 'send':
        if (!await requireAccount('Emailing minutes and reminders')) return;
        await Get.to(() => ShareMinutesPage(session: session, itemId: widget.itemId));
      case 'ask':
        if (!await requireAccount('Ask Nestiy')) return;
        await _askAboutTask();
    }
  }

  /// Pick an action item, then Ask Nestiy about it.
  Future<void> _askAboutTask() async {
    final tasks = collectMinutes(item!).tasks;
    if (tasks.isEmpty) {
      showMessage('Add action items first (Minutes → Action items), then ask Nestiy about one.');
      return;
    }
    final t = await optionSheet<MinutesTask>([
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Text('Which task shall I help with?', style: heading(19)),
      ),
      for (final t in tasks)
        ListTile(
          leading: Icon(Icons.auto_awesome, color: AppColors.primaryDeep),
          title: Text(t.text),
          subtitle: t.owner.isEmpty && t.dueText.isEmpty
              ? null
              : Text([if (t.owner.isNotEmpty) t.owner, if (t.dueText.isNotEmpty) 'due ${t.dueText}'].join(' · ')),
          onTap: () => Get.back(result: t),
        ),
    ]);
    if (t != null && mounted) await showAskNestiy(context, session: session, itemId: widget.itemId, task: t);
  }

  /// Nestiy Record carries on these minutes: what it hears is added after the current meeting.
  Future<void> _nestiyRecord() async {
    final added = await Get.to<bool>(() => NestiyRecordPage.addTo(session: session, itemId: widget.itemId));
    if (added == true && mounted) {
      _undo.clear(); // pages were added
      _redo.clear();
      setState(() => _active = lastPageOfCurrentMeeting(item!));
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(_active, Rect.zero));
    }
  }

  Future<void> _takeMinutes() async {
    await Get.to(() => MeetingWizardPage(session: session, itemId: widget.itemId));
    if (!mounted) return;
    _undo.clear();
    _redo.clear();
    final it = item;
    if (it != null) await PhotoCache.instance.loadAll(itemPages(it));
    if (mounted) setState(() {});
  }

  /* ---------------- moving and resizing ---------------- */

  void _grab(Map<String, dynamic> o) => _dragFrom = geometryOf(o);

  void _drop(Map<String, dynamic> o) {
    final from = _dragFrom;
    _dragFrom = null;
    if (from == null) return;
    final to = geometryOf(o);
    _record(_Op(() => restoreGeometry(o, from), () => restoreGeometry(o, to)));
    _changed();
  }

  List<Widget> _selectionOverlay(Map<String, dynamic> page, Map<String, dynamic> o) {
    if (!pageObjects(page).contains(o)) return const [];
    final s = _pageW / kPageW;
    final b = bboxOf(o);
    final r = Rect.fromLTRB(b.left * s, b.top * s, b.right * s, b.bottom * s);
    const handle = 30.0;
    // Inside the page, so it can be tapped: above the object, else below it.
    final barTop = r.top > 50 ? r.top - 46 : math.min(r.bottom + 8, _pageH - 48);
    return [
      Positioned.fromRect(
        rect: r,
        child: GestureDetector(
          key: const ValueKey('selection'),
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down, // the whole finger movement moves it
          onPanStart: (_) => _grab(o),
          onPanUpdate: (d) {
            translateObject(o, d.delta.dx / s, d.delta.dy / s);
            setState(() => _localRev++);
          },
          onPanEnd: (_) => _drop(o),
          child: Container(
            decoration: BoxDecoration(border: Border.all(color: AppColors.lavender, width: 2)),
          ),
        ),
      ),
      if (isResizable(o))
        Positioned(
          left: r.right - handle / 2,
          top: r.bottom - handle / 2,
          width: handle,
          height: handle,
          child: GestureDetector(
            key: const ValueKey('resize-handle'),
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onPanStart: (_) => _grab(o),
            onPanUpdate: (d) {
              resizeObject(o, numOr(o['w'], 0) + d.delta.dx / s, numOr(o['h'], 0) + d.delta.dy / s);
              setState(() => _localRev++);
            },
            onPanEnd: (_) => _drop(o),
            child: Center(
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF8E7FE0), width: 2.5),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                ),
              ),
            ),
          ),
        ),
      Positioned(
        left: math.max(0, math.min(r.left, _pageW - 210)),
        top: barTop,
        child: Material(
          elevation: 3,
          color: AppColors.sheet,
          borderRadius: BorderRadius.circular(20),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: EdgeInsets.only(left: 12, right: 4),
                child: Text('Drag to move', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ),
              IconButton(
                tooltip: 'Delete',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.delete_outline, color: AppColors.danger, size: 20),
                onPressed: () {
                  final list = page['objects'] as List;
                  final at = list.indexOf(o);
                  list.remove(o);
                  _record(_Op(() => list.insert(math.min(at, list.length), o), () => list.remove(o)));
                  _selected = null;
                  _changed();
                },
              ),
              IconButton(
                tooltip: 'Done',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.check, color: AppColors.success, size: 20),
                onPressed: () => setState(() => _selected = null),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  /* ---------------- build ---------------- */

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final rev = session.revision.value;
      final it = item;
      if (it == null) {
        // Deleted, or replaced by "Load latest" with a version that doesn't have it.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).maybePop();
        });
        return const Scaffold();
      }
      final pages = itemPages(it);
      _active = math.min(_active, pages.length - 1);
      return Scaffold(
        appBar: AppBar(
          title: Text(strOf(it['name']), overflow: TextOverflow.ellipsis),
          actions: [
            if (_undo.isNotEmpty || _redo.isNotEmpty) ...[
              IconButton(tooltip: 'Undo', onPressed: _undo.isEmpty ? null : _doUndo, icon: const Icon(Icons.undo)),
              IconButton(tooltip: 'Redo', onPressed: _redo.isEmpty ? null : _doRedo, icon: const Icon(Icons.redo)),
            ] else
              SaveStatus(session: session),
            if (kind == 'minutes')
              IconButton(key: const ValueKey('editor-nestiy-record'), tooltip: 'Nestiy Record', onPressed: _nestiyRecord, icon: const Icon(Icons.mic_rounded)),
            IconButton(key: const ValueKey('copy-all'), tooltip: 'Copy all', onPressed: () => _menu('copy'), icon: const Icon(Icons.copy_all_outlined)),
            PopupMenuButton<String>(
              onSelected: _menu,
              itemBuilder: (_) => [
                if (kind == 'minutes') ...const [
                  PopupMenuItem(value: 'send', child: Text('Email & reminders')),
                  PopupMenuItem(value: 'ask', child: Text('Ask Nestiy about a task')),
                  PopupMenuItem(key: ValueKey('editor-report-ai'), value: 'report-ai', child: Text('Report AI content')),
                ],
                if (kind == 'note') const PopupMenuItem(key: ValueKey('editor-select-lines'), value: 'select', child: Text('Select lines')),
                const PopupMenuItem(value: 'rename', child: Text('Rename')),
                const PopupMenuItem(value: 'pdf', child: Text('Share as PDF')),
                PopupMenuItem(
                  key: const ValueKey('editor-delete'),
                  value: 'delete',
                  child: Text('Delete', style: TextStyle(color: AppColors.danger)),
                ),
              ],
            ),
          ],
        ),
        body: FairyBackdrop(
          sparkles: false,
          child: LayoutBuilder(
            builder: (context, box) {
              _viewport = box.biggest;
              return Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: _pointerDown,
                onPointerMove: _pointerMove,
                onPointerUp: (e) => _pointerEnd(e, cancelled: false),
                onPointerCancel: (e) => _pointerEnd(e, cancelled: true),
                child: InteractiveViewer(
                  transformationController: _zoom,
                  constrained: false,
                  minScale: 1,
                  maxScale: 4,
                  panEnabled: !_drawing,
                  scaleEnabled: !_drawing,
                  boundaryMargin: EdgeInsets.zero,
                  child: SizedBox(
                    width: box.maxWidth,
                    child: Padding(
                      padding: const EdgeInsets.only(top: _pagePad),
                      child: Column(children: [for (var i = 0; i < pages.length; i++) _pageBlock(it, pages, i, rev + _localRev)]),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        bottomNavigationBar: Container(
          color: AppColors.skyBottom,
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_drawing)
                  DrawOptionsBar(
                    settings: _tools,
                    onChanged: () => setState(() {
                      _areaPts.clear();
                      _areaPage = -1;
                      _live.clear();
                    }),
                    scale: scaleOf(it),
                    onScale: (v) {
                      it['measureScale'] = v;
                      _changed();
                    },
                    areaPoints: _areaPts.length,
                    onFinishArea: _finishArea,
                  ),
                if (_selecting)
                  _selectionBar()
                else
                  Container(
                    margin: const EdgeInsets.fromLTRB(10, 6, 10, 10),
                    decoration: BoxDecoration(
                      color: AppColors.sheet,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: AppColors.cardRim),
                      boxShadow: [BoxShadow(color: AppColors.shadow.withValues(alpha: 0.2), blurRadius: 20, offset: const Offset(0, 6))],
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                    child: Row(
                      children: [
                        if (kind == 'minutes') ToolButton(icon: Icons.fact_check_outlined, label: 'Minutes', onTap: _takeMinutes),
                        ToolButton(icon: Icons.keyboard_alt_outlined, label: 'Type', selected: !_drawing, onTap: () => _setTool(EditorTool.type)),
                        if (kind == 'note')
                          ToolButton(key: const ValueKey('editor-select'), icon: Icons.select_all_rounded, label: 'Select', onTap: _startSelecting),
                        ToolButton(icon: Icons.edit, label: 'Pen', selected: _tools.tool == EditorTool.pen, onTap: () => _setTool(EditorTool.pen)),
                        ToolButton(
                          icon: Icons.border_color_outlined,
                          label: 'Highlight',
                          selected: _tools.tool == EditorTool.marker,
                          onTap: () => _setTool(EditorTool.marker),
                        ),
                        ToolButton(
                          icon: Icons.auto_fix_normal_outlined,
                          label: 'Eraser',
                          selected: _tools.tool == EditorTool.eraser,
                          onTap: () => _setTool(EditorTool.eraser),
                        ),
                        if (kind != 'minutes')
                          ToolButton(
                            icon: Icons.category_outlined,
                            label: 'Shapes',
                            selected: _tools.tool == EditorTool.shape,
                            onTap: () => _setTool(EditorTool.shape),
                          ),
                        if (kind == 'design')
                          ToolButton(
                            icon: Icons.straighten,
                            label: 'Measure',
                            selected: _tools.tool == EditorTool.measure,
                            onTap: () => _setTool(EditorTool.measure),
                          ),
                        ToolButton(icon: Icons.add_circle_outline, label: 'Insert', onTap: _insertMenu),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    });
  }

  /// The bar in "Select lines": how many are picked, All and Done; then Copy, Cut, Paste,
  /// points, numbers, Up, Down and Delete.
  Widget _selectionBar() {
    final s = _sel;
    final n = s == null ? 0 : s.to - s.from + 1;
    final count = LineGeom.of(kind).ys.length;
    final none = n == 0;
    return Container(
      key: const ValueKey('select-lines-bar'),
      margin: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      decoration: Glass.card(radius: 24),
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Text(
                    none ? 'Tap a line, or touch and hold and drag' : '$n line${n == 1 ? '' : 's'} selected',
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              TextButton(key: const ValueKey('select-all'), onPressed: () => _selectionAction('all'), child: const Text('All')),
              TextButton(key: const ValueKey('select-done'), onPressed: _stopSelecting, child: const Text('Done')),
            ],
          ),
          Row(
            children: [
              ToolButton(key: const ValueKey('sel-copy'), icon: Icons.copy_rounded, label: 'Copy', onTap: none ? null : () => _selectionAction('copy')),
              ToolButton(key: const ValueKey('sel-cut'), icon: Icons.content_cut_rounded, label: 'Cut', onTap: none ? null : () => _selectionAction('cut')),
              ToolButton(key: const ValueKey('sel-paste'), icon: Icons.content_paste_rounded, label: 'Paste', onTap: () => _selectionAction('paste')),
              ToolButton(
                key: const ValueKey('sel-bullets'),
                icon: Icons.format_list_bulleted_rounded,
                label: 'Points',
                onTap: none ? null : () => _selectionAction('bullets'),
              ),
              ToolButton(
                key: const ValueKey('sel-numbers'),
                icon: Icons.format_list_numbered_rounded,
                label: 'Numbers',
                onTap: none ? null : () => _selectionAction('numbers'),
              ),
              ToolButton(
                key: const ValueKey('sel-up'),
                icon: Icons.arrow_upward_rounded,
                label: 'Up',
                onTap: none || s!.from == 0 ? null : () => _selectionAction('up'),
              ),
              ToolButton(
                key: const ValueKey('sel-down'),
                icon: Icons.arrow_downward_rounded,
                label: 'Down',
                onTap: none || s!.to >= count - 1 ? null : () => _selectionAction('down'),
              ),
              ToolButton(key: const ValueKey('sel-delete'), icon: Icons.delete_outline, label: 'Delete', onTap: none ? null : () => _selectionAction('delete')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pageBlock(Map<String, dynamic> it, List<Map<String, dynamic>> pages, int i, int rev) {
    final page = pages[i];
    final active = i == _active && pages.length > 1;
    final hl = _highlight;
    final meeting = strOf(page['meetingLabel']);
    return Padding(
      padding: const EdgeInsets.fromLTRB(_pagePad, 0, _pagePad, _pagePad),
      child: Column(
        children: [
          SizedBox(
            height: _headerH,
            child: Row(
              children: [
                Text(
                  'Page ${i + 1} of ${pages.length}',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: active ? AppColors.primary : AppColors.muted),
                ),
                if (meeting.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      meeting,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: AppColors.amber),
                    ),
                  ),
                ],
                const Spacer(),
                SizedBox(
                  width: 36,
                  child: PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    icon: Icon(Icons.more_horiz, size: 20, color: AppColors.muted),
                    onSelected: (v) => _pageMenu(i, v),
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'insert', child: Text('Insert on this page…')),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete page', style: TextStyle(color: AppColors.danger)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            key: ValueKey('page-$i'),
            behavior: HitTestBehavior.opaque,
            onTapUp: _drawing ? null : (d) => _onTap(i, d.localPosition * (kPageW / _pageW)),
            onLongPressStart: _drawing ? null : (d) => _onLongPress(i, d.localPosition * (kPageW / _pageW)),
            onLongPressMoveUpdate: _drawing ? null : (d) => _onLongPressMove(i, d.localPosition * (kPageW / _pageW)),
            child: Container(
              width: _pageW,
              height: _pageH,
              decoration: BoxDecoration(
                color: Colors.white, // paper stays white in both themes, like the website
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: active ? AppColors.lavender : Colors.white, width: active ? 2 : 1),
                boxShadow: [BoxShadow(color: AppColors.shadow.withValues(alpha: 0.22), blurRadius: 18, offset: const Offset(0, 6))],
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: PagePainter(
                        kind: kind,
                        page: page,
                        images: PhotoCache.instance.images,
                        revision: rev,
                        highlight: hl != null && hl.page == i ? hl.rect : null,
                      ),
                      foregroundPainter: _LivePainter(_live, i),
                    ),
                  ),
                  if (_selected?.page == i && !_drawing) ..._selectionOverlay(page, _selected!.obj),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Paints the stroke or shape being drawn (and the eraser ring) over one page.
class _LivePainter extends CustomPainter {
  _LivePainter(this.layer, this.page) : super(repaint: layer);
  final _LiveLayer layer;
  final int page;

  @override
  void paint(Canvas canvas, Size size) {
    if (layer.page != page) return;
    canvas.save();
    canvas.scale(size.width / kPageW);
    final o = layer.obj;
    if (o != null) paintObject(canvas, o, const {});
    if (o != null && o['type'] == 'area') {
      for (final p in pointsOf(o['pts'])) {
        canvas.drawCircle(p, 5, Paint()..color = const Color(0xFFE0A23E));
      }
    }
    final c = layer.cursor;
    if (c != null) {
      canvas.drawCircle(c, layer.cursorR, Paint()..color = const Color(0x22B7A8EE));
      canvas.drawCircle(
        c,
        layer.cursorR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0xFF8E7FE0),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LivePainter old) => old.layer != layer || old.page != page;
}
