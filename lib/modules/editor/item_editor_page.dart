import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/theme.dart';
import '../../office/office_doc.dart';
import '../../office/page_edits.dart';
import '../../office/page_layout.dart';
import '../../office/page_painter.dart';
import '../../office/photo_cache.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/fairy.dart';
import '../office/office_session.dart';
import '../office/save_status.dart';
import 'edit_sheets.dart';
import 'pdf_export.dart';

const double _pagePad = 12;
const double _headerH = 36;

/// Opens a note, design or meeting minutes: pages as on the website, zoomable,
/// with tap-to-type on lines, text boxes and table cells, plus photos and pages.
/// Drawing tools stay on the website.
class ItemEditorPage extends StatefulWidget {
  const ItemEditorPage({super.key, required this.session, required this.itemId});

  final OfficeSession session;
  final String itemId;

  @override
  State<ItemEditorPage> createState() => _ItemEditorPageState();
}

class _ItemEditorPageState extends State<ItemEditorPage> {
  final _zoom = TransformationController();
  int _active = 0;
  ({int page, Rect rect})? _highlight;
  Size _viewport = Size.zero;

  OfficeSession get session => widget.session;
  Map<String, dynamic>? get item => session.itemById(widget.itemId);
  String get kind => strOf(item?['kind']);

