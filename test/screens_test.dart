import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:smart_office/api/api_client.dart';
import 'package:smart_office/app/theme.dart';
import 'package:smart_office/models/user.dart';
import 'package:smart_office/modules/auth/login_page.dart';
import 'package:smart_office/modules/editor/item_editor_page.dart';
import 'package:smart_office/modules/office/office_page.dart';
import 'package:smart_office/modules/office/office_session.dart';
import 'package:smart_office/modules/offices/offices_page.dart';
import 'package:smart_office/office/minutes_templates.dart';
import 'package:smart_office/office/office_doc.dart';
import 'package:smart_office/services/auth_service.dart';
import 'package:smart_office/services/office_api.dart';
import 'package:smart_office/widgets/fairy.dart';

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
  final icons = File(
    '${Platform.environment['FLUTTER_ROOT'] ?? '/home/user/sdk/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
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

void main() {
  late FakeOfficeApi officeApi;
  late AuthService auth;

  setUpAll(loadFonts);

  setUp(() {
    Get.reset();
    officeApi = FakeOfficeApi();
    auth = AuthService(ApiClient());
    auth.user.value = AppUser(id: 1, email: 'ann@example.com', name: 'Ann', role: 'user', mustChangePassword: false, plan: freePlan());
    Get.put<OfficeApi>(officeApi);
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

  testWidgets('my Offices lists what the server has, with the plan', (tester) async {
    await pumpApp(tester, const OfficesPage());
    expect(find.text('Head office'), findsOneWidget);
    expect(find.text('Client projects'), findsOneWidget);
    expect(find.text('Free plan'), findsOneWidget);
    expect(find.text('1 / 2'), findsNWidgets(2)); // notes and minutes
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

    await tester.tap(find.text('New'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Note'));
    await tester.pumpAndSettle();
    expect(find.text('Free plan limit'), findsOneWidget);
    expect(find.textContaining('2 of 2 notes'), findsOneWidget);
    expect(find.text('Open website'), findsNothing); // off unless WEB_UPGRADE_LINK=true
    await shot(tester, 'plan_limit');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(officeItems(office).length, 2);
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
    (office['items'] as List).add(newItem(ItemKind.design, 'Floor plan'));
    await pumpApp(tester, OfficePage(office: office, serverUpdatedAt: 5));
    await tester.tap(find.descendant(of: find.byType(GlassCard), matching: find.byType(PopupMenuButton<String>)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.textContaining('also removes it from the website'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(officeItems(office), isEmpty);
    await tester.pump(const Duration(seconds: 2));
  });
}
