import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_office/api/api_client.dart';
import 'package:smart_office/app/theme.dart';
import 'package:smart_office/models/user.dart';
import 'package:smart_office/modules/calendar/calendar_page.dart';
import 'package:smart_office/modules/office/office_session.dart';
import 'package:smart_office/office/calendar_doc.dart';
import 'package:smart_office/office/office_doc.dart';
import 'package:smart_office/services/auth_service.dart';
import 'package:smart_office/services/calendar_api.dart';
import 'package:smart_office/services/holiday_api.dart';
import 'package:smart_office/services/office_api.dart';
import 'package:smart_office/services/theme_controller.dart';

import 'screens_test.dart' show FakeOfficeApi, freePlan, loadFonts, shot;

class FakeHolidayApi extends HolidayApi {
  final asked = <String>[];
  @override
  Future<List<Country>> countries() async => const [Country('AU', 'Australia'), Country('SG', 'Singapore'), Country('GB', 'United Kingdom')];
  @override
  Future<List<Map<String, dynamic>>> holidays(String country, int year) async {
    asked.add('$country $year');
    return [
      {'date': '$year-10-20', 'name': 'Deepavali'},
      {'date': '$year-12-25', 'name': 'Christmas Day'},
    ];
  }
}

class FakeCalendarApi extends CalendarApi {
  FakeCalendarApi() : super(ApiClient());
  final calls = <String>[];
  @override
  Future<({List<String> sent, List<String> failed})> sendInvite({
    required String calendar,
    required Map<String, dynamic> event,
    required List<({String name, String email})> guests,
    bool cancel = false,
    String note = '',
  }) async {
    calls.add('${cancel ? 'CANCEL' : 'REQUEST'} ${event['title']} seq=${event['sequence']} to=${guests.map((g) => g.email).join(',')}');
    return (sent: [for (final g in guests) g.email], failed: <String>[]);
  }

  @override
  Future<void> sendCalendar({required String calendar, required List<Map<String, dynamic>> events, required String email, String note = ''}) async {
    calls.add('CALENDAR $calendar ${events.length} to=$email');
  }
}

