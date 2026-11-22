import 'package:get/get.dart';

import '../api/api_client.dart';
import '../models/user.dart';
import '../office/calendar_doc.dart';
import '../office/minutes_share.dart';
import '../office/office_doc.dart';
import 'office_api.dart';

/// An item and the Office it is in.
class OfficeItem {
  OfficeItem(this.officeId, this.officeName, this.item);
  final String officeId, officeName;
  final Map<String, dynamic> item;

  String get id => strOf(item['id']);
  String get name => strOf(item['name']);
  ItemKind get kind => ItemKind.fromId(item['kind'] as String?);
  DateTime get updated => DateTime.fromMillisecondsSinceEpoch(numOr(item['updatedAt'], 0).toInt());
}

/// A calendar event (or public holiday) coming up.
class UpcomingEvent {
  UpcomingEvent(this.calendar, this.event, this.start, {this.holiday = false});
  final OfficeItem calendar;
  final Map<String, dynamic> event;
  final DateTime start;
  final bool holiday;

  String get title => strOf(event[holiday ? 'name' : 'title']);
}

/// An action item in meeting minutes that isn't done yet.
class OpenTask {
  OpenTask(this.minutes, this.task);
  final OfficeItem minutes;
  final MinutesTask task;

  DateTime? get due => task.due.isEmpty ? null : DateTime.tryParse(task.due);
}

/// A search result.
class SearchHit {
  SearchHit({required this.officeId, required this.officeName, this.item, this.event, this.snippet = ''});
  final String officeId, officeName;
  final Map<String, dynamic>? item;
  final Map<String, dynamic>? event;
  final String snippet;
}

final _doneRe = RegExp(r'\b(done|complete|completed|closed|cancel+ed|finished)\b', caseSensitive: false);

/// What the home screen shows across all Offices: the list of Offices, and (loaded in
/// the background) the most recent ones in full, for upcoming events, open action
/// items, recent items and search.
class Library extends GetxController {
  Library(this.api);
  final OfficeApi api;

  /// The shared one (made on first use, so tests can swap [OfficeApi] first).
  static Library get instance => Get.isRegistered<Library>() ? Get.find<Library>() : Get.put(Library(Get.find<OfficeApi>()));

  /// How many Offices are loaded in full (the most recently changed).
  static const maxLoaded = 8;

  final offices = Rxn<List<OfficeSummary>>();
  final error = RxnString();

  /// Loaded Offices by id.
  final docs = <String, Map<String, dynamic>>{}.obs;

  int _run = 0;

  Future<void> reload() async {
    final run = ++_run;
    try {
      final list = await api.list();
      if (run != _run) return;
      offices.value = list;
      error.value = null;
      final ids = list.take(maxLoaded).map((o) => o.id).toList();
      final loaded = await Future.wait(
        ids.map((id) async {
          try {
            return (await api.get(id)).office;
          } catch (_) {
            return null; // shown without its items until the next refresh
          }
        }),
      );
      if (run != _run) return;
      docs
        ..clear()
        ..addAll({
          for (var i = 0; i < ids.length; i++)
            if (loaded[i] != null) ids[i]: loaded[i]!,
        });
    } on ApiException catch (e) {
      if (run == _run) error.value = e.message;
    }
  }

  /// Forgets everything (signed out, or a guest signed in).
  void clear() {
    _run++;
    offices.value = null;
    error.value = null;
    docs.clear();
  }

  Iterable<OfficeItem> get allItems sync* {
    for (final e in docs.entries) {
      final name = strOf(e.value['name']).isEmpty ? 'My Office' : strOf(e.value['name']);
      for (final item in officeItems(e.value)) {
        yield OfficeItem(e.key, name, item);
      }
    }
  }

  /// Items, most recently changed first.
  List<OfficeItem> recent({ItemKind? kind}) => allItems.where((i) => kind == null || i.kind == kind).toList()..sort((a, b) => b.updated.compareTo(a.updated));

  List<UpcomingEvent> upcoming(DateTime today, {int days = 60}) => upcomingIn(allItems, today, days: days);
  List<OpenTask> openTasks() => openTasksIn(allItems);

