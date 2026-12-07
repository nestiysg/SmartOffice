import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../models/user.dart';
import '../../office/calendar_doc.dart';
import '../../office/office_doc.dart';
import '../../services/app_prefs.dart';
import '../../services/library.dart';
import '../../widgets/airy.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/fairy.dart';
import '../../widgets/guest_banner.dart';
import '../calendar/calendar_page.dart' show HolidayNestiy;
import '../calendar/event_status.dart' show EventStatusChip;
import 'nav.dart';
import 'new_sheet.dart';

/// The Calendar tab: a picker for one calendar (or all of them), this week at a glance, and
/// what's coming up. The picked calendar is remembered on the phone, so the tab opens on it again.
class CalendarTab extends StatefulWidget {
  const CalendarTab({super.key});

  @override
  State<CalendarTab> createState() => _CalendarTabState();
}

/// How a calendar is remembered: its Office and its id.
String calendarKey(OfficeItem c) => '${c.officeId}/${c.id}';

/// How a calendar is named in the picker: "Office - Calendar".
String calendarLabel(OfficeItem c) => '${c.officeName} - ${c.name.isEmpty ? 'Calendar' : c.name}';

class _CalendarTabState extends State<CalendarTab> with WidgetsBindingObserver {
  /// The picked calendar ([calendarKey]), or null for all calendars.
  String? _selected = AppPrefs.get(AppPrefs.calendarKey);

  /// The day picked in the week strip.
  DateTime _day = dateOnly(DateTime.now());

  /// The day the tab last showed as today, so it moves on when the date changes.
  DateTime _today = dateOnly(DateTime.now());
  Timer? _midnight;
  Worker? _tabWorker;
  DateTime _lastReload = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnight();
    if (Get.isRegistered<ShellController>()) {
      _tabWorker = ever(Get.find<ShellController>().tab, (HomeTab t) {
        if (t == HomeTab.calendar) _refresh();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _midnight?.cancel();
    _tabWorker?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  /// Wakes up just after midnight, so "Today" turns over while the app is open.
  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day + 1, 0, 0, 5);
    _midnight = Timer(next.difference(now), () {
      _refresh();
      _scheduleMidnight();
    });
  }

  /// Shows the current day (when the date changed) and fetches the latest events (at most
  /// once a minute), when the app comes back, the tab is opened or midnight passes.
  void _refresh() {
    if (!mounted) return;
    final now = dateOnly(DateTime.now());
    setState(() {
      if (now != _today) {
        if (_day == _today) _day = now; // it was on today: follow today
        _today = now;
      }
    });
    if (DateTime.now().difference(_lastReload) > const Duration(minutes: 1)) {
      _lastReload = DateTime.now();
      Library.instance.reload();
    }
  }

  void _pick(String? key) {
    setState(() => _selected = key);
    AppPrefs.set(AppPrefs.calendarKey, key);
  }

  /// + Event: a new event on the day picked in the week, in the picked calendar (or, with all
  /// calendars showing, the one chosen from a list). Saving goes straight back to this tab.
  Future<void> _addEvent() async {
    final calendars = Library.instance.recent(kind: ItemKind.calendar)
      ..sort((a, b) => calendarLabel(a).toLowerCase().compareTo(calendarLabel(b).toLowerCase()));
    if (calendars.isEmpty) {
      await startNewItem(ItemKind.calendar);
      return;
    }
    var cal = calendars.where((c) => calendarKey(c) == _selected).firstOrNull;
    if (cal == null && calendars.length == 1) cal = calendars.single;
    cal ??= await optionSheet<OfficeItem>([
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Text('Add the event to', style: heading(18)),
      ),
      for (final c in calendars)
        ListTile(
          key: ValueKey('add-to-${calendarKey(c)}'),
          leading: const Icon(Icons.calendar_month_outlined),
          title: Text(calendarLabel(c)),
          onTap: () => Get.back(result: c),
        ),
    ]);
    if (cal == null) return;
    await openOffice(cal.officeId, itemId: cal.id, direct: true, newEventOn: _day);
  }