void main() {
  setUpAll(loadFonts);

  test('events by day, several days, and invitations in UTC', () {
    final cal = newCalendarItem('Team');
    expect(itemSubtitle(cal), 'Calendar · 0 events');
    expect(
      countKinds({
        'items': [cal],
      }),
      {'notes': 0, 'designs': 0, 'minutes': 0, 'calendars': 1},
    );
    final e = newEvent(day: DateTime(2026, 10, 20))
      ..['title'] = 'Offsite'
      ..['endDate'] = '2026-10-22'
      ..['start'] = '09:30'
      ..['end'] = '11:00';
    (calendarOf(cal)['events'] as List).add(e);
    expect(eventsOn(cal, DateTime(2026, 10, 21)).single['title'], 'Offsite');
    expect(eventsOn(cal, DateTime(2026, 10, 23)), isEmpty);
    final inv = eventForInvite(e);
    expect(inv['uid'], e['id']);
    expect(inv['endDate'], '2026-10-22');
    expect(inv['startUtc'], '${DateTime(2026, 10, 20, 9, 30).toUtc().toIso8601String().substring(0, 19)}Z');
    expect(inv['when'], contains('Tue, 20 Oct 2026'));
    e['allDay'] = true;
    expect(eventForInvite(e)['startUtc'], '');

    setHolidays(cal, enabled: true, country: 'SG', countryName: 'Singapore');
    expect(needsHolidayYear(cal, 2026), isTrue);
    setHolidayYear(cal, 2026, [
      {'date': '2026-10-20', 'name': 'Deepavali'},
    ]);
    expect(holidaysOnDay(cal, DateTime(2026, 10, 20)).single['name'], 'Deepavali');
    expect(holidayEvents(cal).single['uid'], 'hol-SG-2026-10-20');
    setHolidays(cal, enabled: false);
    expect(holidaysOnDay(cal, DateTime(2026, 10, 20)), isEmpty);
  });

  group('calendar screen', () {
    late FakeCalendarApi calendarApi;
    late OfficeSession session;
    late Map<String, dynamic> cal;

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

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        GetMaterialApp(
          theme: buildTheme(),
          debugShowCheckedModeBanner: false,
          home: CalendarPage(session: session, itemId: cal['id'] as String, today: DateTime(2026, 10, 17)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('public holidays, then add, change and delete an event with a guest', (tester) async {
      await pump(tester);
      expect(find.text('October 2026'), findsOneWidget);
      expect(find.text('Add public holidays?'), findsOneWidget);
      await shot(tester, 'calendar_empty');

      // the account's country is used straight away: no country to pick
      expect(find.text('I’ll mark the public holidays in Singapore for you.'), findsOneWidget);
      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
      expect(holidaysOn(cal), isTrue);
      expect(holidaySettings(cal)!['countryName'], 'Singapore');
      expect(find.text('Add public holidays?'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('day-2026-10-20')));
      await tester.pumpAndSettle();
      expect(find.text('Deepavali'), findsOneWidget);
      await shot(tester, 'calendar_holiday');

      // add an event with a guest
      await tester.tap(find.byTooltip('New event'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('event-title')), 'Team lunch');
      await tester.dragUntilVisible(find.byTooltip('Add guest'), find.byType(ListView).last, const Offset(0, -200));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('guest-email')), 'bo@example.com');
      await tester.tap(find.byTooltip('Add guest'));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(find.text('Email invitations when I save'), find.byType(ListView).last, const Offset(0, -200));
      expect(find.text('Email invitations when I save'), findsOneWidget);
      await shot(tester, 'calendar_event_editor');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final ev = calendarEvents(cal).single;
      expect(ev['title'], 'Team lunch');
      expect(ev['date'], '2026-10-20');
      expect(ev['invited'], ['bo@example.com']);
      expect(calendarApi.calls, ['REQUEST Team lunch seq=0 to=bo@example.com']);
      expect(find.text('Team lunch'), findsOneWidget);
      await shot(tester, 'calendar_day');

      // change it: the guests get an update with a higher sequence
      await tester.tap(find.text('Team lunch'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('event-title')), 'Team lunch at Bay');
      await tester.ensureVisible(find.text('Email the changes to guests'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(calendarApi.calls.last, 'REQUEST Team lunch at Bay seq=1 to=bo@example.com');
      await tester.pump(const Duration(seconds: 5)); // the "emailed" message goes
      await tester.drag(find.byType(ListView).first, const Offset(0, -400)); // clear of the + Event button
      await tester.pumpAndSettle();

      // delete it and tell the guest
      await tester.tap(find.text('Team lunch at Bay'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete event'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete & tell guests'));
      await tester.pumpAndSettle();
      expect(calendarEvents(cal), isEmpty);
      expect(calendarApi.calls.last, 'CANCEL Team lunch at Bay seq=2 to=bo@example.com');
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('send the whole calendar to another calendar', (tester) async {
      (calendarOf(cal)['events'] as List).add(newEvent(day: DateTime(2026, 10, 18))..['title'] = 'Yoga');
      setHolidays(cal, enabled: false);
      await pump(tester);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send all events by email'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Email address'), 'me@gmail.com');
      await tester.tap(find.text('Send'));
      await tester.pumpAndSettle();
      expect(calendarApi.calls, ['CALENDAR Team calendar 1 to=me@gmail.com']);
      await tester.pump(const Duration(seconds: 4));
    });
    testWidgets('calendar settings send events to another calendar on add, change and delete', (tester) async {
      setHolidays(cal, enabled: false);
      await pump(tester);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Calendar settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('sync-enabled')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('sync-email')), 'Me@Gmail.com');
      await tester.tap(find.byKey(const ValueKey('sync-onUpdate'))); // not for changes
      await tester.pumpAndSettle();
      await shot(tester, 'calendar_settings');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(syncSettings(cal), containsPair('email', 'me@gmail.com'));
      expect(syncSettings(cal)['onUpdate'], false);
      expect(find.byTooltip('Sending to me@gmail.com'), findsOneWidget);

      await tester.tap(find.byTooltip('New event'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('event-title')), 'Dentist');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(calendarApi.calls, ['REQUEST Dentist seq=0 to=me@gmail.com']);
      expect(calendarEvents(cal).single['syncedAt'], isNotNull);

      // a change is not sent (turned off)
      await tester.tap(find.text('Dentist'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('event-title')), 'Dentist (moved)');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(calendarApi.calls.length, 1);

      // deleting sends a cancellation
      await tester.tap(find.text('Dentist (moved)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete event'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      expect(calendarApi.calls.last, 'CANCEL Dentist (moved) seq=1 to=me@gmail.com');
      await tester.pump(const Duration(seconds: 4));
    });
  });
}
