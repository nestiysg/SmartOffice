import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:smart_office/api/api_client.dart';
import 'package:smart_office/app/theme.dart';
import 'package:smart_office/models/user.dart';
import 'package:smart_office/main.dart' show AuthGate;
import 'package:smart_office/modules/account/account_page.dart';
import 'package:smart_office/modules/auth/login_page.dart';
import 'package:smart_office/modules/editor/item_editor_page.dart';
import 'package:smart_office/modules/minutes/meeting_wizard_page.dart';
import 'package:smart_office/modules/office/office_page.dart';
import 'package:smart_office/modules/office/office_session.dart';
import 'package:smart_office/modules/offices/offices_page.dart';
import 'package:smart_office/office/calendar_doc.dart';
import 'package:smart_office/office/minutes_templates.dart';
import 'package:smart_office/office/office_doc.dart';
import 'package:smart_office/services/auth_service.dart';
import 'package:smart_office/services/minutes_api.dart';
import 'package:smart_office/services/office_api.dart';
import 'package:smart_office/services/theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_office/modules/minutes/share_minutes_page.dart';
import 'package:smart_office/modules/minutes/ask_nestiy_sheet.dart';
import 'package:smart_office/office/minutes_share.dart';

/// Stands in for the server: keeps saves in memory.
class FakeOfficeApi extends OfficeApi {
  FakeOfficeApi() : super(ApiClient());
  final saved = <Map<String, dynamic>>[];
  int _t = 1000;

  @override
  Future<List<OfficeSummary>> list() async => [
    OfficeSummary(id: 'wp_1', name: 'Head office', itemCount: 3, sizeBytes: 52000, updatedAt: DateTime(2026, 10, 15)),
    OfficeSummary(id: 'wp_2', name: 'Client projects', itemCount: 1, sizeBytes: 8000, updatedAt: DateTime(2026, 10, 2)),
  ];

  @override
  Future<SaveResult> save(Map<String, dynamic> office, {int? baseUpdatedAt}) async {
    saved.add(office);
    return SaveResult(++_t, null);
  }
}

/// Stands in for minutes.php: records what would be emailed.
class FakeMinutesApi extends MinutesApi {
  FakeMinutesApi() : super(ApiClient());
  final calls = <String>[];

  @override
  Future<MinutesCaps> capabilities() async => const MinutesCaps(email: true, support: true);

  @override
  Future<SupportReport> support({
    required String title,
    required String meetingDate,
    required String task,
    required String owner,
    required String email,
    required String due,
    required String context,
    String question = '',
  }) async {
    calls.add('support:$task');
    return SupportReport('## Plan\n\n1. Call three movers.', '', email.isEmpty ? null : email);
  }

  @override
  Future<({List<String> sent, List<String> failed})> sendMinutes({
    required String title,
    required String meetingDate,
    required String filename,
    required String pdfBase64,
    required List<({String name, String email})> recipients,
    String note = '',
  }) async {
    calls.add('minutes:${recipients.map((r) => r.email).join(',')}');
    return (sent: [for (final r in recipients) r.email], failed: <String>[]);
  }

  @override
  Future<void> sendReminder({
    required String title,
    required String meetingDate,
    required String task,
    required String owner,
    required String email,
    required String due,
  }) async {
    calls.add('reminder:$email:$due:$task');
  }
}

Plan freePlan({int notes = 1}) => Plan.fromJson({
  'id': 'free',
  'name': 'Free',
  'limits': {'notes': 2, 'designs': 2, 'minutes': 2, 'storageMb': 10},
  'usage': {'notes': notes, 'designs': 0, 'minutes': 1, 'bytes': 120000, 'byWorkplace': {}},
});

Future<void> loadFonts() async {
  final inter = FontLoader('Inter');
  for (final w in ['400', '600', '700']) {
    inter.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Inter-$w.ttf').readAsBytesSync())));
  }
  await inter.load();
  final nunito = FontLoader('Nunito');
  for (final w in ['700', '800', '900']) {
    nunito.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Nunito-$w.ttf').readAsBytesSync())));
  }
  await nunito.load();
  final manrope = FontLoader('Manrope');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    manrope.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Manrope-$w.ttf').readAsBytesSync())));
  }
  await manrope.load();
  final icons = File('${Platform.environment['FLUTTER_ROOT'] ?? '/home/user/sdk/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
  }
}

const _shots = String.fromEnvironment('SCREENSHOTS');

