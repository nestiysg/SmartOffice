import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_office/api/api_client.dart';
import 'package:smart_office/app/theme.dart';
import 'package:smart_office/modules/calendar/event_editor_page.dart';
import 'package:smart_office/modules/home/calendar_tab.dart';
import 'package:smart_office/modules/home/nav.dart';
import 'package:smart_office/office/calendar_doc.dart';
import 'package:smart_office/office/minutes_share.dart' show ymd;
import 'package:smart_office/office/office_doc.dart';
import 'package:smart_office/models/user.dart';
import 'package:smart_office/services/app_prefs.dart';
import 'package:smart_office/services/auth_service.dart';
import 'package:smart_office/services/calendar_api.dart';
import 'package:smart_office/services/library.dart';
import 'package:smart_office/services/office_api.dart';

import 'calendar_test.dart' show FakeCalendarApi;
import 'screens_test.dart' show freePlan, loadFonts, shot;

final _today = dateOnly(DateTime.now());

Map<String, dynamic> _event(String title, DateTime day) => newEvent(day: day, title: title)
  ..['start'] = '09:00'
  ..['end'] = '10:00';

/// Two Offices, each with one calendar.
class _Offices extends OfficeApi {
  _Offices() : super(ApiClient());

  final _docs = {
    'wp_1': newOffice('Head office')
      ..['id'] = 'wp_1'
      ..['items'] = [
        newCalendarItem('Team')
          ..['id'] = 'cal_team'
          ..['calendar'] = <String, dynamic>{
            'events': [_event('STT meeting', _today)],
          },
      ],
    'wp_2': newOffice('Client projects')
      ..['id'] = 'wp_2'
      ..['items'] = [
        newCalendarItem('Deadlines')
          ..['id'] = 'cal_deadlines'
          ..['calendar'] = <String, dynamic>{
            'events': [_event('Acme handover', _today.add(const Duration(days: 1)))],
          },
      ],
  };

  @override
  Future<List<OfficeSummary>> list() async => [
    OfficeSummary(id: 'wp_1', name: 'Head office', itemCount: 1, sizeBytes: 1000, updatedAt: DateTime(2026, 11, 1)),
    OfficeSummary(id: 'wp_2', name: 'Client projects', itemCount: 1, sizeBytes: 1000, updatedAt: DateTime(2026, 11, 1)),
  ];

  @override
  Future<LoadedOffice> get(String id) async => LoadedOffice(_docs[id]!, 5);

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
    Get.put<OfficeApi>(_Offices());
    final auth = AuthService(ApiClient());
    auth.user.value = AppUser(id: 1, email: 'ann@example.com', name: 'Ann', role: 'user', mustChangePassword: false, plan: freePlan(), country: 'SG');
    Get.put(auth);
    Get.put<CalendarApi>(FakeCalendarApi());
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await Library.instance.reload();
    await tester.pumpWidget(GetMaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: const CalendarTab()));
    await tester.pumpAndSettle();
  }

  testWidgets('a drop-down of every calendar as "Office - Calendar", this week, and no calendar tiles', (tester) async {
    await pump(tester);
    expect(find.text('All calendars'), findsOneWidget);
    expect(find.byKey(const ValueKey('week-view')), findsOneWidget);
    expect(find.text('Your calendars'), findsNothing);
    // today on top and in the week view, and both calendars' events coming up
    expect(find.text('Today'), findsNWidgets(2));
    expect(find.text('STT meeting'), findsWidgets);
    expect(find.text('Acme handover'), findsWidgets);
    // today on top, then the week, then coming up under date titles
    expect(tester.getTopLeft(find.text('Today').first).dy, lessThan(tester.getTopLeft(find.byKey(const ValueKey('week-view'))).dy));
    await tester.dragUntilVisible(find.text('Coming up'), find.byType(ListView).first, const Offset(0, -200));
    expect(
      find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('date-title-'), skipOffstage: false),
      findsWidgets,
    );
    await tester.dragUntilVisible(find.text('All calendars'), find.byType(ListView).first, const Offset(0, 200));
    await shot(tester, 'calendar_tab');

    await tester.tap(find.byKey(const ValueKey('calendar-picker')));
    await tester.pumpAndSettle();
    expect(find.text('Head office - Team'), findsWidgets);
    expect(find.text('Client projects - Deadlines'), findsWidgets);
    await tester.tap(find.text('Client projects - Deadlines').last);
    await tester.pumpAndSettle();

    // only that calendar now, and it is remembered for the next launch
    expect(find.text('STT meeting'), findsNothing);
    expect(find.text('Acme handover'), findsWidgets);
    expect(AppPrefs.get(AppPrefs.calendarKey), 'wp_2/cal_deadlines');
  });

  testWidgets('tapping a day in the week shows what is on it', (tester) async {
    await pump(tester);
    final tomorrow = _today.add(const Duration(days: 1));
    // the next week if tomorrow is in it (today is a Sunday)
    if (tomorrow.weekday == DateTime.monday) {
      await tester.tap(find.byTooltip('Next week'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(ValueKey('week-day-${ymd(tomorrow)}')));
    await tester.pumpAndSettle();
    final week = find.byKey(const ValueKey('week-view'));
    expect(find.descendant(of: week, matching: find.text('Acme handover')), findsOneWidget);
    expect(find.descendant(of: week, matching: find.text('STT meeting')), findsNothing);
  });

  testWidgets('the picked calendar and the Calendar tab come back after a restart', (tester) async {
    SharedPreferences.setMockInitialValues({AppPrefs.calendarKey: 'wp_1/cal_team', AppPrefs.lastTabKey: 'calendar'});
    await AppPrefs.init();
    expect(ShellController().tab.value, HomeTab.calendar);
    await pump(tester);
    expect(find.text('Head office - Team'), findsOneWidget);
    expect(find.text('Acme handover'), findsNothing);

    // a calendar that no longer exists falls back to all of them
    SharedPreferences.setMockInitialValues({AppPrefs.calendarKey: 'wp_9/gone'});
    await AppPrefs.init();
    expect(ShellController().tab.value, HomeTab.calendar);
    await tester.pumpWidget(const SizedBox());
    await pump(tester);
    expect(find.text('All calendars'), findsOneWidget);
  });

  testWidgets('+ Event on the Calendar tab asks which calendar, then saving goes back to the tab', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('calendar-tab-add-event')));
    await tester.pumpAndSettle();
    // all calendars showing: pick one
    expect(find.text('Add the event to'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('add-to-wp_2/cal_deadlines')));
    await tester.pumpAndSettle();
    expect(find.byType(EventEditorPage), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('event-title')), 'Design review');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(EventEditorPage), findsNothing);
    expect(find.byType(CalendarTab), findsOneWidget);
    final cal = (Get.find<OfficeApi>() as _Offices)._docs['wp_2']!['items'][0] as Map<String, dynamic>;
    expect(calendarEvents(cal).map((e) => e['title']), contains('Design review'));
    expect(calendarEvents(cal).last['date'], ymd(_today));
  });
}