  @override
  Widget build(BuildContext context) {
    final lib = Library.instance;
    return Scaffold(
      floatingActionButton: AboveTabBar(
        child: AddFab(key: const ValueKey('calendar-tab-add-event'), tooltip: 'New event', onPressed: _addEvent),
      ),
      body: FairyBackdrop(
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: lib.reload,
            child: Obx(() {
              lib.docs.length;
              final loading = lib.offices.value == null;
              final today = DateTime.now();
              final calendars = lib.recent(kind: ItemKind.calendar)..sort((a, b) => calendarLabel(a).toLowerCase().compareTo(calendarLabel(b).toLowerCase()));
              // a calendar that was deleted (or belongs to another account) falls back to all of them
              final picked = calendars.where((c) => calendarKey(c) == _selected).firstOrNull;
              final shown = picked == null ? calendars : [picked];
              final coming = upcomingIn(shown, today, days: 90);
              final todays = coming.where((e) => !dateOnly(e.start).isAfter(dateOnly(today))).toList();
              final later = coming.where((e) => dateOnly(e.start).isAfter(dateOnly(today))).take(25).toList();
              return ListView(
                padding: EdgeInsets.only(bottom: 110 + MediaQuery.paddingOf(context).bottom),
                children: [
                  const ScreenHeader('Calendar'),
                  if (!loading && calendars.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                      child: _CalendarPicker(calendars: calendars, picked: picked, onPick: _pick),
                    ),
                  const GuestBanner(),
                  if (loading)
                    const Padding(
                      padding: EdgeInsets.only(top: 80),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (calendars.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 40),
                      child: NestiyMessage(
                        pose: NestiyPose.celebrate,
                        title: 'No calendars yet',
                        message: 'Add a calendar to an Office for your events, meeting tasks and your country’s public holidays.',
                        action: FilledButton.icon(
                          onPressed: () => startNewItem(ItemKind.calendar),
                          icon: const Icon(Icons.add),
                          label: const Text('Add a calendar'),
                        ),
                      ),
                    )
                  else ...[
                    // today first, then the week, then what's coming up day by day
                    SectionTitle('Today', padding: const EdgeInsets.fromLTRB(22, 14, 18, 12)),
                    if (todays.isEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(22, 0, 22, 4),
                        child: Text(
                          'Nothing planned today.',
                          key: const ValueKey('today-empty'),
                          style: TextStyle(color: AppColors.muted),
                        ),
                      )
                    else
                      ..._dayCards(todays),
                    _WeekView(calendars: shown, day: _day, today: dateOnly(today), onDay: (d) => setState(() => _day = d)),
                    SectionTitle('Coming up', padding: const EdgeInsets.fromLTRB(22, 26, 18, 4)),
                    if (later.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                        child: Text('Nothing in the next three months.', style: TextStyle(color: AppColors.muted)),
                      )
                    else
                      for (final day in _byDay(later)) ...[_DateTitle(day: dateOnly(day.first.start), today: dateOnly(today)), ..._dayCards(day)],
                  ],
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}

/// The calendar bar under the title (like the Office bar on Minutes, Notes and Design):
/// "All calendars" and every calendar as "Office - Calendar".
class _CalendarPicker extends StatelessWidget {
  const _CalendarPicker({required this.calendars, required this.picked, required this.onPick});
  final List<OfficeItem> calendars;
  final OfficeItem? picked;
  final ValueChanged<String?> onPick;

  @override
  Widget build(BuildContext context) {
    final style = (Theme.of(context).textTheme.bodyLarge ?? const TextStyle()).copyWith(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.deep);
    return Container(
      padding: const EdgeInsets.only(left: 14, right: 8),
      decoration: Glass.card(radius: 16),
      child: Row(
        children: [
          Icon(Icons.calendar_month_outlined, color: AppColors.muted, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                key: const ValueKey('calendar-picker'),
                value: picked == null ? null : calendarKey(picked!),
                isExpanded: true,
                borderRadius: BorderRadius.circular(18),
                dropdownColor: AppColors.card,
                icon: Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.muted),
                style: style,
                onChanged: onPick,
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text('All calendars', overflow: TextOverflow.ellipsis, style: style),
                  ),
                  for (final c in calendars)
                    DropdownMenuItem<String?>(
                      value: calendarKey(c),
                      child: Text(calendarLabel(c), overflow: TextOverflow.ellipsis, style: style),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// This week, Monday to Sunday: a dot under each day with something on it, and the picked
/// day's events below. The arrows move a week at a time.
class _WeekView extends StatelessWidget {
  const _WeekView({required this.calendars, required this.day, required this.today, required this.onDay});
  final List<OfficeItem> calendars;
  final DateTime day, today;
  final ValueChanged<DateTime> onDay;

  /// What is on [d] (events that run over several days count on each of them).
  List<UpcomingEvent> _on(DateTime d) => upcomingIn(calendars, d, days: 0);

  @override
  Widget build(BuildContext context) {
    final monday = day.subtract(Duration(days: day.weekday - DateTime.monday));
    final days = [for (var i = 0; i < 7; i++) DateTime(monday.year, monday.month, monday.day + i)];
    final sunday = days.last;
    final range = monday.month == sunday.month
        ? '${monday.day} – ${DateFormat('d MMM yyyy').format(sunday)}'
        : '${DateFormat('d MMM').format(monday)} – ${DateFormat('d MMM yyyy').format(sunday)}';
    final events = _on(day);
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
      child: GlassCard(
        key: const ValueKey('week-view'),
        radius: 24,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous week',
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () => onDay(DateTime(day.year, day.month, day.day - 7)),
                ),
                Expanded(
                  child: Text(range, textAlign: TextAlign.center, style: heading(16)),
                ),
                if (!days.contains(today)) TextButton(onPressed: () => onDay(today), child: const Text('Today')) else const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Next week',
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: () => onDay(DateTime(day.year, day.month, day.day + 7)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                for (final d in days)
                  Expanded(
                    child: _DayCell(d: d, today: d == today, picked: d == day, events: _on(d), onTap: () => onDay(d)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                day == today ? 'Today' : DateFormat('EEEE d MMMM').format(day),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.muted),
              ),
            ),
            const SizedBox(height: 6),
            if (events.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
                child: Text('Nothing planned.', style: TextStyle(color: AppColors.muted)),
              )
            else
              for (final e in events) _DayEvent(e: e),
          ],
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.d, required this.today, required this.picked, required this.events, required this.onTap});
  final DateTime d;
  final bool today, picked;
  final List<UpcomingEvent> events;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fill = picked ? AppColors.primary : Colors.transparent;
    final ink = picked ? AppColors.onPrimary : (today ? AppColors.primary : AppColors.deep);
    final dots = [for (final e in events.take(3)) e.holiday ? const Color(0xFFF2A65A) : Color(eventColor(e.calendar.item, e.event))];
    return InkWell(
      key: ValueKey('week-day-${DateFormat('yyyy-MM-dd').format(d)}'),
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            Text(
              DateFormat('E').format(d).substring(0, 1),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted),
            ),
            const SizedBox(height: 4),
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fill,
                shape: BoxShape.circle,
                border: today && !picked ? Border.all(color: AppColors.primary, width: 1.5) : null,
              ),
              child: Text('${d.day}', style: heading(16, color: ink)),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 6,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final c in dots)
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The date over each day's events under Coming up: "Tomorrow", "Friday 28 November".
class _DateTitle extends StatelessWidget {
  const _DateTitle({required this.day, required this.today});
  final DateTime day, today;

  @override
  Widget build(BuildContext context) {
    final days = day.difference(today).inDays;
    final label = days == 1
        ? 'Tomorrow · ${DateFormat('EEE d MMM').format(day)}'
        : DateFormat(day.year == today.year ? 'EEEE d MMMM' : 'EEEE d MMMM y').format(day);
    return Padding(
      key: ValueKey('date-title-${DateFormat('yyyy-MM-dd').format(day)}'),
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 8),
      child: Text(
        label,
        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.primary),
      ),
    );
  }
}

/// One line in the week view's day list: time, title and calendar.
class _DayEvent extends StatelessWidget {
  const _DayEvent({required this.e});
  final UpcomingEvent e;

  @override
  Widget build(BuildContext context) {
    final ev = e.event;
    final color = e.holiday ? const Color(0xFFF2A65A) : Color(eventColor(e.calendar.item, ev));
    final time = e.holiday || ev['allDay'] == true ? 'All day' : DateFormat.jm().format(eventStart(ev));
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => openOffice(e.calendar.officeId, itemId: e.calendar.id, direct: true),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 30,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 70,
              child: Text(time, style: TextStyle(fontSize: 13, color: AppColors.muted)),
            ),
            Expanded(
              child: Text(
                e.holiday ? '${e.title} · Public holiday' : e.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.deep),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// [events] split into days, in order.
List<List<UpcomingEvent>> _byDay(List<UpcomingEvent> events) {
  final out = <List<UpcomingEvent>>[];
  for (final e in events) {
    if (out.isEmpty || dateOnly(out.last.first.start) != dateOnly(e.start)) out.add([]);
    out.last.add(e);
  }
  return out;
}

/// One day's events: public holidays on their own tinted cards, then the other events
/// together in one glass card with thin lines between them (Glass theme).
List<Widget> _dayCards(List<UpcomingEvent> day) {
  final events = day.where((e) => !e.holiday).toList();
  return [
    for (final e in day.where((e) => e.holiday)) _EventCard(e: e),
    if (events.isNotEmpty)
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: GlassCard(
          radius: 20,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, e) in events.indexed) ...[
                if (i > 0) Divider(height: 1, thickness: 1, indent: 16, endIndent: 16, color: AppColors.line),
                _EventCard(e: e, inGroup: true),
              ],
            ],
          ),
        ),
      ),
  ];
}

class _EventCard extends StatelessWidget {
  const _EventCard({required this.e, this.inGroup = false});
  final UpcomingEvent e;

  /// A row inside the day's card, rather than a card of its own.
  final bool inGroup;

  @override
  Widget build(BuildContext context) {
    void open() => openOffice(e.calendar.officeId, itemId: e.calendar.id, direct: true);
    if (e.holiday) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
        child: Container(
          decoration: Glass.holiday(radius: 24),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: open,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 6, 0),
                  child: HolidayNestiy(name: e.title, size: 76),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(e.title, style: heading(17, color: AppColors.dark ? const Color(0xFFB7E4C1) : const Color(0xFF1B4332))),
                      const SizedBox(height: 3),
                      Text('${DateFormat('EEE d MMM').format(e.start)} · Public holiday', style: TextStyle(fontSize: 13, color: AppColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final ev = e.event;
    final color = Color(eventColor(e.calendar.item, ev));
    final status = shownStatus(e.calendar.item, ev);
    final loc = strOf(ev['location']);
    final time = ev['allDay'] == true ? 'All day' : '${DateFormat.jm().format(eventStart(ev))} – ${DateFormat.jm().format(eventEnd(ev))}';
    final row = Row(
      children: [
        SizedBox(
          width: 50,
          child: Column(
            children: [
              Text(
                DateFormat('EEE').format(e.start).toUpperCase(),
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.muted),
              ),
              Text('${e.start.day}', style: heading(22, weight: FontWeight.w900)),
            ],
          ),
        ),
        Container(
          width: 4,
          height: 40,
          margin: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      e.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: AppColors.deep,
                        decoration: status == EventStatus.cancelled ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ),
                  if (status != EventStatus.planned) ...[const SizedBox(width: 8), EventStatusChip(status: status)],
                ],
              ),
              const SizedBox(height: 3),
              Text(
                [time, if (loc.isNotEmpty) loc, e.calendar.name].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ],
    );
    if (inGroup) {
      return InkWell(
        onTap: open,
        child: Padding(padding: const EdgeInsets.fromLTRB(14, 14, 16, 14), child: row),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      child: GlassCard(radius: 22, onTap: open, padding: const EdgeInsets.fromLTRB(14, 14, 16, 14), child: row),
    );
  }
}
