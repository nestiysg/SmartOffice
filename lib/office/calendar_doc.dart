// The "Calendar" item in an Office. Saved in the Office JSON like the other items:
//
//   { id, kind: 'calendar', name, createdAt, updatedAt,
//     pages: [ {objects: [], lines: {}} ],        // so older website code that expects pages is happy
//     calendar: {
//       holidays: { enabled, country: 'SG', countryName: 'Singapore',
//                   years: { '2026': [ {date: '2026-01-01', name: "New Year's Day"} ] } },
//       events: [ { id, title, date: 'YYYY-MM-DD', endDate: 'YYYY-MM-DD' (last day, optional),
//                   allDay, start: 'HH:mm', end: 'HH:mm', location, notes, color,
//                   guests: [ {name, email} ], sequence, invitedAt,
//                   status: 'done' | 'cancelled' | 'rescheduled' (absent = planned),
//                   series, rescheduledFrom, rescheduledTo,
//                   repeat: { freq: 'daily' | 'weekly' | 'monthly' | 'yearly', interval: 1,
//                             days: [1..7] (weekly, Monday = 1),
//                             by: 'date' | 'weekday' | 'lastWeekday' (monthly),
//                             until: 'YYYY-MM-DD' (optional) },
//                   exceptions: { 'YYYY-MM-DD': 'done' | 'cancelled' | 'rescheduled' } } ] } }
//
// Rescheduling keeps the old event (status 'rescheduled') and adds a new one; both share a
// `series` id and point at each other, so the whole chain shows as a timeline. The last event
// of a series decides its outcome: completed colours the whole series green, cancelled red.
//
// A repeating event is one entry; `date` is its first day. Monthly 'weekday' repeats on the same
// weekday of the same week as the first date (the third Monday), 'lastWeekday' on the last one.
// Each date it happens on is an occurrence: a copy with that `date` and `occurrence` set, and the
// status of that date from `exceptions` (completed, cancelled or rescheduled to a new event).
//
// Times are the phone's local time; invitations send them as UTC.

import 'package:intl/intl.dart';

import '../models/user.dart';
import 'minutes_share.dart' show ymd;
import 'office_doc.dart';

/// Event colours: name -> ARGB.
const Map<String, int> kEventColors = {
  'coral': 0xFFEA7F74,
  'teal': 0xFF4FB3C9,
  'lavender': 0xFF9D8DE4,
  'mint': 0xFF4CB98A,
  'amber': 0xFFF0AE57,
  'pink': 0xFFE58BBE,
};

/// Status colours: completed green, cancelled red, rescheduled pink.
const kDoneColor = 0xFF3FAE6A;
const kCancelledColor = 0xFFE05252;
const kRescheduledColor = 0xFFEC6FB0;

/// What happened to an event.
enum EventStatus {
  planned(''),
  done('done'),
  cancelled('cancelled'),
  rescheduled('rescheduled');

  const EventStatus(this.id);
  final String id;

  static EventStatus of(Map e) => values.firstWhere((s) => s.id == strOf(e['status']), orElse: () => planned);

  String get label => switch (this) {
    planned => 'Planned',
    done => 'Completed',
    cancelled => 'Cancelled',
    rescheduled => 'Rescheduled',
  };
}

/// The events in [e]'s reschedule series, earliest first (just [e] when it has none).
List<Map<String, dynamic>> eventSeries(Map<String, dynamic> item, Map e) {
  final series = strOf(e['series']);
  if (series.isEmpty) return [e.cast<String, dynamic>()];
  final all = calendarEvents(item).where((x) => strOf(x['series']) == series).toList();
  final byId = {for (final x in all) strOf(x['id']): x};
  // follow the links from the first event; anything unlinked goes after, by date
  final first = all.where((x) => !byId.containsKey(strOf(x['rescheduledFrom']))).toList()..sort((a, b) => eventStart(a).compareTo(eventStart(b)));
  final out = <Map<String, dynamic>>[];
  for (Map<String, dynamic>? x = first.firstOrNull; x != null && !out.contains(x); x = byId[strOf(x['rescheduledTo'])]) {
    out.add(x);
  }
  for (final x in all..sort((a, b) => eventStart(a).compareTo(eventStart(b)))) {
    if (!out.contains(x)) out.add(x);
  }
  return out;
}