  @override
  void initState() {
    super.initState();
    final it = item;
    if (it != null) PhotoCache.instance.loadAll(itemPages(it)).then((_) => mounted ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  void _changed() {
    session.changed(item: item);
    setState(() {});
  }

  double get _pageW => math.max(200, _viewport.width - _pagePad * 2);
  double get _pageH => _pageW * kPageH / kPageW;
  double get _blockH => _headerH + _pageH + _pagePad;
  double get _zoomScale => _zoom.value.getMaxScaleOnAxis();

  /// Scrolls so [rect] (page units) on page [pi] sits near the top of the screen.
  void _reveal(int pi, Rect rect) {
    final z = _zoomScale;
    final s = _pageW / kPageW;
    final contentH = _blockH * itemPages(item!).length + _pagePad;
    final cy = _pagePad + pi * _blockH + _headerH + rect.top * s;
    final current = _zoom.value.getTranslation();
    final ty = (90 - cy * z).clamp(math.min(0.0, _viewport.height - contentH * z), 0.0).toDouble();
    _zoom.value = Matrix4.diagonal3Values(z, z, 1)..setTranslationRaw(current.x, ty, 0);
  }

  /* ---------------- taps ---------------- */

  void _onTap(int pi, Offset pos) {
    final it = item;
    if (it == null) return;
    setState(() => _active = pi);
    final page = itemPages(it)[pi];
    final hit = hitTest(pageObjects(page), pos, tolerance: 10 / math.max(0.2, _pageW / kPageW * _zoomScale));
    if (hit != null) {
      switch (hit['type']) {
        case 'text' || 'list':
          _editText(pi, hit);
        case 'table':
          final cell = cellAt(hit, pos);
          if (cell != null) _editCell(pi, hit, cell.$1, cell.$2);
        case 'image':
          _objectMenu(pi, hit);
        default:
          showMessage('Shapes and drawings are edited in Smart Office on the website. Long-press to delete one.');
      }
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
    if (hit != null) _objectMenu(pi, hit);
  }

  Rect _lineRect(int idx) {
    final g = LineGeom.of(kind);
    return Rect.fromLTRB(g.x0 - 6, g.ys[idx] - g.gap + 2, g.x1, g.ys[idx]);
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
        final fitted = typeOnLine(page, kind, i, text);
        if (!fitted) showMessage('That was the last line on this page; add a page to keep writing.');
        _changed();
      },
      onLineChanged: show,
    );
    if (mounted) setState(() => _highlight = null);
  }

  Future<void> _editText(int pi, Map<String, dynamic> obj) async {
    final page = itemPages(item!)[pi];
    setState(() => _highlight = (page: pi, rect: bboxOf(obj)));
    _reveal(pi, bboxOf(obj));
    final isList = obj['type'] == 'list';
    final initial = isList ? listOf(obj['items']).map(strOf).join('\n') : strOf(obj['text']);
    final res = await showTextEditor(context, title: isList ? 'List (one item per line)' : 'Text', initial: initial, canDelete: obj['keep'] != true);
    if (mounted) setState(() => _highlight = null);
    if (res == null) return;
    if (res.delete) {
      removeObject(page, obj);
    } else {
      setObjectText(page, obj, res.text);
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
      final res = await showCellEditor(
        context,
        label: cellLabel(t, row, col),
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
      'text' || 'list' => 'text',
      _ => 'shape',
    };
    final choice = await optionSheet<String>([
      if (type == 'text' || type == 'list')
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: const Text('Edit text'),
          onTap: () => Get.back(result: 'edit'),
        ),
      ListTile(
        leading: const Icon(Icons.delete_outline, color: AppColors.danger),
        title: Text('Delete $label', style: const TextStyle(color: AppColors.danger)),
        onTap: () => Get.back(result: 'delete'),
      ),
    ]);
    if (mounted) setState(() => _highlight = null);
    if (choice == 'edit') {
      _editText(pi, obj);
    } else if (choice == 'delete') {
      removeObject(page, obj);
      _changed();
    }
  }

  /* ---------------- toolbar ---------------- */

  Future<void> _addText() async {
    final res = await showTextEditor(context, title: 'New text', initial: '', canDelete: false);
    if (res == null || res.text.trim().isEmpty) return;
    final obj = newTextBox(kind, res.text.trim());
    final pi = placeBlock(item!, _active, [obj]);
    _active = pi;
    _changed();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(pi, bboxOf(obj)));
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
      showMessage(
        'Could not open the ${source == ImageSource.camera ? 'camera' : 'photo library'}. Check the app’s permissions in Settings.',
        error: true,
      );
      return;
    }
    if (file == null) return;
    try {
      final photo = await BusyOverlay.run(() => _preparePhoto(file!.path), label: 'Adding photo…');
      final block = session.rules.blockStorage(photo.dataUrl.length);
      if (block != null) {
        await showPlanLimit(block, session.auth.user.value!.plan);
        return;
      }
      final obj = newPhoto(photo.dataUrl, photo.image.width, photo.image.height);
      PhotoCache.instance.put(strOf(obj['id']), photo.image);
      final pi = placeBlock(item!, _active, [obj]);
      _active = pi;
      _changed();
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(pi, bboxOf(obj)));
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
    _changed();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(pi, Rect.zero));
  }

  Future<void> _pageMenu(int pi, String action) async {
    final it = item!;
    setState(() => _active = pi);
    switch (action) {
      case 'text':
        await _addText();
      case 'photo':
        await _addPhoto();
      case 'delete':
        if (itemPages(it).length <= 1) {
          showMessage('This is the only page. Delete the whole item from the Office instead.');
          return;
        }
        if (!await confirmDialog('Delete page ${pi + 1}?', 'Everything on this page will be removed.')) return;
        (it['pages'] as List).removeAt(pi);
        relabelMeetings(it);
        _active = math.min(_active, itemPages(it).length - 1);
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
      case 'pdf':
        await sharePdf(it);
    }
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
            SaveStatus(session: session),
            PopupMenuButton<String>(
              onSelected: _menu,
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('Rename')),
                PopupMenuItem(value: 'pdf', child: Text('Share as PDF')),
              ],
            ),
          ],
        ),
        body: FairyBackdrop(
          sparkles: false,
          child: LayoutBuilder(
            builder: (context, box) {
              _viewport = box.biggest;
              return InteractiveViewer(
                transformationController: _zoom,
                constrained: false,
                minScale: 1,
                maxScale: 4,
                boundaryMargin: EdgeInsets.zero,
                child: SizedBox(
                  width: box.maxWidth,
                  child: Padding(
                    padding: const EdgeInsets.only(top: _pagePad),
                    child: Column(children: [for (var i = 0; i < pages.length; i++) _pageBlock(it, pages, i, rev)]),
                  ),
                ),
              );
            },
          ),
        ),
        bottomNavigationBar: Container(
          color: AppColors.skyBottom,
          child: SafeArea(
            child: Container(
              margin: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
                boxShadow: [BoxShadow(color: const Color(0xFF8D8FC8).withValues(alpha: 0.2), blurRadius: 20, offset: const Offset(0, 6))],
              ),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              child: Row(
                children: [
                  _ToolButton(icon: Icons.text_fields, label: 'Text', onTap: _addText),
                  _ToolButton(icon: Icons.add_a_photo_outlined, label: 'Photo', onTap: _addPhoto),
                  _ToolButton(icon: Icons.note_add_outlined, label: 'Page', onTap: _addPage),
                  _ToolButton(icon: Icons.ios_share, label: 'PDF', onTap: () => sharePdf(it)),
                ],
              ),
            ),
          ),
        ),
      );
    });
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
                      style: const TextStyle(fontSize: 12, color: Color(0xFF7A5A16)),
                    ),
                  ),
                ],
                if (i == 0 && kind == 'design') ...[
                  const SizedBox(width: 8),
                  const Flexible(
                    child: Text(
                      'Draw shapes on the website',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ),
                ],
                const Spacer(),
                SizedBox(
                  width: 36,
                  child: PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.more_horiz, size: 20, color: AppColors.muted),
                    onSelected: (v) => _pageMenu(i, v),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'text', child: Text('Add text on this page')),
                      PopupMenuItem(value: 'photo', child: Text('Add photo on this page')),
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
            onTapUp: (d) => _onTap(i, d.localPosition * (kPageW / _pageW)),
            onLongPressStart: (d) => _onLongPress(i, d.localPosition * (kPageW / _pageW)),
            child: Container(
              width: _pageW,
              height: _pageH,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: active ? AppColors.lavender : Colors.white, width: active ? 2 : 1),
                boxShadow: [BoxShadow(color: const Color(0xFF8D8FC8).withValues(alpha: 0.22), blurRadius: 18, offset: const Offset(0, 6))],
              ),
              child: CustomPaint(
                painter: PagePainter(
                  kind: kind,
                  page: page,
                  images: PhotoCache.instance.images,
                  revision: rev,
                  highlight: hl != null && hl.page == i ? hl.rect : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: AppColors.primaryDeep),
              const SizedBox(height: 2),
              Text(label, style: heading(12.5, weight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}
