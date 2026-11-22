// App Store screenshots of the real screens, with sample data.
//
//   flutter test test/store_screenshots_test.dart --update-goldens \
//     --dart-define=STORE_SHOTS=store/raw
//
// Writes store/raw/{iphone,iphone-large}/NN-name.png (skipped without STORE_SHOTS).
// store/frame.py then adds the captions.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_office/api/api_client.dart';
import 'package:smart_office/app/theme.dart';
import 'package:smart_office/models/user.dart';
import 'package:smart_office/modules/calendar/calendar_page.dart';
import 'package:smart_office/modules/editor/item_editor_page.dart';
import 'package:smart_office/modules/home/home_shell.dart';
import 'package:smart_office/modules/minutes/meeting_wizard_page.dart';
import 'package:smart_office/modules/minutes/share_minutes_page.dart';
import 'package:smart_office/modules/office/office_page.dart';
import 'package:smart_office/modules/office/office_session.dart';
import 'package:smart_office/office/calc.dart';
import 'package:smart_office/office/calendar_doc.dart';
import 'package:smart_office/office/drawing.dart';
import 'package:smart_office/office/minutes_share.dart';
import 'package:smart_office/office/minutes_templates.dart';
import 'package:smart_office/office/office_doc.dart';
import 'package:smart_office/record/nestiy_record_page.dart';
import 'package:smart_office/services/auth_service.dart';
import 'package:smart_office/services/calendar_api.dart';
import 'package:smart_office/services/holiday_api.dart';
import 'package:smart_office/services/minutes_api.dart';
import 'package:smart_office/services/office_api.dart';
import 'package:smart_office/services/theme_controller.dart';

import 'calendar_test.dart' show FakeCalendarApi, FakeHolidayApi;
import 'screens_test.dart' show FakeMinutesApi, loadFonts;

const _out = String.fromEnvironment('STORE_SHOTS');

class _StoreOfficeApi extends OfficeApi {
  _StoreOfficeApi() : super(ApiClient());
  int _t = 1000;

  @override
  Future<List<OfficeSummary>> list() async => [
    OfficeSummary(id: 'wp_1', name: 'Head office', itemCount: 6, sizeBytes: 2400000, updatedAt: DateTime(2026, 10, 16)),
    OfficeSummary(id: 'wp_2', name: 'Client projects', itemCount: 4, sizeBytes: 1300000, updatedAt: DateTime(2026, 10, 14)),
    OfficeSummary(id: 'wp_3', name: 'New office fit-out', itemCount: 3, sizeBytes: 3100000, updatedAt: DateTime(2026, 10, 9)),
    OfficeSummary(id: 'wp_4', name: 'Home & family', itemCount: 2, sizeBytes: 600000, updatedAt: DateTime(2026, 9, 28)),
  ];

  final _docs = <String, Map<String, dynamic>>{};

  @override
  Future<LoadedOffice> get(String id) async => LoadedOffice(
    _docs.putIfAbsent(id, () {
      final o = switch (id) {
        'wp_1' => _sampleOffice(),
        'wp_2' => newOffice(
          'Client projects',
        )..['items'] = [createMinutesItem('Client kick-off — Acme', DateTime(2026, 10, 9, 14), kMinutesTemplates[1]), newItem(ItemKind.note, 'Acme brief')],
        'wp_3' => newOffice('New office fit-out')..['items'] = [_sampleDesign()..['name'] = 'Pantry layout'],
        _ => newOffice('Home & family')..['items'] = [newItem(ItemKind.note, 'Weekend plans')],
      };
      o['id'] = id;
      return o;
    }),
    5,
  );

  @override
  Future<SaveResult> save(Map<String, dynamic> office, {int? baseUpdatedAt}) async => SaveResult(++_t, null);
}

/// The devices App Store Connect asks for (the app is iPhone only): (folder, logical size, pixel ratio, safe area).
const _devices = [
  ('iphone', Size(402, 874), 3.0, EdgeInsets.only(top: 62, bottom: 34)), // Dynamic Island, medium → 1206 × 2622 (required)
  ('iphone-large', Size(440, 956), 3.0, EdgeInsets.only(top: 62, bottom: 34)), // Dynamic Island, large → 1320 × 2868
];

