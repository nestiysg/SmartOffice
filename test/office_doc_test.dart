import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_office/models/user.dart';
import 'package:smart_office/office/minutes_templates.dart';
import 'package:smart_office/office/office_doc.dart';
import 'package:smart_office/office/page_edits.dart';
import 'package:smart_office/office/page_layout.dart';
import 'package:smart_office/office/page_painter.dart';

Future<void> loadInter() async {
  final loader = FontLoader('Inter');
  for (final w in ['400', '600', '700']) {
    loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Inter-$w.ttf').readAsBytesSync())));
  }
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadInter);

  group('Office JSON from the server', () {
    test('typed lines saved as a JSON array (PHP) are read as a map', () {
      final page = <String, dynamic>{
        'objects': [],
        'lines': [
          {'t': 'first'},
          null,
          {'t': 'third', 'c': '#ff0000'},
        ],
      };
      final lines = pageLines(page);
      expect(lines.keys, ['0', '2']);
      expect(page['lines'], isA<Map<String, dynamic>>());
      expect((lines['2'] as Map)['c'], '#ff0000');
    });

    test('an empty lines array becomes an empty map', () {
      final page = <String, dynamic>{'objects': [], 'lines': []};
      expect(pageLines(page), isEmpty);
    });

    test('counts items like count_kinds() in api/plans.php', () {
      final office = newOffice('A');
      final items = office['items'] as List;
      items.add(newItem(ItemKind.note, 'n1'));
      items.add(newItem(ItemKind.note, 'n2'));
      items.add(newItem(ItemKind.design, 'd1'));
      items.add(newItem(ItemKind.minutes, 'm1')..['meetings'] = [{}, {}, {}]);
      items.add({'id': 'x', 'kind': 'mystery', 'pages': []}); // unknown kinds count as notes
      expect(countKinds(office), {'notes': 3, 'designs': 1, 'minutes': 3, 'calendars': 0});
    });

    test('ids use only characters the server accepts', () {
      for (var i = 0; i < 50; i++) {
        expect(RegExp(r'^[A-Za-z0-9_\-]{1,64}$').hasMatch(newId('wp')), isTrue);
      }
    });
  });

  group('typing on lines', () {
    test('short text stays on its line and keeps the line style', () {
      final page = newPage();
      pageLines(page)['3'] = {'t': 'old', 'c': '#123456', 's': 22, 'b': true};
      typeOnLine(page, 'note', 3, 'hello');
      expect(pageLines(page)['3'], {'t': 'hello', 'c': '#123456', 's': 22, 'b': true});
    });

    test('long text flows onto the next lines and pushes their text along', () {
      final page = newPage();
      pageLines(page)['1'] = {'t': 'already here', 'c': kDefaultInk};
      final long = List.filled(30, 'word').join(' ');
      expect(typeOnLine(page, 'note', 0, long), isTrue);
      final lines = pageLines(page);
      final g = LineGeom.of('note');
      final texts = [for (var i = 0; i < 5; i++) strOf((lines['$i'] as Map?)?['t'])];
      for (final t in texts.where((t) => t.isNotEmpty)) {
        expect(measure(t, g.font, false), lessThanOrEqualTo(g.maxTextW));
      }
      final joined = texts.where((t) => t.isNotEmpty).join(' ');
      expect(joined, '$long already here');
    });

    test('empty text removes the line', () {
      final page = newPage();
      typeOnLine(page, 'minutes', 2, 'x');
      typeOnLine(page, 'minutes', 2, '   ');
      expect(pageLines(page).containsKey('2'), isFalse);
    });

    test('on the last line, text that does not fit is cut and reported', () {
      final page = newPage();
      final last = LineGeom.of('note').ys.length - 1;
      expect(typeOnLine(page, 'note', last, List.filled(40, 'word').join(' ')), isFalse);
    });
  });

  group('blocks, pages and tables', () {
    test('a block that does not fit goes on a new page after the current one', () {
      final item = newItem(ItemKind.note, 'n');
      final first = itemPages(item)[0];
      (first['objects'] as List).add(newTextBox('note', 'x')..['y'] = kPageH - 100);
      final pi = placeBlock(item, 0, [newTextBox('note', 'next')]);
      expect(pi, 1);
      expect(itemPages(item).length, 2);
      expect(numOr(pageObjects(itemPages(item)[1]).single['y'], 0), 50);
    });

    test('a block that fits goes under what is already there', () {
      final item = newItem(ItemKind.note, 'n');
      pageLines(itemPages(item)[0])['4'] = {'t': 'typed'};
      final o = newTextBox('note', 'below');
      expect(placeBlock(item, 0, [o]), 0);
      expect(numOr(o['y'], 0), greaterThan(LineGeom.of('note').ys[4]));
    });

    test('empty text deletes a text box, but template text boxes stay', () {
      final page = newPage();
      final mine = newTextBox('note', 'a');
      final tpl = minutesTextBox('b')..['keep'] = true;
      (page['objects'] as List).addAll([mine, tpl]);
      setObjectText(page, mine, '');
      setObjectText(page, tpl, '');
      expect(pageObjects(page), [tpl]);
      expect(tpl['text'], '');
    });

    test('lists take one item per line', () {
      final page = newPage();
      final list = {'id': 'l', 'type': 'list', 'x': 10, 'y': 10, 'w': 300, 'h': 0, 'items': [], 'fontSize': 16, 'ordered': true};
      (page['objects'] as List).add(list);
      setObjectText(page, list, 'one\n\n two \nthree');
      expect(list['items'], ['one', 'two', 'three']);
    });

    test('rows can be added and removed, keeping the row height', () {
      final t = newTable(0, 0, 600, 3, 4, rowH: 44);
      addRowBelow(t, 1);
      expect((t['cells'] as List).length, 4);
      expect(t['rowH'], [44, 44, 44, 44]);
      expect(((t['cells'] as List)[2] as List).length, 4);
      expect(deleteRow(t, 0), isTrue);
      expect((t['cells'] as List).length, 3);
      final one = newTable(0, 0, 100, 1, 1);
      expect(deleteRow(one, 0), isFalse);
    });

    test('cell labels come from the heading row or the label column', () {
      final t = newTable(0, 0, 600, 3, 2);
      setCell(t, 0, 1, 'Owner');
      expect(cellLabel(t, 2, 1), 'Owner');
      final meta = newTable(0, 0, 600, 1, 4, header: false, labelCols: [0, 2]);
      setCell(meta, 0, 2, 'Time');
      expect(cellLabel(meta, 0, 3), 'Time');
    });
  });

  group('meeting minutes templates', () {
    for (final tpl in kMinutesTemplates) {
      test('${tpl.key} lays out inside the pages', () {
        final item = createMinutesItem('Weekly sync', DateTime(2026, 10, 16, 9, 30), tpl);
        expect(item['kind'], 'minutes');
        expect(item['template'], tpl.key);
        final pages = itemPages(item);
        expect(pages, isNotEmpty);
        for (final p in pages) {
          for (final o in pageObjects(p)) {
            final b = bboxOf(o);
            expect(b.top, greaterThanOrEqualTo(0));
            expect(b.right, lessThanOrEqualTo(kPageW));
            expect(o.containsKey('keepNext'), isFalse);
            expect(o.containsKey('tight'), isFalse);
          }
        }
        final firstText = pageObjects(pages.first).first;
        expect(firstText['fontSize'], 26);
      });
    }
  });

  test('every kind of object paints without errors', () async {
    final page = newPage();
    pageLines(page)['0'] = {'t': 'Typed line', 'c': 'rgb(200, 30, 30)', 's': 20, 'b': true};
    (page['objects'] as List).addAll([
      {
        'id': 'p',
        'type': 'path',
        'tool': 'marker',
        'stroke': '#e0a23e',
        'strokeWidth': 4,
        'points': [
          {'x': 10, 'y': 10},
          {'x': 80, 'y': 60},
        ],
      },
      {
        'id': 'e',
        'type': 'path',
        'tool': 'eraser',
        'strokeWidth': 4,
        'points': [
          {'x': 10, 'y': 10},
        ],
      },
      for (final s in ['rect', 'ellipse', 'triangle', 'star', 'hexagon', 'flow-rect', 'flow-diamond', 'flow-terminal'])
        {'id': s, 'type': s, 'x': 100, 'y': 100, 'w': 80, 'h': 60, 'fill': '#E2F2E8', 'stroke': '#0f241a', 'strokeWidth': 2, 'dash': 'dashed'},
      for (final l in ['line', 'arrow', 'darrow']) {'id': l, 'type': l, 'x1': 10, 'y1': 300, 'x2': 300, 'y2': 340, 'dash': 'dotted'},
      {'id': 'i', 'type': 'icon', 'iconKey': 'pin', 'x': 400, 'y': 400, 'size': 40, 'color': '#1e8e5a'},
      {'id': 'd', 'type': 'dimension', 'x1': 50, 'y1': 600, 'x2': 300, 'y2': 600, 'label': '6.6 cm'},
      {
        'id': 'a',
        'type': 'area',
        'pts': [
          {'x': 400, 'y': 600},
          {'x': 600, 'y': 600},
          {'x': 500, 'y': 700},
        ],
        'label': '12 cm²',
      },
      {'id': 'img', 'type': 'image', 'x': 20, 'y': 800, 'w': 100, 'h': 80, 'src': 'data:image/png;base64,'},
      {'id': 't', 'type': 'text', 'x': 20, 'y': 900, 'w': 200, 'h': 0, 'text': 'Hello', 'fontSize': 18, 'opacity': 0.5},
      newTable(50, 950, 600, 2, 3)
        ..['cells'] = [
          ['Done', 'At risk', 'Blocked'],
          ['a', 'b', 'c'],
        ],
    ]);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    PagePainter(kind: 'design', page: page, images: const {}).paint(canvas, const ui.Size(kPageW / 2, kPageH / 2));
    paintPage(canvas, 'minutes', page..['meetingLabel'] = 'Kick-off · 1 Oct', const {}, forExport: true);
    final img = await recorder.endRecording().toImage(100, 100);
    expect(img.width, 100);
  });

  test('CSS colours are read like the browser does', () {
    expect(parseColor('#fff'), const Color(0xFFFFFFFF));
    expect(parseColor('#1e8e5a'), const Color(0xFF1E8E5A));
    expect(parseColor('#1e8e5a80'), const Color(0x801E8E5A));
    expect(parseColor('rgba(30,142,90,0.5)')!.a, closeTo(0.5, 0.01));
    expect(parseColor('none'), isNull);
  });
}
