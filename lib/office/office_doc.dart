// Helpers for the Office JSON the website saves (`workplaces.php`).
//
// Offices are kept as the raw decoded JSON maps, and the app only changes the
// fields it edits, so anything the website stores that the app doesn't know
// about (drawing styles, meeting series, future fields…) is saved back untouched.

import 'dart:math';
import 'dart:ui' show Offset;

import '../models/user.dart';

double numOr(dynamic v, double fallback) => v is num ? v.toDouble() : fallback;
String strOf(dynamic v) => v == null ? '' : v.toString();
List<dynamic> listOf(dynamic v) => v is List ? v : const [];

List<Offset> pointsOf(dynamic v) => listOf(v).whereType<Map>().map((p) => Offset(numOr(p['x'], 0), numOr(p['y'], 0))).toList();

final _rand = Random();

/// Same id format as the website's uid(): prefix_random+time, all [A-Za-z0-9_].
String newId(String prefix) {
  const chars = '0123456789abcdefghijklmnopqrstuvwxyz';
  final r = List.generate(7, (_) => chars[_rand.nextInt(36)]).join();
  final t = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  return '${prefix}_$r${t.substring(t.length - 4)}';
}

int nowMs() => DateTime.now().millisecondsSinceEpoch;

Map<String, dynamic> newPage() => {'objects': <dynamic>[], 'lines': <String, dynamic>{}};

Map<String, dynamic> newOffice(String name) => {'id': newId('wp'), 'name': name, 'items': <dynamic>[], 'createdAt': nowMs(), 'updatedAt': nowMs()};

Map<String, dynamic> newItem(ItemKind kind, String name) => {
  'id': newId('item'),
  'kind': kind.id,
  'name': name,
  'createdAt': nowMs(),
  'updatedAt': nowMs(),
  'pages': [newPage()],
};

List<Map<String, dynamic>> officeItems(Map<String, dynamic> office) {
  final items = office['items'];
  if (items is! List) office['items'] = <dynamic>[];
  return (office['items'] as List).whereType<Map<String, dynamic>>().toList();
}

List<Map<String, dynamic>> itemPages(Map<String, dynamic> item) {
  if (item['pages'] is! List || (item['pages'] as List).isEmpty) item['pages'] = [newPage()];
  final pages = (item['pages'] as List);
  for (var i = 0; i < pages.length; i++) {
    if (pages[i] is! Map<String, dynamic>) pages[i] = newPage();
  }
  return pages.cast<Map<String, dynamic>>();
}

List<Map<String, dynamic>> pageObjects(Map<String, dynamic> page) {
  if (page['objects'] is! List) page['objects'] = <dynamic>[];
  return (page['objects'] as List).whereType<Map<String, dynamic>>().toList();
}

/// Typed lines by line number. The server's PHP turns `{"0":…,"1":…}` into a JSON
/// array (and an empty `{}` into `[]`), so both shapes are accepted and the page
/// is switched to a map, which the website reads the same way.
Map<String, dynamic> pageLines(Map<String, dynamic> page) {
  final l = page['lines'];
  if (l is Map<String, dynamic>) return l;
  final m = <String, dynamic>{};
  if (l is List) {
    for (var i = 0; i < l.length; i++) {
      if (l[i] is Map) m['$i'] = l[i];
    }
  } else if (l is Map) {
    l.forEach((k, v) => m[k.toString()] = v);
  }
  page['lines'] = m;
  return m;
}

/// Meeting-minutes files can hold a series of meetings; each counts towards the plan.
int meetingCount(Map item) {
  if (item['kind'] != 'minutes') return 1;
  return max(1, listOf(item['meetings']).length);
}

/// Same counting as count_kinds() in api/plans.php.
Map<String, int> countKinds(Map<String, dynamic> office) {
  final c = {'notes': 0, 'designs': 0, 'minutes': 0};
  for (final it in officeItems(office)) {
    final kind = ItemKind.fromId(it['kind'] as String?);
    if (!kind.counted) continue;
    c[kind.limitKey] = c[kind.limitKey]! + (kind == ItemKind.minutes ? meetingCount(it) : 1);
  }
  return c;
}

String itemSubtitle(Map<String, dynamic> item) {
  final kind = ItemKind.fromId(item['kind'] as String?);
  if (kind == ItemKind.calendar) {
    final cal = item['calendar'];
    final n = cal is Map && cal['events'] is List ? (cal['events'] as List).length : 0;
    return 'Calendar · $n event${n == 1 ? '' : 's'}';
  }
  final pages = itemPages(item).length;
  final meetings = meetingCount(item);
  return [kind.label, if (meetings > 1) '$meetings meetings', '$pages page${pages == 1 ? '' : 's'}'].join(' · ');
}

String formatBytes(int n) {
  if (n >= 1048576 && n % 1048576 == 0) return '${n ~/ 1048576} MB';
  return n > 1048576 ? '${(n / 1048576).toStringAsFixed(1)} MB' : '${max(1, (n / 1024).round())} KB';
}