/* ---------------- sample data ---------------- */

List<Map<String, dynamic>> _tables(Map<String, dynamic> item) => itemPages(item).expand(pageObjects).where((o) => o['type'] == 'table').toList();

Map<String, dynamic> _sampleMinutes() {
  final m = createMinutesItem('Weekly team sync', DateTime(2026, 10, 16, 9, 30), kMinutesTemplates.first);
  final t = _tables(m);
  final meta = t[0]['cells'] as List;
  meta[1] = ['Location', 'Room 4.02', 'Meeting type', 'Weekly'];
  meta[2] = ['Chair / facilitator', 'Ann Lee', 'Minutes taken by', 'Ann Lee'];
  final people = t[1]['cells'] as List;
  people[1] = ['Ann Lee', 'Project manager', 'ann@example.com', 'Present'];
  people[2] = ['Bo Tan', 'Designer', 'bo@example.com', 'Present'];
  people[3] = ['Chloe Ng', 'Finance', 'chloe@example.com', 'Present'];
  people[4] = ['David Lim', 'Sales', 'david@example.com', 'Apologies'];
  final agenda = t[2]['cells'] as List;
  agenda[1] = ['1', 'Office move timeline', 'Ann Lee', '10 min'];
  agenda[2] = ['2', 'Q4 budget review', 'Chloe Ng', '15 min'];
  agenda[3] = ['3', 'Client launch event', 'Bo Tan', '15 min'];
  final decisions = t[3]['cells'] as List;
  decisions[1] = ['1', 'Move to the new office on 14 Dec', 'All', 'Agreed'];
  decisions[2] = ['2', 'Q4 budget approved', 'Chloe Ng', 'Approved'];
  final actions = t[4]['cells'] as List;
  actions[1] = ['1', 'Book movers for the office move', 'Ann Lee', '24 Oct', 'In progress'];
  actions[2] = ['2', 'Send the venue shortlist', 'Bo Tan', '28 Oct', 'Not started'];
  actions[3] = ['3', 'Update the Q4 forecast', 'Chloe Ng', '30 Oct', 'Not started'];
  final notes = itemPages(m).expand(pageObjects).firstWhere((o) => o['type'] == 'text' && strOf(o['text']).isEmpty);
  notes['text'] =
      'Office move: fit-out is on track, keys on 7 Dec.\n'
      'Budget: approved for Q4, travel trimmed by 10%.\n'
      'Launch event: 3 venues to compare; aim for 60 guests.';
  return m;
}

Map<String, dynamic> _sampleNote() {
  final note = newItem(ItemKind.note, 'Site visit — new office');
  final page = itemPages(note)[0];
  final lines = pageLines(page);
  void line(int i, String t, {String c = '#0f241a', bool b = false, double? s}) => lines['$i'] = {'t': t, 'c': c, 'b': ?(b ? true : null), 's': ?s};
  line(0, 'Site visit — Level 12, Marina One', c: '#0C3A2B', b: true, s: 24);
  line(1, 'Thu 15 Oct · with Bo and the landlord', c: '#5C7568');
  line(3, 'Great natural light on the east side ☀️');
  line(4, 'Meeting room fits 10 people');
  line(5, 'Need 2 more power points by the window', c: '#d6453d');
  final objs = page['objects'] as List;
  // highlight line 5
  final hl = newStroke('marker', '#ffd43b', 22, const Offset(80, 70 + 34 * 5 - 16));
  addStrokePoint(hl, const Offset(470, 70 + 34 * 5 - 16));
  objs.add(hl);
  // a circled tick next to line 4
  final tick = newStroke('pen', '#1e8e5a', 4, const Offset(420, 70 + 34 * 4 - 18));
  for (final p in const [Offset(432, 70 + 34 * 4 - 6), Offset(458, 70 + 34 * 4 - 34)]) {
    addStrokePoint(tick, p);
  }
  objs.add(tick);
  final todo = newList('note', ['Measure the pantry', 'Check the internet line', 'Photos for the team'], ordered: true, style: 'decimal')
    ..['y'] = 70.0 + 34 * 7 - 30;
  objs.add(todo);
  final table = newInsertTable('note', 4, 3)..['y'] = 70.0 + 34 * 12;
  table['cells'] = [
    ['Room', 'Size', 'Seats'],
    ['Meeting room', '24 m²', '10'],
    ['Open office', '96 m²', '18'],
    ['Pantry', '15 m²', '6'],
  ];
  objs.add(table);
  final star = newShape(ShapeKind.ellipse, const Offset(78, 70 + 34 * 19), const Offset(330, 70 + 34 * 21.5), color: '#7b4fd6', width: 3);
  objs.add(star);
  final txt = <String, dynamic>{
    'id': newId('text'),
    'type': 'text',
    'x': 100.0,
    'y': 70.0 + 34 * 19 + 22,
    'w': 220.0,
    'h': 40.0,
    'text': 'Sign the lease by 1 Nov!',
    'fontSize': 18,
    'color': '#7b4fd6',
    'bold': true,
  };
  objs.add(txt);
  return note;
}