Future<void> shot(WidgetTester tester, String name) async {
  if (_shots.isEmpty) return;
  // decode Nestiy's pictures before the capture
  await tester.runAsync(() async {
    for (final e in tester.allElements.where((e) => e.widget is Image).toList()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await tester.pump();
  await expectLater(find.byType(GetMaterialApp), matchesGoldenFile('$_shots/$name.png'));
}

/// Words the app must never show: it is the free companion of nestiy.com, with no
/// plans, prices or ways to buy (App Store guideline 3.1.3(f)).
final _salesWords = RegExp(
  r'\b(pro|premium|plans?|prices?|pricing|upgrade|subscribe|subscriptions?|membership|memberships|buy|purchases?|paid|free plan|in-app)\b',
  caseSensitive: false,
);

/// Fails if any text on screen uses a sales word.
void expectNoSalesWords(WidgetTester tester) {
  final texts = <String>[
    for (final w in tester.widgetList<Text>(find.byType(Text))) w.data ?? w.textSpan?.toPlainText() ?? '',
    for (final w in tester.widgetList<RichText>(find.byType(RichText))) w.text.toPlainText(),
  ];
  final hits = texts.where(_salesWords.hasMatch).toSet();
  expect(hits, isEmpty, reason: 'sales words on screen: $hits');
}

void main() {
  late FakeOfficeApi officeApi;
  late AuthService auth;

  setUpAll(loadFonts);

  setUp(() async {
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    AppColors.dark = false;
    await Get.put(ThemeController()).init();
    officeApi = FakeOfficeApi();
    auth = AuthService(ApiClient());
    auth.user.value = AppUser(id: 1, email: 'ann@example.com', name: 'Ann', role: 'user', mustChangePassword: false, plan: freePlan(), country: 'SG');
    Get.put<OfficeApi>(officeApi);
    Get.put<MinutesApi>(FakeMinutesApi());
    Get.put(auth);
  });

  Future<void> pumpApp(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1170, 2532); // iPhone 13-ish
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: home));
    await tester.pumpAndSettle();
  }

  testWidgets('sign-in screen', (tester) async {
    await pumpApp(tester, const LoginPage());
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    await shot(tester, 'login');
    await tester.tapOnText(find.textRange.ofSubstring('Create an account'));
    await tester.pumpAndSettle();
    expect(find.text('Create account'), findsOneWidget);
    expect(find.text('Your name (optional)'), findsOneWidget);
  });

  testWidgets('my Offices lists what the server has, and nothing about plans', (tester) async {
    await pumpApp(tester, const OfficesPage());
    expect(find.text('Head office'), findsOneWidget);
    expect(find.text('Client projects'), findsOneWidget);
    expect(find.text('1 / 2'), findsNothing); // no usage bars: limits show only when one is reached
    expectNoSalesWords(tester);
    await shot(tester, 'offices');
  });

  testWidgets('an Office lists its items; the free plan stops a third note', (tester) async {
    final office = newOffice('Head office');
    (office['items'] as List)
      ..add(newItem(ItemKind.note, 'Shopping'))
      ..add(createMinutesItem('Weekly sync', DateTime(2026, 10, 16, 9, 30), kMinutesTemplates.first));
    // 1 note saved elsewhere + the unsaved one here = 2 of 2
    auth.user.value = auth.user.value!.copyWith(plan: freePlan(notes: 1));
    await pumpApp(tester, OfficePage(office: office, serverUpdatedAt: 5));
    expect(find.text('Shopping'), findsOneWidget);
    expect(find.text('Weekly sync'), findsOneWidget);
    await shot(tester, 'office');

    await tester.tap(find.byKey(const ValueKey('office-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Note'));
    await tester.pumpAndSettle();
    // only a neutral notice, with no plan, price or way to buy (App Store guideline 3.1.3(f))
    expect(find.byKey(const ValueKey('limit-notice')), findsOneWidget);
    expect(find.text('Limit reached'), findsOneWidget);
    expect(find.textContaining('Your account has reached its limit for notes.'), findsOneWidget);
    expectNoSalesWords(tester);
    await shot(tester, 'limit_notice');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(officeItems(office).length, 2);
  });

  testWidgets('the free plan allows one calendar when the website sets it', (tester) async {
    final office = newOffice('Head office');
    (office['items'] as List).add(newCalendarItem('Team calendar'));
    auth.user.value = auth.user.value!.copyWith(
      plan: Plan.fromJson({
        'id': 'free',
        'name': 'Free',
        'limits': {'notes': 2, 'designs': 2, 'minutes': 2, 'calendars': 1, 'storageMb': 10},
        'usage': {'notes': 0, 'designs': 0, 'minutes': 0, 'calendars': 0, 'bytes': 1000, 'byWorkplace': {}},
      }),
    );
    expect(auth.user.value!.plan.limitFor(ItemKind.calendar), 1);
    await pumpApp(tester, OfficePage(office: office, serverUpdatedAt: 5));
    await tester.tap(find.byKey(const ValueKey('office-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calendar').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Your account has reached its limit for calendars.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(officeItems(office).length, 1);

    // an older website without a calendar limit: no limit
    expect(freePlan().limitFor(ItemKind.calendar), isNull);
  });

  testWidgets('type on a note line, then it autosaves', (tester) async {
    final office = newOffice('Head office');
    final note = newItem(ItemKind.note, 'Shopping');
    (office['items'] as List).add(note);
    final session = OfficeSession(office, 5, officeApi: officeApi, auth: auth);
    await pumpApp(tester, ItemEditorPage(session: session, itemId: note['id'] as String));
    await shot(tester, 'editor_note_empty');

    // Tap where the first ruled line is (page units → screen).
    final box = tester.getRect(find.byKey(const ValueKey('page-0')));
    final s = box.width / 794;
    await tester.tapAt(Offset(box.left + 200 * s, box.top + 55 * s));
    await tester.pumpAndSettle();
    expect(find.text('Line 1'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Milk, eggs and bread');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(find.text('Line 2'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Coffee');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    final lines = pageLines(itemPages(note)[0]);
    expect((lines['0'] as Map)['t'], 'Milk, eggs and bread');
    expect((lines['1'] as Map)['t'], 'Coffee');
    expect(session.saveState.value, SaveState.pending);
    await shot(tester, 'editor_note_typed');
    await tester.pump(const Duration(seconds: 2));
    expect(session.saveState.value, SaveState.saved);
    expect(officeApi.saved, isNotEmpty);
  });

  testWidgets('fill in a minutes table cell and move to the next', (tester) async {
    final office = newOffice('Head office');
    final minutes = createMinutesItem('Weekly sync', DateTime(2026, 10, 16, 9, 30), kMinutesTemplates.first);
    (office['items'] as List).add(minutes);
    final session = OfficeSession(office, 5, officeApi: officeApi, auth: auth);
    await pumpApp(tester, ItemEditorPage(session: session, itemId: minutes['id'] as String));
    await shot(tester, 'editor_minutes');

    // The meta table: tap the "Location" value cell.
    final t = pageObjects(itemPages(minutes)[0]).firstWhere((o) => o['type'] == 'table');
    final box = tester.getRect(find.byKey(const ValueKey('page-0')));
    final s = box.width / 794;
    final cellX = (t['x'] as num) + (t['colW'] as List)[0] + 20;
    final cellY = (t['y'] as num) + 28 + 14;
    await tester.tapAt(Offset(box.left + cellX * s, box.top + cellY * s));
    await tester.pumpAndSettle();
    expect(find.text('Location'), findsWidgets);
    await tester.enterText(find.byType(TextField), 'Room 4.02');
    await shot(tester, 'editor_cell');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Meeting type'), findsWidgets); // skipped the label column
    await tester.enterText(find.byType(TextField), 'Weekly');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect((t['cells'] as List)[1], ['Location', 'Room 4.02', 'Meeting type', 'Weekly']);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('deleting an item asks first', (tester) async {
    final office = newOffice('Head office');
    final design = newItem(ItemKind.design, 'Floor plan');
    (office['items'] as List).add(design);
    await pumpApp(tester, OfficePage(office: office, serverUpdatedAt: 5));
    await tester.tap(find.byKey(ValueKey('item-menu-${design['id']}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.textContaining('also removes it from the website'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(officeItems(office), isEmpty);
    await tester.pump(const Duration(seconds: 2));
  });
  testWidgets('draw with the pen, erase it, undo the erase', (tester) async {
    final office = newOffice('Head office');
    final note = newItem(ItemKind.note, 'Sketch');
    (office['items'] as List).add(note);
    final session = OfficeSession(office, 5, officeApi: officeApi, auth: auth);
    await pumpApp(tester, ItemEditorPage(session: session, itemId: note['id'] as String));

    await tester.tap(find.text('Pen'));
    await tester.pumpAndSettle();
    final box = tester.getRect(find.byKey(const ValueKey('page-0')));
    final s = box.width / 794;
    Offset at(double x, double y) => Offset(box.left + x * s, box.top + y * s);
    final g = await tester.startGesture(at(150, 200));
    for (var i = 1; i <= 10; i++) {
      await g.moveTo(at(150 + i * 30, 200 + i * 10));
      await tester.pump();
    }
    await g.up();
    await tester.pumpAndSettle();
    var objs = pageObjects(itemPages(note)[0]);
    expect(objs.single['type'], 'path');
    expect(objs.single['tool'], 'pen');
    expect((objs.single['points'] as List).length, greaterThan(5));

    // A highlighter stroke in another colour.
    await tester.tap(find.text('Highlight'));
    await tester.pumpAndSettle();
    final h = await tester.startGesture(at(120, 400));
    await h.moveTo(at(500, 400));
    await tester.pump();
    await h.up();
    await tester.pumpAndSettle();
    expect(pageObjects(itemPages(note)[0]).last['tool'], 'marker');

    // A rectangle.
    await tester.tap(find.text('Shapes'));
    await tester.pumpAndSettle();
    final r = await tester.startGesture(at(200, 600));
    await r.moveTo(at(450, 760));
    await tester.pump();
    await r.up();
    await tester.pumpAndSettle();
    final rect = pageObjects(itemPages(note)[0]).last;
    expect(rect['type'], 'rect');
    expect((rect['w'] as num).toDouble(), closeTo(250, 3));
    await shot(tester, 'editor_drawing');

    await tester.tap(find.text('Eraser'));
    await tester.pumpAndSettle();
    final e = await tester.startGesture(at(240, 230));
    await e.moveTo(at(270, 240));
    await tester.pump();
    await e.up();
    await tester.pumpAndSettle();
    objs = pageObjects(itemPages(note)[0]);
    expect(objs.where((o) => o['tool'] == 'pen'), isEmpty);
    expect(objs.length, 2);

    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(pageObjects(itemPages(note)[0]).where((o) => o['tool'] == 'pen').length, 1);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('insert a numbered list and a table', (tester) async {
    final office = newOffice('Head office');
    final note = newItem(ItemKind.note, 'Plans');
    (office['items'] as List).add(note);
    final session = OfficeSession(office, 5, officeApi: officeApi, auth: auth);
    await pumpApp(tester, ItemEditorPage(session: session, itemId: note['id'] as String));

    await tester.tap(find.text('Insert'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Numbered list'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('a.'));
    await tester.enterText(find.byKey(const ValueKey('list-items')), 'Book venue\nSend invites\nOrder food');
    await shot(tester, 'list_editor');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final list = pageObjects(itemPages(note)[0]).single;
    expect(list['type'], 'list');
    expect(list['ordered'], true);
    expect(list['listStyle'], 'lower-alpha');
    expect(list['items'], ['Book venue', 'Send invites', 'Order food']);

    await tester.tap(find.text('Insert'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Table'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Insert table').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Task');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final t = pageObjects(itemPages(note)[0]).last;
    expect(t['type'], 'table');
    expect((t['cells'] as List).length, 4);
    expect((t['cells'] as List)[0][0], 'Task');
    expect(numOr(t['y'], 0), greaterThan(numOr(list['y'], 0) + 60));
    await shot(tester, 'editor_list_table');
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('take minutes step by step', (tester) async {
    final office = newOffice('Head office');
    final minutes = createMinutesItem('Weekly sync', DateTime(2026, 10, 16, 9, 30), kMinutesTemplates.first);
    (office['items'] as List).add(minutes);
    final session = OfficeSession(office, 5, officeApi: officeApi, auth: auth);
    await pumpApp(tester, MeetingWizardPage(session: session, itemId: minutes['id'] as String));
    expect(find.text('Meeting details'), findsWidgets);
    await tester.enterText(find.widgetWithText(TextField, 'Location'), 'Room 4.02');
    await shot(tester, 'wizard_details');

    await tester.tap(find.text('Next: Attendees'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add person'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Ann Lee');
    await tester.tap(find.text('Present'));
    await tester.pumpAndSettle();
    await shot(tester, 'wizard_add_person');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Ann Lee'), findsOneWidget);
    await shot(tester, 'wizard_attendees');

    await tester.tap(find.text('Next: Agenda'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add agenda item'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Agenda item'), 'Budget');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Next: Discussion & key points'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'Budget'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Budget: approved for Q4');
    await tester.pumpAndSettle();
    await shot(tester, 'wizard_notes');
    await tester.pump(const Duration(seconds: 2)); // the answers go into the pages…
    await tester.pump(const Duration(seconds: 2)); // …and are saved

    final tables = itemPages(minutes).expand(pageObjects).where((o) => o['type'] == 'table').toList();
    expect((tables[0]['cells'] as List)[1][1], 'Room 4.02');
    expect((tables[1]['cells'] as List)[1], ['Ann Lee', '', '', 'Present']);
    expect((tables[2]['cells'] as List)[1], ['1', 'Budget', '', '']);
    final notes = itemPages(minutes).expand(pageObjects).firstWhere((o) => o['type'] == 'text' && o['text'] == 'Budget: approved for Q4');
    expect(notes, isNotNull);
    expect(session.saveState.value, SaveState.saved);
  });
  testWidgets('move and resize a photo', (tester) async {
    final office = newOffice('Head office');
    final note = newItem(ItemKind.note, 'Site visit');
    final photo = <String, dynamic>{'id': 'img_1', 'type': 'image', 'x': 100.0, 'y': 200.0, 'w': 300.0, 'h': 200.0, 'src': ''};
    (itemPages(note)[0]['objects'] as List).add(photo);
    (office['items'] as List).add(note);
    final session = OfficeSession(office, 5, officeApi: officeApi, auth: auth);
    await pumpApp(tester, ItemEditorPage(session: session, itemId: note['id'] as String));
    final box = tester.getRect(find.byKey(const ValueKey('page-0')));
    final s = box.width / 794;
    await tester.tapAt(Offset(box.left + 250 * s, box.top + 300 * s));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('selection')), findsOneWidget);
    await shot(tester, 'photo_selected');

    await tester.drag(find.byKey(const ValueKey('selection')), Offset(100 * s, 50 * s));
    await tester.pumpAndSettle();
    expect((photo['x'] as num).toDouble(), closeTo(200, 3));
    expect((photo['y'] as num).toDouble(), greaterThan(220));

    final h0 = (photo['h'] as num).toDouble();
    await tester.drag(find.byKey(const ValueKey('resize-handle')), Offset(150 * s, 0));
    await tester.pumpAndSettle();
    expect((photo['w'] as num).toDouble(), greaterThan(400));
    expect((photo['h'] as num).toDouble() / (photo['w'] as num).toDouble(), closeTo(h0 / 300, 0.01));

    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect((photo['w'] as num).toDouble(), 300);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('measure a length and an area, then add them up', (tester) async {
    final office = newOffice('Head office');
    final design = newItem(ItemKind.design, 'Floor plan')..['measureScale'] = 100;
    (office['items'] as List).add(design);
    final session = OfficeSession(office, 5, officeApi: officeApi, auth: auth);
    await pumpApp(tester, ItemEditorPage(session: session, itemId: design['id'] as String));
    await tester.tap(find.text('Measure'));
    await tester.pumpAndSettle();
    expect(find.text('1 : 100'), findsOneWidget);
    final box = tester.getRect(find.byKey(const ValueKey('page-0')));
    final s = box.width / 794;
    Offset at(double x, double y) => Offset(box.left + x * s, box.top + y * s);
    final g = await tester.startGesture(at(100, 100));
    await g.moveTo(at(300, 100));
    await tester.pump();
    await g.moveTo(at(478, 100));
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();
    final dim = pageObjects(itemPages(design)[0]).single;
    expect(dim['type'], 'dimension');
    expect(dim['label'], '10.00 m');

    await tester.tap(find.text('Area'));
    await tester.pumpAndSettle();
    for (final p in [at(100, 300), at(478, 300), at(478, 678)]) {
      await tester.tapAt(p);
      await tester.pumpAndSettle();
    }
    await tester.tapAt(at(100, 678));
    await tester.pumpAndSettle();
    expect(find.text('4 corners. Tap the first corner or Finish.'), findsOneWidget);
    await shot(tester, 'measure_area');
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    final area = pageObjects(itemPages(design)[0]).last;
    expect(area['type'], 'area');
    expect(area['label'], '100.00 m²');

    await tester.tap(find.text('Type'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Insert'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calculation'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, '100.00 m²'));
    await tester.tap(find.text('÷'));
    await tester.tap(find.widgetWithText(ActionChip, '10.00 m'));
    await tester.pumpAndSettle();
    expect(find.text('= 10'), findsOneWidget);
    await shot(tester, 'calc_editor');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final calc = pageObjects(itemPages(design)[0]).last;
    expect(calc['text'], '100.00 ÷ 10.00 = 10');
    await shot(tester, 'design_measured');
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('owners are picked from the attendees', (tester) async {
    final office = newOffice('Head office');
    final minutes = createMinutesItem('Weekly sync', DateTime(2026, 10, 16, 9, 30), kMinutesTemplates.first);
    final attendees = itemPages(minutes).expand(pageObjects).where((o) => o['type'] == 'table').elementAt(1)['cells'] as List;
    attendees[1] = ['Ann Lee', 'PM', 'ann@example.com', 'Present'];
    attendees[2] = ['Bo Tan', 'Dev', '', 'Present'];
    (office['items'] as List).add(minutes);
    final session = OfficeSession(office, 5, officeApi: officeApi, auth: auth);
    await pumpApp(tester, MeetingWizardPage(session: session, itemId: minutes['id'] as String));
    await tester.dragUntilVisible(find.text('6. Action items'), find.byType(ListView).first, const Offset(-150, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('6. Action items'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add action'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Action'), 'Book the venue');
    await tester.tap(find.byTooltip('Choose an attendee'));
    await tester.pumpAndSettle();
    await shot(tester, 'owner_picker');
    // the list is as wide as the field it fills
    final field = tester.getRect(find.widgetWithText(TextField, 'Owner'));
    final menu = tester.getRect(find.ancestor(of: find.text('Bo Tan').last, matching: find.byType(Material)).first);
    expect(menu.width, closeTo(field.width, 1));
    expect(menu.top, greaterThanOrEqualTo(field.bottom)); // just under the field
    expect(menu.top - field.bottom, lessThan(30));
    await tester.tap(find.text('Bo Tan').last);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Bo Tan'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Ask Nestiy'), findsOneWidget);
    await shot(tester, 'wizard_actions');
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('email the minutes and send calendar reminders', (tester) async {
    final office = newOffice('Head office');
    final minutes = createMinutesItem('Weekly sync', DateTime(2026, 10, 16, 9, 30), kMinutesTemplates.first);
    final tables = itemPages(minutes).expand(pageObjects).where((o) => o['type'] == 'table').toList();
    (tables[1]['cells'] as List)[1] = ['Ann Lee', 'PM', 'ann@example.com', 'Present'];
    (tables[1]['cells'] as List)[2] = ['Bo Tan', 'Dev', '', 'Present'];
    final actions = tables.firstWhere((t) => (t['cells'] as List).first[1] == 'Action')['cells'] as List;
    actions[1] = ['1', 'Book the venue', 'Ann', '24 Oct', 'Not started'];
    final cal = newCalendarItem('My calendar');
    (office['items'] as List)
      ..add(minutes)
      ..add(cal);
    await pumpApp(tester, OfficePage(office: office, serverUpdatedAt: 5));
    final officeSession = Get.find<OfficeSession>(tag: office['id'] as String);
    Get.to(() => ShareMinutesPage(session: officeSession, itemId: minutes['id'] as String));
    await tester.pumpAndSettle();
    await shot(tester, 'share_minutes');
    final api = Get.find<MinutesApi>() as FakeMinutesApi;
    // Building the PDF needs the platform, so only check the reminder here.
    await tester.tap(find.text('Email the minutes as a PDF'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(api.calls, ['reminder:ann@example.com:2026-10-24:Book the venue']);
    // Ann is taking the minutes, so her task also goes into her calendar
    final ev = calendarEvents(cal).single;
    expect(ev['title'], 'Task: Book the venue');
    expect(ev['date'], '2026-10-24');
    expect(ev['allDay'], true);
    expect(find.text('All sent!'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    // sent: back on the Office's page
    expect(find.byType(ShareMinutesPage), findsNothing);
    expect(find.text('Weekly sync'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });
  testWidgets('dark theme, like the website', (tester) async {
    await pumpApp(tester, const OfficesPage());
    expect(AppColors.dark, isFalse);
    Get.find<ThemeController>().set(ThemeChoice.dark);
    await tester.pumpAndSettle();
    expect(AppColors.dark, isTrue);
    expect(Get.find<ThemeController>().choice.value, ThemeChoice.dark);
    await shot(tester, 'dark_offices');

    final office = newOffice('Head office');
    final minutes = createMinutesItem('Weekly sync', DateTime(2026, 10, 16, 9, 30), kMinutesTemplates.first);
    (office['items'] as List)
      ..add(newItem(ItemKind.note, 'Shopping'))
      ..add(minutes);
    Get.to(() => OfficePage(office: office, serverUpdatedAt: 5));
    await tester.pumpAndSettle();
    await shot(tester, 'dark_office');
    final session = Get.find<OfficeSession>(tag: office['id'] as String);
    Get.to(() => ItemEditorPage(session: session, itemId: minutes['id'] as String));
    await tester.pumpAndSettle();
    await shot(tester, 'dark_editor');
    Get.to(() => MeetingWizardPage(session: session, itemId: minutes['id'] as String));
    await tester.pumpAndSettle();
    await shot(tester, 'dark_wizard');
    Get.back();
    Get.back();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));

    Get.find<ThemeController>().set(ThemeChoice.light);
    await tester.pumpAndSettle();
    expect(AppColors.dark, isFalse);
  });
  testWidgets('use the app as a guest, with a warning, then go to sign in', (tester) async {
    Get.delete<OfficeApi>(force: true);
    Get.put<OfficeApi>(OfficeApi(ApiClient()));
    auth.user.value = null;
    await pumpApp(tester, const AuthGate());
    await tester.tap(find.text('Try it without an account'));
    await tester.pumpAndSettle();
    expect(auth.isGuest, isTrue);
    expect(find.byKey(const ValueKey('guest-banner')), findsOneWidget);
    expect(find.textContaining('your work may be lost when you close the app'), findsOneWidget);
    expect(find.text('Free plan'), findsNothing); // a guest has no plan to show
    await shot(tester, 'guest_offices');

    await tester.tap(find.byKey(const ValueKey('tab-account')));
    await tester.pumpAndSettle();
    expect(find.text('You’re a guest'), findsOneWidget);
    await shot(tester, 'guest_account');
    await tester.tap(find.text('Sign in or create an account'));
    await tester.pumpAndSettle();
    expect(find.text('Try it without an account'), findsNothing); // already a guest
    await tester.tapOnText(find.textRange.ofSubstring('Create an account'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('country-field')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('country-field')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('country-search')), 'singa');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Singapore'));
    await tester.pumpAndSettle();
    expect(find.text('🇸🇬  Singapore'), findsOneWidget);
    await shot(tester, 'register_country');
    // GetX closes its listeners on a zero timer: let them run before the test ends
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  });

  testWidgets('the account shows the country, and nothing about plans or buying', (tester) async {
    await pumpApp(tester, const AccountPage());
    expect(find.text('Singapore'), findsOneWidget);
    expect(find.byKey(const ValueKey('go-pro')), findsNothing);
    expectNoSalesWords(tester);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
    expectNoSalesWords(tester);
    await shot(tester, 'account');
  });

  testWidgets('a new meeting can continue from the last one', (tester) async {
    final office = newOffice('Head office');
    final prev = createMinutesItem('Weekly sync — 09 Oct', DateTime(2026, 10, 9, 9, 30), kMinutesTemplates.first);
    (office['items'] as List).add(prev);
    auth.user.value = auth.user.value!.copyWith(plan: Plan.fromJson({'id': 'pro', 'name': 'Pro', 'paid': true, 'unlimited': true}));
    await pumpApp(tester, OfficePage(office: office, serverUpdatedAt: 5));
    await tester.tap(find.byKey(const ValueKey('office-new')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Meeting minutes').last);
    await tester.pumpAndSettle();
    expect(find.text('Continue from an earlier meeting?'), findsOneWidget);
    expect(find.textContaining('is attached below the new meeting'), findsOneWidget);
    await shot(tester, 'continue_meeting');
    await tester.dragUntilVisible(find.text('Start meeting'), find.byType(ListView).last, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start meeting'));
    await tester.pumpAndSettle();
    final items = officeItems(office);
    expect(items.length, 1); // the earlier file now lives inside the new one
    expect(meetingCount(items.single), 2);
    Get.back();
    await tester.pumpAndSettle();
    Get.back();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('Ask Nestiy asks once before sending anything to the AI', (tester) async {
    final office = newOffice('Head office');
    final minutes = createMinutesItem('Weekly sync', DateTime(2026, 10, 16, 9, 30), kMinutesTemplates.first);
    final tables = itemPages(minutes).expand(pageObjects).where((o) => o['type'] == 'table').toList();
    final actions = tables.firstWhere((t) => (t['cells'] as List).first[1] == 'Action')['cells'] as List;
    actions[1] = ['1', 'Book the venue', 'Ann', '24 Oct', 'Not started'];
    (office['items'] as List).add(minutes);
    await pumpApp(tester, OfficePage(office: office, serverUpdatedAt: 5));
    final session = Get.find<OfficeSession>(tag: office['id'] as String);
    final api = Get.find<MinutesApi>() as FakeMinutesApi;
    final task = collectMinutes(minutes).tasks.first;
    Future<void> open() async {
      showAskNestiy(tester.element(find.byType(OfficePage)), session: session, itemId: minutes['id'] as String, task: task);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.auto_awesome).last);
      await tester.pumpAndSettle();
    }

    await open();
    expect(find.text('Send this to an AI service?'), findsOneWidget);
    expect(find.textContaining('Anthropic (Claude)'), findsOneWidget);
    await shot(tester, 'ai_consent');
    await tester.tap(find.byKey(const ValueKey('ai-consent-no')));
    await tester.pumpAndSettle();
    expect(api.calls, isEmpty); // nothing sent without permission

    await tester.tap(find.byIcon(Icons.auto_awesome).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-consent-yes')));
    await tester.pumpAndSettle();
    expect(api.calls, ['support:Book the venue']);

    // asked only once
    await tester.tap(find.byIcon(Icons.auto_awesome).last);
    await tester.pumpAndSettle();
    expect(find.text('Send this to an AI service?'), findsNothing);
    expect(api.calls.length, 2);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('with the keyboard open, Done and Next stay above it', (tester) async {
    final office = newOffice('Head office');
    final minutes = createMinutesItem('Weekly sync', DateTime(2026, 10, 16, 9, 30), kMinutesTemplates.first);
    (office['items'] as List).add(minutes);
    final session = OfficeSession(office, 5, officeApi: officeApi, auth: auth);
    await pumpApp(tester, MeetingWizardPage(session: session, itemId: minutes['id'] as String));
    expect(find.byKey(const ValueKey('keyboard-done')), findsNothing);
    await tester.tap(find.widgetWithText(TextField, 'Location'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 3); // the keyboard
    await tester.pumpAndSettle();
    final done = find.byKey(const ValueKey('keyboard-done'));
    expect(done, findsOneWidget);
    final next = find.text('Next: Attendees');
    expect(tester.getRect(next).bottom, lessThan(844 - 336));
    await shot(tester, 'keyboard_bar');
    await tester.tap(done);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus?.context?.widget is EditableText, isFalse);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('Attendees'), findsWidgets);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('the attendee list opens at the field after the keyboard closes', (tester) async {
    final office = newOffice('Head office');
    final minutes = createMinutesItem('Weekly sync', DateTime(2026, 10, 16, 9, 30), kMinutesTemplates.first);
    final attendees = itemPages(minutes).expand(pageObjects).where((o) => o['type'] == 'table').elementAt(1)['cells'] as List;
    attendees[1] = ['Nilanka', 'Chair', '', 'Present'];
    (office['items'] as List).add(minutes);
    final session = OfficeSession(office, 5, officeApi: officeApi, auth: auth);
    await pumpApp(tester, MeetingWizardPage(session: session, itemId: minutes['id'] as String));
    await tester.dragUntilVisible(find.text('3. Agenda'), find.byType(ListView).first, const Offset(-150, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3. Agenda'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add agenda item'));
    await tester.pumpAndSettle();
    // typing the agenda item: the keyboard is up and the sheet sits above it
    tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 3);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Choose an attendee'));
    await tester.pump(const Duration(milliseconds: 120));
    tester.view.resetViewInsets(); // the keyboard goes away
    await tester.pumpAndSettle();
    final field = tester.getRect(find.widgetWithText(TextField, 'Presenter'));
    final menu = tester.getRect(find.ancestor(of: find.text('Nilanka').last, matching: find.byType(Material)).first);
    expect(menu.width, closeTo(field.width, 1));
    // next to the field: under it, or above it when there's no room below
    expect((menu.top - field.bottom).abs() < 30 || (field.top - menu.bottom).abs() < 30, isTrue);
    await shot(tester, 'presenter_picker');
    await tester.tap(find.text('Nilanka').last);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Nilanka'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });
}