/// How [e] shows on the calendar: the outcome of its series (completed or cancelled) wins,
/// then its own status, then its colour.
EventStatus shownStatus(Map<String, dynamic> item, Map e) {
  final last = eventSeries(item, e).last;
  final outcome = EventStatus.of(last);
  if (outcome == EventStatus.done || outcome == EventStatus.cancelled) return outcome;
  return EventStatus.of(e);
}

/// The colour [e] shows in, as ARGB.
int eventColor(Map<String, dynamic> item, Map e) => switch (shownStatus(item, e)) {
  EventStatus.done => kDoneColor,
  EventStatus.cancelled => kCancelledColor,
  EventStatus.rescheduled => kRescheduledColor,
  EventStatus.planned => kEventColors[strOf(e['color'])] ?? kEventColors['coral']!,
};

/// A copy of [old] moved to [day] (and [start], keeping its length), not yet in the calendar.
/// [linkReschedule] joins them into one series once the copy is saved.
Map<String, dynamic> rescheduledCopy(Map old, DateTime day, {String? start}) {
  final e = Map<String, dynamic>.from(old)
    // a date of a repeating event moves on its own, as a one-off event
    ..remove('repeat')
    ..remove('exceptions')
    ..remove('occurrence')
    ..remove('status')
    ..remove('rescheduledTo')
    ..remove('invitedAt')
    ..remove('invited')
    ..remove('syncedAt')
    ..['id'] = newId('ev')
    ..['sequence'] = 0
    ..['guests'] = [for (final g in listOf(old['guests']).whereType<Map>()) Map<String, dynamic>.from(g)];
  final days = dayOf(lastDay(old)).difference(dayOf(strOf(old['date']))).inDays;
  e['date'] = ymd(day);
  e['endDate'] = days > 0 ? ymd(day.add(Duration(days: days))) : '';
  if (old['allDay'] != true && start != null) {
    final length = eventEnd(old).difference(eventStart(old));
    e['start'] = start;
    final end = eventStart(e).add(length);
    e['end'] = DateFormat('HH:mm').format(end);
    if (ymd(end) != strOf(e['date'])) e['endDate'] = ymd(end);
  }
  e['rescheduledFrom'] = strOf(old['id']);
  return e;
}

/// Marks [old] as rescheduled to [next] and puts both in one series.
void linkReschedule(Map old, Map next) {
  final series = strOf(old['series']).isNotEmpty ? strOf(old['series']) : strOf(old['id']);
  old
    ..['series'] = series
    ..['status'] = EventStatus.rescheduled.id
    ..['rescheduledTo'] = strOf(next['id']);
  next
    ..['series'] = series
    ..['rescheduledFrom'] = strOf(old['id']);
}

/// Sets [e]'s status (planned clears it).
void setEventStatus(Map e, EventStatus s) {
  if (s == EventStatus.planned) {
    e.remove('status');
  } else {
    e['status'] = s.id;
  }
}

Map<String, dynamic> newCalendarItem(String name) => newItem(ItemKind.calendar, name)..['calendar'] = <String, dynamic>{'events': <dynamic>[]};

Map<String, dynamic> calendarOf(Map<String, dynamic> item) {
  if (item['calendar'] is! Map<String, dynamic>) {
    item['calendar'] = item['calendar'] is Map ? Map<String, dynamic>.from(item['calendar'] as Map) : <String, dynamic>{};
  }
  final cal = item['calendar'] as Map<String, dynamic>;
  if (cal['events'] is! List) cal['events'] = <dynamic>[];
  return cal;
}

