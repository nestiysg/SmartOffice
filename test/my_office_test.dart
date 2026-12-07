
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_office/api/api_client.dart';
import 'package:smart_office/app/theme.dart';
import 'package:smart_office/models/user.dart';
import 'package:smart_office/modules/home/home_shell.dart';
import 'package:smart_office/modules/home/items_tab.dart';
import 'package:smart_office/modules/office/office_page.dart';
import 'package:smart_office/office/calendar_doc.dart';
import 'package:smart_office/office/event_files.dart';
import 'package:smart_office/office/office_doc.dart';
import 'package:smart_office/office/page_edits.dart';
import 'package:smart_office/office/page_layout.dart';
import 'package:smart_office/services/app_prefs.dart';
import 'package:smart_office/services/auth_service.dart';
import 'package:smart_office/services/holiday_api.dart';
import 'package:smart_office/services/library.dart';
import 'package:smart_office/services/office_api.dart';
import 'package:smart_office/services/theme_controller.dart';

import 'calendar_test.dart' show FakeHolidayApi;
import 'screens_test.dart' show expectNoSalesWords, freePlan, loadFonts, shot;

Map<String, dynamic> _note(String id, String name, List<String> lines, int updated) {
  final it = newItem(ItemKind.note, name)
    ..['id'] = id
    ..['updatedAt'] = updated;
  final page = itemPages(it).first;
  for (var i = 0; i < lines.length; i++) {
    if (lines[i].isNotEmpty) setLineText(page, i, lines[i]);
  }
  return it;
}

class _Offices extends OfficeApi {
  _Offices() : super(ApiClient());

  final docs = {
    'wp_1': newOffice('Head office')
      ..['id'] = 'wp_1'
      ..['items'] = [
        _note('n_plan', 'Launch notes', ['Goals for Q1', '', 'Hire two people'], 200),
        _note('n_old', 'Old ideas', ['Coffee machine'], 100),
        newItem(ItemKind.design, 'Floor layout')..['id'] = 'd_floor',
        newCalendarItem('Team')..['id'] = 'cal_team',
      ],
    'wp_2': newOffice('Client projects')
      ..['id'] = 'wp_2'
      ..['items'] = [
        _note('n_acme', 'Acme brief', ['Brief from Acme'], 300),
      ],
  };

  @override
  Future<List<OfficeSummary>> list() async => [
    OfficeSummary(id: 'wp_1', name: 'Head office', itemCount: 4, sizeBytes: 1000, updatedAt: DateTime(2026, 11, 10)),
    OfficeSummary(id: 'wp_2', name: 'Client projects', itemCount: 1, sizeBytes: 1000, updatedAt: DateTime(2026, 11, 1)),
  ];

  @override
  Future<LoadedOffice> get(String id) async => LoadedOffice(docs[id]!, 5);

  @override
  Future<SaveResult> save(Map<String, dynamic> office, {int? baseUpdatedAt}) async => SaveResult(6, null);
}

