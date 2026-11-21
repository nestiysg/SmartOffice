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
import 'package:smart_office/services/library.dart';
import 'package:smart_office/services/office_api.dart';
import 'package:smart_office/services/theme_controller.dart';

import 'calendar_test.dart' show FakeCalendarApi, FakeHolidayApi;
import 'screens_test.dart' show FakeOfficeApi, freePlan, loadFonts, shot;

/// A 10:00–11:00 event starting on [day] that repeats as [repeat].
Map<String, dynamic> _ev(String day, Map<String, dynamic>? repeat, {String title = 'Stand-up'}) => newEvent(day: DateTime.parse(day), title: title)
  ..['start'] = '10:00'
  ..['end'] = '11:00'
  ..['repeat'] = repeat;

/// The days in November 2026 an occurrence of [e] starts on.
List<int> _novDays(Map e) => [
  for (var d = 1; d <= 30; d++)
    if (startsOn(e, DateTime(2026, 11, d))) d,
];

void main() {
  setUpAll(loadFonts);

  test('daily, weekly, monthly by date or weekday, yearly, and until', () {
    // Mon 2 Nov 2026
    expect(_novDays(_ev('2026-11-02', null)), [2]);
    expect(repeats(_ev('2026-11-02', null)), isFalse);
    expect(_novDays(_ev('2026-11-27', {'freq': 'daily'})), [27, 28, 29, 30]);
    expect(_novDays(_ev('2026-11-02', {'freq': 'daily', 'interval': 3})), [2, 5, 8, 11, 14, 17, 20, 23, 26, 29]);
    // every Monday; Mondays and Wednesdays every other week
    expect(_novDays(_ev('2026-11-02', {'freq': 'weekly'})), [2, 9, 16, 23, 30]);
    expect(
      _novDays(
        _ev('2026-11-02', {
          'freq': 'weekly',
          'interval': 2,
          'days': [1, 3],
        }),
      ),
      [2, 4, 16, 18, 30],
    );
    expect(
      _novDays(
        _ev('2026-11-02', {
          'freq': 'weekly',
          'days': [1, 2, 3, 4, 5],
        }),
      ).length,
      21,
    );
    // monthly on day 31: months without one are skipped
    final d31 = _ev('2026-10-31', {'freq': 'monthly'});
    expect(startsOn(d31, DateTime(2026, 11, 30)), isFalse);
    expect(startsOn(d31, DateTime(2026, 12, 31)), isTrue);
    // the first Monday of each month (2 Nov), the third Thursday (19 Nov), the last Monday (30 Nov)
    final firstMon = _ev('2026-10-05', {'freq': 'monthly', 'by': 'weekday'});
    expect(_novDays(firstMon), [2]);
    expect(startsOn(firstMon, DateTime(2026, 12, 7)), isTrue);
    expect(_novDays(_ev('2026-10-15', {'freq': 'monthly', 'by': 'weekday'})), [19]);
    final lastMon = _ev('2026-10-26', {'freq': 'monthly', 'by': 'lastWeekday'});
    expect(_novDays(lastMon), [30]);
    expect(startsOn(lastMon, DateTime(2026, 12, 28)), isTrue);
    // every 2 months; yearly
    expect(startsOn(_ev('2026-09-02', {'freq': 'monthly', 'interval': 2}), DateTime(2026, 11, 2)), isTrue);
    expect(startsOn(_ev('2026-10-02', {'freq': 'monthly', 'interval': 2}), DateTime(2026, 11, 2)), isFalse);
    expect(startsOn(_ev('2025-11-02', {'freq': 'yearly'}), DateTime(2026, 11, 2)), isTrue);
    // until (inclusive), and nothing before the first day
    expect(_novDays(_ev('2026-11-02', {'freq': 'weekly', 'until': '2026-11-16'})), [2, 9, 16]);
    expect(startsOn(_ev('2026-11-09', {'freq': 'weekly'}), DateTime(2026, 11, 2)), isFalse);
  });

  test('labels and the RRULE for invitations', () {
    expect(repeatLabel(_ev('2026-11-02', {'freq': 'weekly'})), 'Every week on Mon');
    expect(
      repeatLabel(
        _ev('2026-11-02', {
          'freq': 'weekly',
          'days': [1, 2, 3, 4, 5],
        }),
      ),
      'Every week on weekdays',
    );
    expect(
      repeatLabel(
        _ev('2026-11-02', {
          'freq': 'weekly',
          'interval': 2,
          'days': [1, 3],
        }),
      ),
      'Every 2 weeks on Mon, Wed',
    );
    expect(repeatLabel(_ev('2026-11-02', {'freq': 'monthly', 'by': 'weekday'})), 'Every month on the first Monday');
    expect(repeatLabel(_ev('2026-11-30', {'freq': 'monthly', 'by': 'lastWeekday'})), 'Every month on the last Monday');
    expect(repeatLabel(_ev('2026-11-16', {'freq': 'monthly', 'until': '2027-03-16'})), 'Every month on day 16 until 16 Mar 2027');
    expect(repeatLabel(_ev('2026-11-16', {'freq': 'daily', 'interval': 3})), 'Every 3 days');

    expect(
      repeatRule(
        _ev('2026-11-02', {
          'freq': 'weekly',
          'interval': 2,
          'days': [1, 3],
        }),
      ),
      'FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE',
    );
    expect(repeatRule(_ev('2026-11-19', {'freq': 'monthly', 'by': 'weekday'})), 'FREQ=MONTHLY;BYDAY=3TH');
    expect(repeatRule(_ev('2026-11-30', {'freq': 'monthly', 'by': 'lastWeekday'})), 'FREQ=MONTHLY;BYDAY=-1MO');
    expect(repeatRule(_ev('2026-11-16', {'freq': 'monthly'})), 'FREQ=MONTHLY;BYMONTHDAY=16');
    final allDay = _ev('2026-11-16', {'freq': 'yearly', 'until': '2030-11-16'})..['allDay'] = true;
    expect(repeatRule(allDay), 'FREQ=YEARLY;UNTIL=20301116');
    expect(repeatRule(_ev('2026-11-16', {'freq': 'daily', 'until': '2026-11-20'})), startsWith('FREQ=DAILY;UNTIL=20261120T'));
    expect(repeatRule(_ev('2026-11-16', null)), '');

    final e = _ev('2026-11-02', {'freq': 'weekly'});
    setOccurrenceStatus(e, '2026-11-09', EventStatus.cancelled);
    setOccurrenceStatus(e, '2026-11-16', EventStatus.done);
    setOccurrenceStatus(e, '2026-11-23', EventStatus.rescheduled);
    final inv = eventForInvite(e);
    expect(inv['rrule'], 'FREQ=WEEKLY;BYDAY=MO');
    expect(inv['exdates'], ['2026-11-09']); // completed and moved dates stay in the series; only cancelled ones go
    expect(inv.containsKey('tz'), isFalse); // time zone unknown
    deviceTimeZone = 'Asia/Singapore';
    addTearDown(() => deviceTimeZone = '');
    expect(eventForInvite(e)['tz'], 'Asia/Singapore');
    expect(eventForInvite(_ev('2026-11-02', null)).containsKey('tz'), isFalse); // one-off: UTC is enough
    expect(eventForInvite(_ev('2026-11-02', {'freq': 'weekly'})..['allDay'] = true).containsKey('tz'), isFalse);
  });

  test('each date is an occurrence with its own status, in the day list and Coming up', () {
    final cal = newCalendarItem('Team');
    final e = _ev('2026-11-02', {'freq': 'weekly'});
    (calendarOf(cal)['events'] as List).add(e);
    setOccurrenceStatus(e, '2026-11-09', EventStatus.done);

    final mon9 = eventsOn(cal, DateTime(2026, 11, 9)).single;
    expect(mon9['occurrence'], '2026-11-09');
    expect(mon9['date'], '2026-11-09');
    expect(EventStatus.of(mon9), EventStatus.done);
    expect(eventColor(cal, mon9), kDoneColor);
    expect(EventStatus.of(eventsOn(cal, DateTime(2026, 11, 16)).single), EventStatus.planned);
    expect(eventsOn(cal, DateTime(2026, 11, 10)), isEmpty);

    final coming = upcomingIn([OfficeItem('wp_1', 'Head office', cal)], DateTime(2026, 11, 2), days: 27);
    expect(coming.map((u) => u.start.day), [2, 9, 16, 23]);
    expect(coming.map((u) => u.start.hour).toSet(), {10});

    setOccurrenceStatus(e, '2026-11-09', EventStatus.planned);
    expect(e.containsKey('exceptions'), isFalse);
  });

  group('screens', () {
    late Map<String, dynamic> cal;
    late OfficeSession session;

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
      Get.put<CalendarApi>(FakeCalendarApi());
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

    testWidgets('a new event repeating on the first Monday of every month', (tester) async {
      await pump(tester, EventEditorPage(session: session, itemId: cal['id'] as String, day: DateTime(2026, 11, 2)));
      await tester.enterText(find.byKey(const ValueKey('event-title')), 'Monthly review');
      await tester.ensureVisible(find.byKey(const ValueKey('event-repeat')));
      await tester.tap(find.byKey(const ValueKey('event-repeat')));
      await tester.pumpAndSettle();
      expect(find.text('Every week on Monday'), findsWidgets);
      expect(find.text('Every month on day 2'), findsWidgets);
      await tester.tap(find.text('Every month on the first Monday').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('repeat-summary')), findsOneWidget);
      expect(find.text('Every month on the first Monday'), findsWidgets);
      await tester.ensureVisible(find.byKey(const ValueKey('repeat-interval')));
      await shot(tester, 'event_repeat');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final e = calendarEvents(cal).single;
      expect(e['repeat'], {'freq': 'monthly', 'by': 'weekday', 'interval': 1});
      expect(startsOn(e, DateTime(2026, 12, 7)), isTrue);
      expect(startsOn(e, DateTime(2027, 1, 4)), isTrue);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('one date of a repeating event: completed, then another moved to a new date', (tester) async {
      final e = _ev('2026-11-02', {'freq': 'weekly'});
      (calendarOf(cal)['events'] as List).add(e);
      await pump(tester, CalendarPage(session: session, itemId: cal['id'] as String, today: DateTime(2026, 11, 9)));
      expect(find.text('Every week on Mon'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('event-status-${e['id']}')));
      await tester.pumpAndSettle();
      expect(find.text('This date only: Mon 9 Nov 2026'), findsOneWidget);
      await tester.tap(find.text('Completed'));
      await tester.pumpAndSettle();
      expect(e['exceptions'], {'2026-11-09': 'done'});
      expect(find.text('Completed'), findsOneWidget);
      await shot(tester, 'event_repeat_done');
      await tester.pump(const Duration(seconds: 5));

      // move 16 Nov to Tue 17 Nov, 2 PM
      await tester.pumpWidget(const SizedBox());
      await pump(
        tester,
        EventEditorPage(
          session: session,
          itemId: cal['id'] as String,
          day: DateTime(2026, 11, 17),
          rescheduleOf: e['id'] as String,
          rescheduleDate: '2026-11-16',
          rescheduleStart: '14:00',
        ),
      );
      expect(find.byKey(const ValueKey('event-repeat')), findsNothing); // the moved date is a one-off
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final moved = calendarEvents(cal).firstWhere((x) => x['id'] != e['id']);
      expect(moved['date'], '2026-11-17');
      expect(moved['start'], '14:00');
      expect(moved.containsKey('repeat'), isFalse);
      expect(moved['rescheduledFrom'], e['id']);
      expect(moved['rescheduledFromDate'], '2026-11-16');
      expect(e['exceptions'], {'2026-11-09': 'done', '2026-11-16': 'rescheduled'});
      expect(eventColor(cal, eventsOn(cal, DateTime(2026, 11, 16)).single), kRescheduledColor);
      expect(startsOn(e, DateTime(2026, 11, 23)), isTrue); // the rest of the series carries on
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