List<Map<String, dynamic>> calendarEvents(Map<String, dynamic> item) => (calendarOf(item)['events'] as List).whereType<Map<String, dynamic>>().toList();

/// Holiday settings, or null if the person hasn't chosen yet.
Map<String, dynamic>? holidaySettings(Map<String, dynamic> item) {
  final cal = calendarOf(item);
  final h = cal['holidays'];
  if (h is Map<String, dynamic>) return h;
  if (h is Map) return cal['holidays'] = Map<String, dynamic>.from(h);
  return null;
}

bool holidaysOn(Map<String, dynamic> item) => holidaySettings(item)?['enabled'] == true;

DateTime dayOf(String ymdText) => DateTime.parse(ymdText);
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// The event's last day (same as its first unless it spans days).
String lastDay(Map e) {
  final end = strOf(e['endDate']);
  return end.isNotEmpty && end.compareTo(strOf(e['date'])) > 0 ? end : strOf(e['date']);
}

/* ---------------- repeating events ---------------- */

/// The phone's IANA time zone ("Asia/Singapore"), set at start-up. Invitations of repeating
/// timed events send it, so guests' calendars repeat on the right local weekday and time
/// (their times are in UTC, where 7 AM Monday in Singapore is still Sunday). '' if unknown.
String deviceTimeZone = '';

const kRepeatFreqs = ['daily', 'weekly', 'monthly', 'yearly'];

/// Whether [e] repeats.
bool repeats(Map e) => e['repeat'] is Map && kRepeatFreqs.contains(strOf((e['repeat'] as Map)['freq']));

Map repeatOf(Map e) => repeats(e) ? e['repeat'] as Map : const {};