  /// Notes, minutes, designs, calendar events and Offices that mention [query].
  List<SearchHit> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final hits = <SearchHit>[];
    for (final o in offices.value ?? const <OfficeSummary>[]) {
      if (o.name.toLowerCase().contains(q)) hits.add(SearchHit(officeId: o.id, officeName: o.name));
    }
    for (final i in recent()) {
      if (i.kind == ItemKind.calendar) {
        if (i.name.toLowerCase().contains(q)) hits.add(SearchHit(officeId: i.officeId, officeName: i.officeName, item: i.item));
        for (final e in calendarEvents(i.item)) {
          final text = '${strOf(e['title'])} ${strOf(e['location'])} ${strOf(e['notes'])}';
          if (text.toLowerCase().contains(q)) hits.add(SearchHit(officeId: i.officeId, officeName: i.officeName, item: i.item, event: e));
        }
        continue;
      }
      if (i.name.toLowerCase().contains(q)) {
        hits.add(SearchHit(officeId: i.officeId, officeName: i.officeName, item: i.item));
        continue;
      }
      final line = itemTexts(i.item).where((t) => t.toLowerCase().contains(q)).firstOrNull;
      if (line != null) hits.add(SearchHit(officeId: i.officeId, officeName: i.officeName, item: i.item, snippet: line));
    }
    return hits;
  }
}

/// Upcoming events and public holidays in [items]' calendars, soonest first.
List<UpcomingEvent> upcomingIn(Iterable<OfficeItem> items, DateTime today, {int days = 60}) {
  final from = dateOnly(today), to = from.add(Duration(days: days));
  final out = <UpcomingEvent>[];
  for (final cal in items.where((i) => i.kind == ItemKind.calendar)) {
    for (final ev in calendarEvents(cal.item)) {
      // each date of a repeating event is its own occurrence
      for (final (first, e) in occurrencesBetween(ev, from, to)) {
        // an event already started (several days) shows from today
        out.add(UpcomingEvent(cal, e, first.isBefore(from) ? from : eventStart(e)));
      }
    }
    if (!holidaysOn(cal.item)) continue;
    final years = holidaySettings(cal.item)!['years'];
    if (years is! Map) continue;
    for (final list in years.values) {
      if (list is! List) continue;
      for (final h in list.whereType<Map>()) {
        final d = DateTime.tryParse(strOf(h['date']));
        if (d == null || d.isBefore(from) || d.isAfter(to)) continue;
        out.add(UpcomingEvent(cal, h.cast<String, dynamic>(), d, holiday: true));
      }
    }
  }
  return out..sort((a, b) => a.start.compareTo(b.start));
}

/// Action items in [items]' meeting minutes that aren't done, soonest due first.
List<OpenTask> openTasksIn(Iterable<OfficeItem> items) {
  final out = <OpenTask>[];
  for (final m in items.where((i) => i.kind == ItemKind.minutes)) {
    for (final t in collectMinutes(m.item).tasks) {
      if (_doneRe.hasMatch(t.status)) continue;
      out.add(OpenTask(m, t));
    }
  }
  final far = DateTime(9999);
  return out..sort((a, b) => (a.due ?? far).compareTo(b.due ?? far));
}

/// The words written in an item: ruled lines, text boxes, lists and table cells.
Iterable<String> itemTexts(Map<String, dynamic> item) sync* {
  for (final page in itemPages(item)) {
    for (final l in pageLines(page).values) {
      if (l is Map && strOf(l['t']).isNotEmpty) yield strOf(l['t']);
    }
    for (final o in pageObjects(page)) {
      if (strOf(o['text']).isNotEmpty) yield strOf(o['text']);
      for (final v in listOf(o['items'])) {
        if (strOf(v).isNotEmpty) yield strOf(v);
      }
      for (final row in listOf(o['cells'])) {
        for (final c in listOf(row)) {
          if (strOf(c).isNotEmpty) yield strOf(c);
        }
      }
    }
  }
}