Map<String, dynamic> _sampleDesign() {
  final d = newItem(ItemKind.design, 'New office floor plan')..['measureScale'] = 100;
  final objs = itemPages(d)[0]['objects'] as List;
  Map<String, dynamic> room(double x, double y, double w, double h, String fill) =>
      newShape(ShapeKind.rect, Offset(x, y), Offset(x + w, y + h), color: '#0f241a', width: 3, fill: fill);
  objs
    ..add(room(80, 120, 380, 300, 'rgba(116,192,252,0.18)'))
    ..add(room(460, 120, 250, 300, 'rgba(140,233,154,0.22)'))
    ..add(room(80, 420, 630, 260, 'rgba(255,212,59,0.16)'));
  Map<String, dynamic> label(String t, double x, double y) => {
    'id': newId('text'),
    'type': 'text',
    'x': x,
    'y': y,
    'w': 220.0,
    'h': 30.0,
    'text': t,
    'fontSize': 18,
    'color': '#0f241a',
    'bold': true,
  };
  objs
    ..add(label('Open office', 200, 250))
    ..add(label('Meeting room', 520, 180))
    ..add(label('Pantry & lounge', 330, 520));
  final sc = scaleOf(d);
  objs
    ..add(newDimension(const Offset(80, 90), const Offset(460, 90), sc))
    ..add(newDimension(const Offset(740, 120), const Offset(740, 420), sc))
    ..add(newArea(const [Offset(460, 120), Offset(710, 120), Offset(710, 420), Offset(460, 420)], sc));
  final area = (objs.last as Map)['label'] as String;
  final calc = newCalcBox('design', 'Cost to carpet', '${area.split(' ').first} × 45')
    ..['x'] = 80.0
    ..['y'] = 720.0;
  objs.add(calc);
  return d;
}

Map<String, dynamic> _sampleCalendar() {
  final cal = newCalendarItem('Team calendar');
  setHolidays(cal, enabled: true, country: 'SG', countryName: 'Singapore');
  setHolidayYear(cal, 2026, [
    {'date': '2026-11-08', 'name': 'Deepavali'},
    {'date': '2026-12-25', 'name': 'Christmas Day'},
  ]);
  void ev(String title, String date, {String start = '', String end = '', String color = 'coral', String endDate = '', String loc = ''}) {
    final e = newEvent(day: dayOf(date), title: title)
      ..['allDay'] = start.isEmpty
      ..['start'] = start.isEmpty ? '09:00' : start
      ..['end'] = end.isEmpty ? '10:00' : end
      ..['endDate'] = endDate
      ..['color'] = color
      ..['location'] = loc;
    (calendarOf(cal)['events'] as List).add(e);
  }

  final now = DateTime.now();
  String inDays(int d) => DateFormat('yyyy-MM-dd').format(now.add(Duration(days: d)));
  ev('Weekly team sync', inDays(2), start: '09:30', end: '10:30', color: 'teal', loc: 'Room 4.02');
  ev('Client launch event', inDays(6), start: '18:00', end: '21:00', color: 'pink', loc: 'The Glasshouse');
  ev('Weekly team sync', '2026-12-01', start: '09:30', end: '10:30', color: 'teal', loc: 'Room 4.02');
  ev('Weekly team sync', '2026-12-08', start: '09:30', end: '10:30', color: 'teal', loc: 'Room 4.02');
  ev('Weekly team sync', '2026-12-15', start: '09:30', end: '10:30', color: 'teal', loc: 'New office');
  ev('Office move', '2026-12-12', endDate: '2026-12-14', color: 'lavender');
  ev('Client launch event', '2026-12-04', start: '18:00', end: '21:00', color: 'pink', loc: 'The Glasshouse');
  ev('Task: Book movers', '2026-12-02', color: 'amber');
  ev('Team Christmas lunch', '2026-12-23', start: '12:30', end: '14:30', color: 'mint', loc: 'Lau Pa Sat');
  ev('Year-end review', '2026-12-18', start: '15:00', end: '16:00', color: 'coral');
  return cal;
}