int _daysBetween(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

DateTime _plusDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// How many days an event (or each occurrence) lasts after its first day.
int eventSpan(Map e) => _daysBetween(dayOf(strOf(e['date'])), dayOf(lastDay(e)));

/// The week of the month [d] is in: 1 for days 1–7, 2 for 8–14…
int weekOfMonth(DateTime d) => (d.day - 1) ~/ 7 + 1;

/// Whether [d] is the last such weekday of its month.
bool isLastWeekday(DateTime d) => _plusDays(d, 7).month != d.month;

/// The weekdays a weekly repeat happens on (Monday = 1), the first day's by default.
List<int> repeatDays(Map e) {
  final days = listOf(repeatOf(e)['days']).map((v) => numOr(v, 0).toInt()).where((d) => d >= 1 && d <= 7).toSet().toList()..sort();
  return days.isEmpty ? [dayOf(strOf(e['date'])).weekday] : days;
}

/// Whether an occurrence of [e] starts on [day].
bool startsOn(Map e, DateTime day) {
  final first = dayOf(strOf(e['date']));
  final n = _daysBetween(first, day);
  if (n < 0) return false;
  if (!repeats(e)) return n == 0;
  final r = repeatOf(e);
  final until = strOf(r['until']);
  if (until.isNotEmpty && ymd(day).compareTo(until) > 0) return false;
  final every = numOr(r['interval'], 1).toInt().clamp(1, 999);
  switch (strOf(r['freq'])) {
    case 'daily':
      return n % every == 0;
    case 'weekly':
      if (!repeatDays(e).contains(day.weekday)) return false;
      final weeks = _daysBetween(_plusDays(first, 1 - first.weekday), _plusDays(day, 1 - day.weekday)) ~/ 7;
      return weeks % every == 0;
    case 'monthly':
      final months = (day.year - first.year) * 12 + day.month - first.month;
      if (months % every != 0) return false;
      return switch (strOf(r['by'])) {
        'weekday' => day.weekday == first.weekday && weekOfMonth(day) == weekOfMonth(first),
        'lastWeekday' => day.weekday == first.weekday && isLastWeekday(day),
        _ => day.day == first.day,
      };
    case 'yearly':
      return (day.year - first.year) % every == 0 && day.month == first.month && day.day == first.day;
  }
  return false;
}

/// The occurrence of [e] starting on [start]: a copy with that date, marked as an occurrence,
/// with that date's status. A one-off event is returned as it is.
Map<String, dynamic> occurrenceOf(Map e, DateTime start) {
  if (!repeats(e)) return e.cast<String, dynamic>();
  final d = ymd(start);
  final span = eventSpan(e);
  final o = Map<String, dynamic>.from(e)
    ..remove('exceptions')
    ..remove('status')
    ..['date'] = d
    ..['endDate'] = span > 0 ? ymd(_plusDays(start, span)) : ''
    ..['occurrence'] = d;
  final ex = e['exceptions'];
  if (ex is Map && ex[d] != null) o['status'] = strOf(ex[d]);
  return o;
}

/// The day the occurrence of [e] covering [day] started on, or null if none covers it.
DateTime? occurrenceStartFor(Map e, DateTime day) {
  final span = eventSpan(e);
  for (var k = 0; k <= span; k++) {
    final s = _plusDays(day, -k);
    if (startsOn(e, s)) return s;
  }
  return null;
}

bool occursOn(Map e, DateTime day) {
  if (!repeats(e)) {
    final d = ymd(day);
    return strOf(e['date']).compareTo(d) <= 0 && lastDay(e).compareTo(d) >= 0;
  }
  return occurrenceStartFor(e, day) != null;
}

/// The occurrences of [e] (or [e] itself) that touch [from]..[to], each with its start day.
List<(DateTime, Map<String, dynamic>)> occurrencesBetween(Map e, DateTime from, DateTime to) {
  if (!repeats(e)) {
    final first = dayOf(strOf(e['date'])), last = dayOf(lastDay(e));
    return last.isBefore(from) || first.isAfter(to) ? const [] : [(first, e.cast<String, dynamic>())];
  }
  final out = <(DateTime, Map<String, dynamic>)>[];
  for (var d = _plusDays(from, -eventSpan(e)); !d.isAfter(to); d = _plusDays(d, 1)) {
    if (startsOn(e, d)) out.add((d, occurrenceOf(e, d)));
  }
  return out;
}

/// Sets the status of one date of a repeating event (planned clears it).
void setOccurrenceStatus(Map e, String date, EventStatus s) {
  final ex = e['exceptions'] is Map ? Map<String, dynamic>.from(e['exceptions'] as Map) : <String, dynamic>{};
  if (s == EventStatus.planned) {
    ex.remove(date);
  } else {
    ex[date] = s.id;
  }
  if (ex.isEmpty) {
    e.remove('exceptions');
  } else {
    e['exceptions'] = ex;
  }
}

const _weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _nth = ['first', 'second', 'third', 'fourth', 'fifth'];

/// "Every 2 weeks on Mon, Wed until 31 Dec 2026" and so on ('' for a one-off event).
String repeatLabel(Map e) {
  if (!repeats(e)) return '';
  final r = repeatOf(e);
  final first = dayOf(strOf(e['date']));
  final n = numOr(r['interval'], 1).toInt().clamp(1, 999);
  String every(String one, String many) => n == 1 ? 'Every $one' : 'Every $n $many';
  final day = _weekdayNames[first.weekday - 1];
  var text = switch (strOf(r['freq'])) {
    'daily' => every('day', 'days'),
    'weekly' => () {
      final days = repeatDays(e);
      final names = days.length == 5 && days.every((d) => d <= 5) ? 'weekdays' : days.map((d) => _weekdayNames[d - 1].substring(0, 3)).join(', ');
      return '${every('week', 'weeks')} on $names';
    }(),
    'monthly' => switch (strOf(r['by'])) {
      'weekday' => '${every('month', 'months')} on the ${_nth[weekOfMonth(first) - 1]} $day',
      'lastWeekday' => '${every('month', 'months')} on the last $day',
      _ => '${every('month', 'months')} on day ${first.day}',
    },
    _ => '${every('year', 'years')} on ${DateFormat('d MMM').format(first)}',
  };
  final until = strOf(r['until']);
  if (until.isNotEmpty) text += ' until ${DateFormat('d MMM y').format(dayOf(until))}';
  return text;
}

/// The repeat as an iCalendar RRULE (for invitations), or ''.
String repeatRule(Map e) {
  if (!repeats(e)) return '';
  final r = repeatOf(e);
  final first = dayOf(strOf(e['date']));
  const codes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
  final n = numOr(r['interval'], 1).toInt().clamp(1, 999);
  final parts = ['FREQ=${strOf(r['freq']).toUpperCase()}', if (n > 1) 'INTERVAL=$n'];
  switch (strOf(r['freq'])) {
    case 'weekly':
      parts.add('BYDAY=${repeatDays(e).map((d) => codes[d - 1]).join(',')}');
    case 'monthly':
      parts.add(switch (strOf(r['by'])) {
        'weekday' => 'BYDAY=${weekOfMonth(first)}${codes[first.weekday - 1]}',
        'lastWeekday' => 'BYDAY=-1${codes[first.weekday - 1]}',
        _ => 'BYMONTHDAY=${first.day}',
      });
  }
  final until = strOf(r['until']);
  if (until.isNotEmpty) {
    final u = dayOf(until);
    parts.add(
      e['allDay'] == true
          ? 'UNTIL=${DateFormat('yyyyMMdd').format(u)}'
          : 'UNTIL=${_utc(DateTime(u.year, u.month, u.day, 23, 59, 59)).replaceAll(RegExp('[-:]'), '')}',
    );
  }
  return parts.join(';');
}

/// Events on [day] (each date of a repeating event as its occurrence): all-day first, then by start time.
List<Map<String, dynamic>> eventsOn(Map<String, dynamic> item, DateTime day) {
  final list = <Map<String, dynamic>>[];
  for (final e in calendarEvents(item)) {
    if (!repeats(e)) {
      if (occursOn(e, day)) list.add(e);
      continue;
    }
    final s = occurrenceStartFor(e, day);
    if (s != null) list.add(occurrenceOf(e, s));
  }
  list.sort((a, b) {
    final aa = a['allDay'] == true ? '' : strOf(a['start']);
    final bb = b['allDay'] == true ? '' : strOf(b['start']);
    return aa.compareTo(bb);
  });
  return list;
}

/// Public holidays on [day] (when holidays are on).
List<Map<String, dynamic>> holidaysOnDay(Map<String, dynamic> item, DateTime day) {
  if (!holidaysOn(item)) return const [];
  final years = holidaySettings(item)!['years'];
  if (years is! Map) return const [];
  final list = years['${day.year}'];
  if (list is! List) return const [];
  final d = ymd(day);
  return list.whereType<Map<String, dynamic>>().where((h) => h['date'] == d).toList();
}

/// Whether holidays for [year] still need fetching.
bool needsHolidayYear(Map<String, dynamic> item, int year) {
  if (!holidaysOn(item)) return false;
  final years = holidaySettings(item)!['years'];
  return years is! Map || years['$year'] is! List;
}

/// Saves the holidays of one year.
void setHolidayYear(Map<String, dynamic> item, int year, List<Map<String, dynamic>> days) {
  final h = holidaySettings(item)!;
  if (h['years'] is! Map<String, dynamic>) h['years'] = <String, dynamic>{...?(h['years'] as Map?)?.cast<String, dynamic>()};
  (h['years'] as Map<String, dynamic>)['$year'] = days;
}

/// Turns public holidays on for [country] (fetched years are cleared), or off.
void setHolidays(Map<String, dynamic> item, {required bool enabled, String? country, String? countryName}) {
  final cal = calendarOf(item);
  final old = holidaySettings(item);
  final sameCountry = old != null && old['country'] == country;
  cal['holidays'] = <String, dynamic>{
    'enabled': enabled,
    'country': country ?? old?['country'],
    'countryName': countryName ?? old?['countryName'],
    'years': sameCountry ? (old['years'] ?? <String, dynamic>{}) : <String, dynamic>{},
  };
}

Map<String, dynamic> newEvent({required DateTime day, String title = ''}) {
  final now = DateTime.now();
  final start = DateTime(day.year, day.month, day.day, now.hour + 1);
  return {
    'id': newId('ev'),
    'title': title,
    'date': ymd(day),
    'endDate': '',
    'allDay': false,
    'start': DateFormat('HH:mm').format(start),
    'end': DateFormat('HH:mm').format(start.add(const Duration(hours: 1))),
    'location': '',
    'notes': '',
    'color': 'coral',
    'guests': <dynamic>[],
    'sequence': 0,
  };
}

DateTime _at(String date, String hhmm) {
  final d = dayOf(date);
  final p = hhmm.split(':');
  return DateTime(d.year, d.month, d.day, p.isNotEmpty ? int.tryParse(p[0]) ?? 0 : 0, p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0);
}

DateTime eventStart(Map e) => e['allDay'] == true ? dayOf(strOf(e['date'])) : _at(strOf(e['date']), strOf(e['start']));
DateTime eventEnd(Map e) {
  if (e['allDay'] == true) return dayOf(lastDay(e));
  final end = _at(lastDay(e), strOf(e['end']).isEmpty ? strOf(e['start']) : strOf(e['end']));
  final start = eventStart(e);
  return end.isAfter(start) ? end : start.add(const Duration(hours: 1));
}

String _utc(DateTime d) => '${DateFormat("yyyy-MM-dd'T'HH:mm:ss").format(d.toUtc())}Z';

String _gmt(DateTime d) {
  final o = d.timeZoneOffset;
  final h = o.inMinutes.abs() ~/ 60, m = o.inMinutes.abs() % 60;
  return 'GMT${o.isNegative ? '-' : '+'}$h${m == 0 ? '' : ':${m.toString().padLeft(2, '0')}'}';
}

/// "Tue, 20 Oct 2026, 9:30 – 10:30 AM (GMT+8)", "Mon, 2 – Tue, 3 Nov 2026 (all day)".
String eventWhen(Map e) {
  final s = eventStart(e), en = eventEnd(e);
  final day = DateFormat('EEE, d MMM y');
  final multi = lastDay(e) != strOf(e['date']);
  if (e['allDay'] == true) {
    return multi ? '${DateFormat('EEE, d MMM').format(s)} – ${day.format(en)} (all day)' : '${day.format(s)} (all day)';
  }
  final t = DateFormat.jm();
  return multi
      ? '${day.format(s)}, ${t.format(s)} – ${day.format(en)}, ${t.format(en)} (${_gmt(s)})'
      : '${day.format(s)}, ${t.format(s)} – ${t.format(en)} (${_gmt(s)})';
}

/// The event as calendar.php expects it.
Map<String, dynamic> eventForInvite(Map e) => {
  'uid': strOf(e['id']),
  'sequence': numOr(e['sequence'], 0).toInt(),
  'title': strOf(e['title']),
  'allDay': e['allDay'] == true,
  'date': strOf(e['date']),
  'endDate': lastDay(e) == strOf(e['date']) ? '' : lastDay(e),
  'startUtc': e['allDay'] == true ? '' : _utc(eventStart(e)),
  'endUtc': e['allDay'] == true ? '' : _utc(eventEnd(e)),
  'location': strOf(e['location']),
  'notes': strOf(e['notes']),
  'when': repeats(e) ? '${eventWhen(e)} · ${repeatLabel(e)}' : eventWhen(e),
  // repeating events: the RRULE and the dates left out. Only cancelled dates: a date moved to a
  // new event stays in guests' calendars too (only cancelling sends a cancellation)
  'rrule': repeatRule(e),
  if (repeats(e) && e['allDay'] != true && deviceTimeZone.isNotEmpty) 'tz': deviceTimeZone,
  'exdates': [
    if (repeats(e) && e['exceptions'] is Map)
      for (final d in (e['exceptions'] as Map).entries)
        if (d.value == EventStatus.cancelled.id) d.key,
  ],
};

/// Public holidays as all-day events (for "Email this calendar").
List<Map<String, dynamic>> holidayEvents(Map<String, dynamic> item) {
  final h = holidaySettings(item);
  if (h == null || h['enabled'] != true || h['years'] is! Map) return const [];
  return [
    for (final list in (h['years'] as Map).values)
      if (list is List)
        for (final d in list.whereType<Map>())
          {
            'uid': 'hol-${h['country']}-${d['date']}',
            'sequence': 0,
            'title': strOf(d['name']),
            'allDay': true,
            'date': strOf(d['date']),
            'endDate': '',
            'startUtc': '',
            'endUtc': '',
            'location': '',
            'notes': 'Public holiday (${strOf(h['countryName'])})',
            'when': '',
          },
  ];
}

List<({String name, String email})> guestsOf(Map e) => [
  for (final g in listOf(e['guests']).whereType<Map>())
    if (strOf(g['email']).isNotEmpty) (name: strOf(g['name']), email: strOf(g['email'])),
];

/* ---------------- sending events to another calendar (per calendar) ---------------- */

/// What the calendar sends to another calendar (e.g. the person's Google or Outlook
/// calendar) as email invitations: `{enabled, email, onCreate, onUpdate, onDelete}`.
Map<String, dynamic> syncSettings(Map<String, dynamic> item) {
  final cal = calendarOf(item);
  final s = cal['sync'];
  if (s is Map<String, dynamic>) return s;
  return cal['sync'] = <String, dynamic>{
    'enabled': false,
    'email': '',
    'onCreate': true,
    'onUpdate': true,
    'onDelete': true,
    if (s is Map) ...s.cast<String, dynamic>(),
  };
}

enum CalendarChange { create, update, delete }

/// The other calendar's email when [change] should be sent there, else null.
String? syncTarget(Map<String, dynamic> item, CalendarChange change, {Map? event}) {
  final s = syncSettings(item);
  final email = strOf(s['email']).trim();
  if (s['enabled'] != true || email.isEmpty) return null;
  final on = switch (change) {
    CalendarChange.create => s['onCreate'] != false,
    CalendarChange.update => s['onUpdate'] != false,
    // only events the other calendar has
    CalendarChange.delete => s['onDelete'] != false && event?['syncedAt'] != null,
  };
  return on ? email : null;
}

/* ---------------- tasks from meeting minutes ---------------- */

/// Puts an action item (that is yours) on [item]'s calendar as an all-day event on its
/// due date, or updates the one added before. Returns the event and whether it is new.
(Map<String, dynamic>, bool) upsertTaskEvent(
  Map<String, dynamic> item, {
  required String key,
  required String task,
  required String due,
  required String meeting,
}) {
  final id = 'task-${key.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '-')}';
  final events = calendarOf(item)['events'] as List;
  Map<String, dynamic>? e;
  for (final x in events.whereType<Map<String, dynamic>>()) {
    if (x['id'] == id) e = x;
  }
  final isNew = e == null;
  final ev = e ?? (newEvent(day: dayOf(due))..['id'] = id);
  ev
    ..['title'] = 'Task: $task'
    ..['date'] = due
    ..['endDate'] = ''
    ..['allDay'] = true
    ..['color'] = 'amber'
    ..['notes'] = 'Action item from the minutes of “$meeting”.';
  if (!isNew && ev['syncedAt'] != null) ev['sequence'] = numOr(ev['sequence'], 0).toInt() + 1;
  if (isNew) events.add(ev);
  return (ev, isNew);
}
