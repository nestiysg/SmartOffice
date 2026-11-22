import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_office/api/api_client.dart';
import 'package:smart_office/app/theme.dart';
import 'package:smart_office/models/user.dart';
import 'package:smart_office/modules/calendar/calendar_page.dart';
import 'package:smart_office/modules/calendar/event_editor_page.dart';
import 'package:smart_office/modules/office/office_session.dart';
import 'package:smart_office/office/calendar_doc.dart';
import 'package:smart_office/office/office_doc.dart';
import 'package:smart_office/services/auth_service.dart';
import 'package:smart_office/services/calendar_api.dart';
import 'package:smart_office/services/holiday_api.dart';
import 'package:smart_office/services/office_api.dart';
import 'package:smart_office/services/theme_controller.dart';

import 'calendar_test.dart' show FakeCalendarApi, FakeHolidayApi;
import 'screens_test.dart' show FakeOfficeApi, freePlan, loadFonts, shot;

Map<String, dynamic> _meeting(String day) => newEvent(day: DateTime.parse(day), title: 'Supplier meeting')
  ..['start'] = '10:00'
  ..['end'] = '11:00'
  ..['color'] = 'teal';

void main() {
  setUpAll(loadFonts);

  test('a rescheduled event becomes a series; each date keeps its own colour', () {
    final cal = newCalendarItem('Team');
    final first = _meeting('2026-11-16');
    (calendarOf(cal)['events'] as List).add(first);
    expect(EventStatus.of(first), EventStatus.planned);
    expect(eventColor(cal, first), kEventColors['teal']);
    expect(eventSeries(cal, first), [first]);

    // moved twice: 16 Nov → 18 Nov 2pm → 20 Nov
    final second = rescheduledCopy(first, DateTime(2026, 11, 18), start: '14:00');
    expect(second['start'], '14:00');
    expect(second['end'], '15:00'); // same length
    expect(second['id'], isNot(first['id']));
    (calendarOf(cal)['events'] as List).add(second);
    linkReschedule(first, second);
    final third = rescheduledCopy(second, DateTime(2026, 11, 20));
    (calendarOf(cal)['events'] as List).add(third);
    linkReschedule(second, third);

    expect(eventSeries(cal, second).map((e) => e['date']), ['2026-11-16', '2026-11-18', '2026-11-20']);
    expect(first['series'], first['id']);
    expect(third['series'], first['id']);
    expect(eventColor(cal, first), kRescheduledColor);
    expect(eventColor(cal, second), kRescheduledColor);
    expect(eventColor(cal, third), kEventColors['teal']); // still planned

    // completed on the last date: only that one turns green, the moved dates stay pink
    setEventStatus(third, EventStatus.done);
    expect(eventColor(cal, third), kDoneColor);
    expect(eventColor(cal, first), kRescheduledColor);
    expect(eventColor(cal, second), kRescheduledColor);
    setEventStatus(third, EventStatus.cancelled);
    expect(eventColor(cal, third), kCancelledColor);
    expect(eventColor(cal, second), kRescheduledColor);
    setEventStatus(third, EventStatus.planned);
    expect(third.containsKey('status'), isFalse);
    expect(eventColor(cal, first), kRescheduledColor);
  });

  group('screens', () {
    late Map<String, dynamic> cal;
    late OfficeSession session;
    late FakeCalendarApi calendarApi;

    setUp(() async {
      Get.reset();
      SharedPreferences.setMockInitialValues({});
      AppColors.dark = false;
      await Get.put(ThemeController()).init();
      final auth = AuthService(ApiClient());
      auth.user.value = AppUser(id: 1, email: 'ann@example.com', name: 'Ann', role: 'user', mustChangePassword: false, plan: freePlan(), country: 'SG');
      Get.put(auth);
      final officeApi = FakeOfficeApi();
      Get.put<OfficeApi>(officeApi);
      Get.put<HolidayApi>(FakeHolidayApi());
      calendarApi = Get.put<CalendarApi>(FakeCalendarApi()) as FakeCalendarApi;
      final office = newOffice('Head office');
      cal = newCalendarItem('Team calendar');
      (office['items'] as List).add(cal);
      session = OfficeSession(office, 5, officeApi: officeApi, auth: auth);
    });

    Future<void> pump(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(GetMaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: home));
      await tester.pumpAndSettle();
    }

    testWidgets('the button on an event marks it completed or cancelled', (tester) async {
      final e = _meeting('2026-11-16');
      (calendarOf(cal)['events'] as List).add(e);
      await pump(tester, CalendarPage(session: session, itemId: cal['id'] as String, today: DateTime(2026, 11, 16)));
      await tester.tap(find.byKey(ValueKey('event-status-${e['id']}')));
      await tester.pumpAndSettle();
      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Cancelled'), findsOneWidget);
      expect(find.text('Reschedule…'), findsOneWidget);
      await shot(tester, 'event_status_sheet');
      await tester.tap(find.text('Completed'));
      await tester.pumpAndSettle();
      expect(e['status'], 'done');
      expect(find.text('Completed'), findsOneWidget); // the chip on the card
      await shot(tester, 'event_done');
      await tester.pump(const Duration(seconds: 5)); // the "Marked as completed" message goes
      await tester.drag(find.byType(ListView).first, const Offset(0, -400)); // clear of the + Event button
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(ValueKey('event-status-${e['id']}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelled'));
      await tester.pumpAndSettle();
      expect(e['status'], 'cancelled');
      expect(find.text('Cancelled'), findsOneWidget);
      expect(calendarApi.calls, isEmpty); // no guests, no other calendar
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('rescheduling saves a new date, links both and shows the timeline', (tester) async {
      final e = _meeting('2026-11-16')
        ..['guests'] = [
          {'name': 'Bo', 'email': 'bo@example.com'},
        ]
        ..['invitedAt'] = 1
        ..['invited'] = ['bo@example.com'];
      (calendarOf(cal)['events'] as List).add(e);
      await pump(
        tester,
        EventEditorPage(session: session, itemId: cal['id'] as String, day: DateTime(2026, 11, 18), rescheduleOf: e['id'] as String, rescheduleStart: '14:00'),
      );
      expect(find.text('Reschedule'), findsOneWidget);
      expect(find.textContaining('Moving from'), findsOneWidget);
      await shot(tester, 'event_reschedule');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final events = calendarEvents(cal);
      expect(events.length, 2);
      final next = events.firstWhere((x) => x['id'] != e['id']);
      expect(e['status'], 'rescheduled');
      expect(e['rescheduledTo'], next['id']);
      expect(next['rescheduledFrom'], e['id']);
      expect(next['date'], '2026-11-18');
      expect(next['start'], '14:00');
      // the guest gets an invitation for the new date; the old date is not cancelled
      expect(calendarApi.calls, ['REQUEST Supplier meeting seq=0 to=bo@example.com']);

      // the new date's page shows the whole series as a timeline
      await tester.pumpWidget(const SizedBox());
      await pump(tester, EventEditorPage(session: session, itemId: cal['id'] as String, eventId: next['id'] as String, day: DateTime(2026, 11, 18)));
      expect(find.byKey(const ValueKey('event-timeline')), findsOneWidget);
      expect(find.text('Mon 16 Nov 2026, 10:00 AM'), findsOneWidget);
      expect(find.text('Wed 18 Nov 2026, 2:00 PM'), findsOneWidget);
      expect(find.text('Rescheduled'), findsOneWidget);
      await shot(tester, 'event_timeline');

      // completing the new date colours the whole series green
      await tester.tap(find.byKey(const ValueKey('event-status-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Completed'));
      await tester.pumpAndSettle();
      expect(next['status'], 'done');
      expect(eventColor(cal, next), kDoneColor);
      expect(eventColor(cal, e), kRescheduledColor); // the original stays pink
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