Map<String, dynamic> _sampleOffice() {
  final office = newOffice('Head office');
  final minutes = _sampleMinutes();
  final key = collectMinutes(minutes).tasks.first.key;
  minutes['supportReports'] = {
    key: {
      'markdown':
          '## Next steps for the office move\n\n'
          '**Goal:** movers booked by **24 Oct**, move on **12–14 Dec**.\n\n'
          '### Steps\n'
          '1. Ask 3 moving companies for a quote (volume: ~25 desks, 6 cabinets).\n'
          '2. Compare insurance, timing and weekend availability.\n'
          '3. Book the best one and pay the deposit.\n'
          '4. Share the packing list with the team.\n\n'
          '### Email to send\n'
          '> Hi, we are moving our office of 25 people on 12 Dec from Raffles Place to Marina One. '
          'Could you send a quote including packing crates and insurance?\n\n'
          '*Sent to ann@example.com*',
      'html': '',
      'sentTo': 'ann@example.com',
      'at': DateTime(2026, 10, 16, 11).millisecondsSinceEpoch,
    },
  };
  (office['items'] as List)
    ..add(minutes)
    ..add(_sampleNote())
    ..add(_sampleDesign())
    ..add(_sampleCalendar())
    ..add(newItem(ItemKind.note, 'Ideas for the launch event'))
    ..add(createMinutesItem('Client kick-off — Acme', DateTime(2026, 10, 9, 14), kMinutesTemplates[1]));
  return office;
}

/* ---------------- capture ---------------- */

