import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_office/api/api_client.dart';
import 'package:smart_office/app/theme.dart';
import 'package:smart_office/models/user.dart';
import 'package:smart_office/modules/calendar/calendar_page.dart';
import 'package:smart_office/modules/home/minutes_tab.dart';
import 'package:smart_office/modules/home/nav.dart';
import 'package:smart_office/office/calendar_doc.dart';
import 'package:smart_office/office/minutes_share.dart';
import 'package:smart_office/office/minutes_templates.dart';
import 'package:smart_office/office/office_doc.dart';
import 'package:smart_office/services/app_prefs.dart';
import 'package:smart_office/services/auth_service.dart';
import 'package:smart_office/services/holiday_api.dart';
import 'package:smart_office/services/library.dart';
import 'package:smart_office/services/office_api.dart';
import 'package:smart_office/services/theme_controller.dart';
import 'package:smart_office/widgets/fairy.dart';

import 'calendar_test.dart' show FakeHolidayApi;
import 'screens_test.dart' show freePlan, loadFonts, shot;

/// Two Offices: Head office with three meetings and a calendar, Client projects with one.
class _Offices extends OfficeApi {
  _Offices() : super(ApiClient());

  final docs = {
    'wp_1': newOffice('Head office')
      ..['id'] = 'wp_1'
      ..['items'] = [
        createMinutesItem('Budget review', DateTime(2026, 10, 2, 14, 0), kMinutesTemplates.first)..['id'] = 'm_budget',
        createMinutesItem('Weekly sync', DateTime(2026, 11, 9, 9, 30), kMinutesTemplates.first)..['id'] = 'm_sync',
        createMinutesItem('Office move kick-off', DateTime(2026, 10, 20, 11, 0), kMinutesTemplates.first)..['id'] = 'm_move',
        newCalendarItem('Team')..['id'] = 'cal_team',
      ],
    'wp_2': newOffice('Client projects')
      ..['id'] = 'wp_2'
      ..['items'] = [createMinutesItem('Acme launch', DateTime(2026, 11, 3, 15, 0), kMinutesTemplates.first)..['id'] = 'm_acme'],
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

  List<String> titles(WidgetTester tester) => [
    for (final w in tester.widgetList<GlassCard>(find.byType(GlassCard)))
      if (w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('minutes-')) (w.key! as ValueKey<String>).value,
  ];

  test('the meeting time comes from the minutes’ Date and Time', () {
    final m = createMinutesItem('Weekly sync', DateTime(2026, 11, 9, 9, 30), kMinutesTemplates.first);
    expect(meetingWhen(m), DateTime(2026, 11, 9, 9, 30));
  });

  testWidgets('pick an Office, sort by date either way, and filter by keyword', (tester) async {
    await pump(tester, const MinutesTab());
    // the most recently changed Office first, newest meeting first
    expect(find.text('Head office'), findsOneWidget);
    expect(titles(tester), ['minutes-m_sync', 'minutes-m_move', 'minutes-m_budget']);
    expect(find.text('Acme launch'), findsNothing);
    await shot(tester, 'minutes_tab');

    await tester.tap(find.byKey(const ValueKey('minutes-order')));
    await tester.pumpAndSettle();
    expect(titles(tester), ['minutes-m_budget', 'minutes-m_move', 'minutes-m_sync']);
    expect(AppPrefs.get('smartoffice-minutes-order'), 'oldest');

    await tester.enterText(find.byKey(const ValueKey('minutes-search')), 'move');
    await tester.pumpAndSettle();
    expect(titles(tester), ['minutes-m_move']);
    await tester.enterText(find.byKey(const ValueKey('minutes-search')), 'nothing like this');
    await tester.pumpAndSettle();
    expect(find.textContaining('No minutes match'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('minutes-search')), '');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('minutes-office-picker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Client projects').last);
    await tester.pumpAndSettle();
    expect(titles(tester), ['minutes-m_acme']);
    expect(AppPrefs.get('smartoffice-minutes-office'), 'wp_2');
  });

  testWidgets('a calendar opened from a tab goes straight back to the tab', (tester) async {
    await pump(tester, const Scaffold(body: Center(child: Text('Calendar tab'))));
    openOffice('wp_1', itemId: 'cal_team', direct: true);
    await tester.pumpAndSettle();
    expect(find.byType(CalendarPage), findsOneWidget);
    expect(find.byKey(const ValueKey('office-new')), findsNothing); // not the Office page
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Calendar tab'), findsOneWidget);
    expect(find.byType(CalendarPage), findsNothing);
  });
}