void main() {
  setUpAll(loadFonts);

  group('notes: empty lines and Copy all', () {
    test('an empty line moves the lines below down, and onto a new page at the bottom', () {
      final count = LineGeom.of('note').ys.length;
      final it = newItem(ItemKind.note, 'N');
      final page = itemPages(it).first;
      for (var i = 0; i < count; i++) {
        setLineText(page, i, 'line $i');
      }
      insertBlankLine(it, 'note', 0, 1);
      expect(strOf(pageLines(page)['0']['t']), 'line 0');
      expect(pageLines(page)['1'], isNull); // the new empty line
      expect(strOf(pageLines(page)['2']['t']), 'line 1');
      // the last line didn't fit: it starts a new page
      expect(itemPages(it).length, 2);
      expect(strOf(pageLines(itemPages(it)[1])['0']['t']), 'line ${count - 1}');

      // again: the next page's lines move down too
      insertBlankLine(it, 'note', 0, 0);
      expect(itemPages(it).length, 2);
      expect(strOf(pageLines(itemPages(it)[1])['0']['t']), 'line ${count - 2}');
      expect(strOf(pageLines(itemPages(it)[1])['1']['t']), 'line ${count - 1}');
    });

    test('typing past the end of a line puts the rest on a new line; the writing below moves down', () {
      final it = _note('n', 'N', ['First', 'Second line stays', 'Third line stays'], 1);
      final long = List.filled(30, 'word').join(' ');
      typeOnLineShifting(it, 'note', 0, 0, long);
      final lines = pageLines(itemPages(it).first);
      final words = [for (var i = 0; i < 6; i++) lines['$i'] is Map ? strOf((lines['$i'] as Map)['t']) : ''];
      expect(words[0], startsWith('word'));
      expect(words[1], startsWith('word')); // the rest of the long text
      expect(words.contains('Second line stays'), isTrue);
      expect(words.contains('Third line stays'), isTrue);
      expect(words.indexOf('Second line stays'), lessThan(words.indexOf('Third line stays')));
      // nothing was lost: all 30 words are there
      expect(words.join(' ').split(' ').where((w) => w == 'word').length, 30);

      // at the bottom of a page the rest goes to the top of the next page
      final count = LineGeom.of('note').ys.length;
      final it2 = newItem(ItemKind.note, 'N2');
      setLineText(itemPages(it2).first, count - 1, 'x');
      typeOnLineShifting(it2, 'note', 0, count - 1, long);
      expect(itemPages(it2).length, 2);
      expect(strOf(pageLines(itemPages(it2)[1])['0']['t']), startsWith('word'));
    });

    test('several lines move together, copy and delete', () {
      final it = _note('n', 'N', ['A', 'B', 'C', 'D', '', 'F'], 1);
      final page = itemPages(it).first;
      String at(int i) => pageLines(page)['$i'] is Map ? strOf((pageLines(page)['$i'] as Map)['t']) : '';
      expect(linesText(page, 1, 3), 'B\nC\nD');
      expect(linesText(page, 3, 5), 'D\n\nF'); // empty lines kept
      // B..C down one: D comes up above them
      expect(moveLineBlock(page, 'note', 1, 2, 1), isTrue);
      expect([for (var i = 0; i < 6; i++) at(i)], ['A', 'D', 'B', 'C', '', 'F']);
      // and up again
      expect(moveLineBlock(page, 'note', 2, 3, -1), isTrue);
      expect([for (var i = 0; i < 6; i++) at(i)], ['A', 'B', 'C', 'D', '', 'F']);
      // not past the top
      expect(moveLineBlock(page, 'note', 0, 1, -1), isFalse);
      // delete B..C: the lines below move up
      deleteLineBlock(page, 'note', 1, 2);
      expect([for (var i = 0; i < 4; i++) at(i)], ['A', 'D', '', 'F']);
    });

    test('paste puts lines in and moves the others down; points and numbers turn on and off', () {
      final it = _note('n', 'N', ['A', 'B'], 1);
      final page = itemPages(it).first;
      List<String> lines(int n) => [for (var i = 0; i < n; i++) pageLines(page)['$i'] is Map ? strOf((pageLines(page)['$i'] as Map)['t']) : ''];
      final r = pasteLines(it, 'note', 0, 1, 'x\n\ny\n');
      expect(lines(5), ['A', 'x', '', 'y', 'B']);
      expect((r.from, r.to), (1, 3));
      expect(writtenRange(page), (from: 0, to: 4));
      // points: written lines get "• ", the empty line stays empty
      setLinesList(it, 'note', 0, 0, 4, numbered: false);
      expect(lines(5), ['• A', '• x', '', '• y', '• B']);
      // numbers replace the points, counting only written lines
      setLinesList(it, 'note', 0, 0, 4, numbered: true);
      expect(lines(5), ['1. A', '2. x', '', '3. y', '4. B']);
      // numbers again: back to plain lines
      setLinesList(it, 'note', 0, 0, 4, numbered: true);
      expect(lines(5), ['A', 'x', '', 'y', 'B']);
      // a pasted line too long for one line wraps onto the next; nothing below is lost
      pasteLines(it, 'note', 0, 0, List.filled(30, 'word').join(' '));
      final all = lines(10);
      final a = all.indexOf('A');
      expect(a, greaterThan(1)); // the long line took more than one line
      expect(all.sublist(0, a).every((l) => l.startsWith('word')), isTrue);
      expect(all.sublist(a, a + 5), ['A', 'x', '', 'y', 'B']);
      expect(stripListMark('12) Item'), 'Item');
    });

    test('Copy all gives every line in order, with the empty lines between', () {
      final it = _note('n', 'N', ['Goals', '', 'Hire two people'], 1);
      expect(itemPlainText(it), 'Goals\n\nHire two people');
      insertBlankLine(it, 'note', 0, 0);
      expect(itemPlainText(it), 'Goals\n\nHire two people'); // leading empty lines aren't copied
    });
  });

  group('rescheduled events', () {
    test('each date keeps its own colour; files stay with their date', () {
      final cal = newCalendarItem('Team');
      final first = newEvent(day: DateTime(2026, 11, 16))..['title'] = 'Review';
      addEventFile(first, name: 'agenda.pdf', type: 'application/pdf', bytes: Uint8List.fromList([1, 2, 3]));
      (calendarOf(cal)['events'] as List).add(first);
      final second = rescheduledCopy(first, DateTime(2026, 11, 20));
      (calendarOf(cal)['events'] as List).add(second);
      linkReschedule(first, second);
      expect(eventFiles(second), isEmpty);
      expect(eventFiles(first).single['name'], 'agenda.pdf');
      expect(eventFileBytes(eventFiles(first).single), [1, 2, 3]);

      setEventStatus(second, EventStatus.done);
      expect(eventColor(cal, first), kRescheduledColor);
      expect(eventColor(cal, second), kDoneColor);

      expect(eventFileProblem(first, kMaxEventFileBytes + 1), isNotNull);
      expect(eventFileProblem(first, 10), isNull);
      removeEventFile(first, strOf(eventFiles(first).single['id']));
      expect(first.containsKey('files'), isFalse);
    });
  });

  group('tabs', () {
    setUp(() async {
      Get.reset();
      AppColors.dark = false;
      SharedPreferences.setMockInitialValues({});
      await AppPrefs.init();
      await Get.put(ThemeController()).init();
      final auth = AuthService(ApiClient());
      auth.user.value = AppUser(id: 1, email: 'ann@example.com', name: 'Ann', role: 'user', mustChangePassword: false, plan: freePlan(), country: 'SG');
      Get.put(auth);
      Get.put<OfficeApi>(_Offices());
      Get.put<HolidayApi>(FakeHolidayApi());
    });

    Future<void> pump(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await Library.instance.reload();
      await tester.pumpWidget(GetMaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: home));
      await tester.pumpAndSettle();
    }

    testWidgets('bottom tabs: Calendar, Minutes, Notes, Design and Me, with New Office on top', (tester) async {
      await pump(tester, const HomeShell());
      for (final t in ['Calendar', 'Minutes', 'Notes', 'Design', 'Me']) {
        expect(find.descendant(of: find.byKey(ValueKey('tab-${{'Me': 'account'}[t] ?? t.toLowerCase()}')), matching: find.text(t)), findsOneWidget);
      }
      expect(find.text('Offices'), findsNothing);
      expect(find.byKey(const ValueKey('header-new-office')), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('tab-notes')));
      await tester.pumpAndSettle();
      expect(AppPrefs.get(AppPrefs.lastTabKey), 'notes');
      expect(find.byKey(const ValueKey('header-new-office')).hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
    });

    testWidgets('the Notes tab shows only the picked Office’s notes', (tester) async {
      await pump(tester, const ItemsTab(kind: ItemKind.note));
      expect(find.text('Head office'), findsOneWidget);
      expect(find.text('Launch notes'), findsOneWidget);
      expect(find.text('Old ideas'), findsOneWidget);
      expect(find.text('Floor layout'), findsNothing); // a design
      expect(find.text('Team'), findsNothing); // a calendar
      // last changed first
      expect(tester.getTopLeft(find.text('Launch notes')).dy, lessThan(tester.getTopLeft(find.text('Old ideas')).dy));
      await shot(tester, 'notes_tab');
      expectNoSalesWords(tester);

      await tester.enterText(find.byKey(const ValueKey('note-search')), 'coffee');
      await tester.pumpAndSettle();
      expect(find.text('Launch notes'), findsNothing);
      expect(find.text('Old ideas'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('note-search')), '');

      await tester.tap(find.byKey(const ValueKey('note-office-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Client projects').last);
      await tester.pumpAndSettle();
      expect(find.text('Acme brief'), findsOneWidget);
      expect(find.text('Launch notes'), findsNothing);
      expect(AppPrefs.get('smartoffice-note-office'), 'wp_2');
    });

    testWidgets('a note has Select lines, with Copy, Up, Down, Delete and Done', (tester) async {
      final office = (Get.find<OfficeApi>() as _Offices).docs['wp_1']!;
      await pump(tester, OfficePage(office: office, serverUpdatedAt: 5, openItemId: 'n_plan'));
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('editor-select-lines')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('select-lines-bar')), findsOneWidget);
      for (final b in ['Copy', 'Cut', 'Paste', 'Points', 'Numbers', 'Up', 'Down', 'Delete', 'All', 'Done']) {
        expect(find.descendant(of: find.byKey(const ValueKey('select-lines-bar')), matching: find.text(b)), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('select-done')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('select-lines-bar')), findsNothing);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('Select in a note: All, Points, Cut, Paste and Undo', (tester) async {
      final office = (Get.find<OfficeApi>() as _Offices).docs['wp_1']!;
      String clip = '';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') clip = (call.arguments as Map)['text'] as String;
        if (call.method == 'Clipboard.getData') return {'text': clip};
        return null;
      });
      await pump(tester, OfficePage(office: office, serverUpdatedAt: 5, openItemId: 'n_plan'));
      await tester.tap(find.byKey(const ValueKey('editor-select')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('select-all')));
      await tester.pumpAndSettle();
      expect(find.text('3 lines selected'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sel-bullets')));
      await tester.pumpAndSettle();
      final note = officeItems(office).firstWhere((i) => i['id'] == 'n_plan');
      final page = itemPages(note).first;
      String at(int i) => pageLines(page)['$i'] is Map ? strOf((pageLines(page)['$i'] as Map)['t']) : '';
      expect([at(0), at(1), at(2)], ['• Goals for Q1', '', '• Hire two people']);
      // cut: copied, and the lines are gone
      await tester.tap(find.byKey(const ValueKey('sel-cut')));
      await tester.pumpAndSettle();
      expect(clip, '• Goals for Q1\n\n• Hire two people');
      expect(writtenRange(itemPages(note).first), isNull);
      // paste puts them back
      await tester.tap(find.byKey(const ValueKey('sel-paste')));
      await tester.pumpAndSettle();
      String at2(int i) => pageLines(itemPages(note).first)['$i'] is Map ? strOf((pageLines(itemPages(note).first)['$i'] as Map)['t']) : '';
      expect([at2(0), at2(1), at2(2)], ['• Goals for Q1', '', '• Hire two people']);
      // undo takes the paste away again
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(writtenRange(itemPages(note).first), isNull);
      await tester.tap(find.byKey(const ValueKey('select-done')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('select-lines-bar')), findsNothing);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('the Design tab shows only designs', (tester) async {
      await pump(tester, const ItemsTab(kind: ItemKind.design));
      expect(find.text('Floor layout'), findsOneWidget);
      expect(find.text('Launch notes'), findsNothing);
      expect(find.byTooltip('New design'), findsOneWidget);
    });
  });
}