void main() {
  setUpAll(loadFonts);

  for (final (folder, size, dpr, safe) in _devices) {
    late AuthService auth;

    setUp(() async {
      Get.reset();
      SharedPreferences.setMockInitialValues({});
      AppColors.dark = false;
      await Get.put(ThemeController()).init();
      auth = AuthService(ApiClient());
      auth.user.value = AppUser(
        id: 1,
        email: 'ann@example.com',
        name: 'Ann Lee',
        role: 'user',
        mustChangePassword: false,
        country: 'SG',
        // no plan or price in store screenshots (App Store guideline 2.3.7)
        plan: Plan.fromJson({'id': 'team', 'name': 'Team', 'paid': true, 'unlimited': true}),
      );
      Get.put<OfficeApi>(_StoreOfficeApi());
      Get.put<MinutesApi>(FakeMinutesApi());
      Get.put<HolidayApi>(FakeHolidayApi());
      Get.put<CalendarApi>(FakeCalendarApi());
      Get.put(auth);
    });

    Future<void> pump(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = size * dpr;
      tester.view.devicePixelRatio = dpr;
      tester.view.padding = FakeViewPadding(top: safe.top * dpr, bottom: safe.bottom * dpr);
      tester.view.viewPadding = FakeViewPadding(top: safe.top * dpr, bottom: safe.bottom * dpr);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(GetMaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: home));
      await tester.pumpAndSettle();
    }

    Future<void> shot(WidgetTester tester, String name) async {
      await tester.runAsync(() async {
        for (final e in tester.allElements.where((e) => e.widget is Image).toList()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pumpAndSettle();
      await expectLater(find.byType(GetMaterialApp), matchesGoldenFile('$_out/$folder/$name.png'));
    }

    OfficeSession sessionFor(WidgetTester tester, Map<String, dynamic> office) => Get.find<OfficeSession>(tag: office['id'] as String);

    group(folder, skip: _out.isEmpty, () {
      testWidgets('01 home', (tester) async {
        await pump(tester, const HomeShell());
        await shot(tester, '01-home');
      });

      testWidgets('02 notes', (tester) async {
        await pump(tester, const HomeShell());
        await tester.tap(find.byKey(const ValueKey('tab-notes')));
        await tester.pumpAndSettle();
        await shot(tester, '02-notes');
      });

      testWidgets('03 minutes wizard', (tester) async {
        final office = _sampleOffice();
        await pump(tester, OfficePage(office: office, serverUpdatedAt: 5, openItemId: officeItems(office).first['id'] as String));
        final minutes = officeItems(office).first;
        Get.to(() => MeetingWizardPage(session: sessionFor(tester, office), itemId: minutes['id'] as String));
        await tester.pumpAndSettle();
        await tester.dragUntilVisible(find.text('6. Action items'), find.byType(ListView).first, const Offset(-150, 0));
        await tester.pumpAndSettle();
        await tester.tap(find.text('6. Action items'));
        await tester.pumpAndSettle();
        await shot(tester, '03-minutes-wizard');
        await tester.pump(const Duration(seconds: 4));
      });

      testWidgets('04 share minutes', (tester) async {
        final office = _sampleOffice();
        await pump(tester, OfficePage(office: office, serverUpdatedAt: 5, openItemId: officeItems(office).first['id'] as String));
        final minutes = officeItems(office).first;
        Get.to(() => ShareMinutesPage(session: sessionFor(tester, office), itemId: minutes['id'] as String));
        await tester.pumpAndSettle();
        await shot(tester, '04-share-minutes');
        await tester.pump(const Duration(seconds: 3));
      });

      testWidgets('05 nestiy record', (tester) async {
        await pump(tester, const HomeShell());
        await tester.tap(find.byKey(const ValueKey('tab-minutes')));
        await tester.pumpAndSettle();
        askWhoIsTalking('Good morning everyone. Shall we start with the launch budget?', suggestion: 'Person 1');
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const ValueKey('who-name')), 'Priya');
        await tester.pumpAndSettle();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await shot(tester, '05-nestiy-record');
      });

      testWidgets('06 calendar', (tester) async {
        final office = _sampleOffice();
        await pump(tester, OfficePage(office: office, serverUpdatedAt: 5, openItemId: officeItems(office).first['id'] as String));
        final cal = officeItems(office).firstWhere((i) => i['kind'] == 'calendar');
        Get.to(() => CalendarPage(session: sessionFor(tester, office), itemId: cal['id'] as String, today: DateTime(2026, 12, 25)));
        await tester.pumpAndSettle();
        await shot(tester, '06-calendar');
        await tester.pump(const Duration(seconds: 3));
      });

      testWidgets('07 note', (tester) async {
        final office = _sampleOffice();
        await pump(tester, OfficePage(office: office, serverUpdatedAt: 5, openItemId: officeItems(office).first['id'] as String));
        final note = officeItems(office)[1];
        Get.to(() => ItemEditorPage(session: sessionFor(tester, office), itemId: note['id'] as String));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pen'));
        await tester.pumpAndSettle();
        await shot(tester, '07-note');
        await tester.pump(const Duration(seconds: 3));
      });

      testWidgets('08 design', (tester) async {
        final office = _sampleOffice();
        await pump(tester, OfficePage(office: office, serverUpdatedAt: 5, openItemId: officeItems(office).first['id'] as String));
        final design = officeItems(office)[2];
        Get.to(() => ItemEditorPage(session: sessionFor(tester, office), itemId: design['id'] as String));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Measure'));
        await tester.pumpAndSettle();
        await shot(tester, '08-design');
        await tester.pump(const Duration(seconds: 3));
      });

      testWidgets('09 dark', (tester) async {
        Get.find<ThemeController>().set(ThemeChoice.dark);
        await pump(tester, const HomeShell());
        await shot(tester, '09-dark');
        Get.find<ThemeController>().set(ThemeChoice.light);
      });
    });
  }
}
