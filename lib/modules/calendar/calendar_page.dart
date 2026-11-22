import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../api/api_client.dart';
import '../../app/theme.dart';
import '../../office/calendar_doc.dart';
import '../../office/holiday_themes.dart';
import '../../office/minutes_share.dart' show emailRe;
import '../../office/office_doc.dart';
import '../../services/calendar_api.dart';
import '../../services/holiday_api.dart';
import '../../widgets/dialogs.dart';
import '../../data/countries.dart' show countryName;
import '../../services/auth_service.dart';
import '../../widgets/airy.dart';
import '../../widgets/fairy.dart';
import '../../widgets/guest_banner.dart';
import '../office/office_session.dart';
import '../office/save_status.dart';
import 'calendar_settings_sheet.dart';
import 'event_editor_page.dart';
import 'event_status.dart';
import 'holiday_sheet.dart';

/// A calendar in an Office: a month to look through, the day's public
/// holidays and events, and email invitations for events.
class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key, required this.session, required this.itemId, this.today});

  final OfficeSession session;
  final String itemId;

  /// Overrides "today" (tests).
  final DateTime? today;

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  late final DateTime _today = dateOnly(widget.today ?? DateTime.now());
  late DateTime _month = DateTime(_today.year, _today.month);
  late DateTime _selected = _today;
  final Set<int> _loadingYears = {};
  String? _holidayError;

  OfficeSession get session => widget.session;
  Map<String, dynamic>? get item => session.itemById(widget.itemId);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureHolidays());
  }

  /// Fetches public holidays for the years on screen, once.
  Future<void> _ensureHolidays() async {
    final it = item;
    if (it == null || !holidaysOn(it)) return;
    final country = strOf(holidaySettings(it)!['country']);
    if (country.isEmpty) return;
    for (final y in {_month.year, _selected.year}) {
      if (!needsHolidayYear(it, y) || _loadingYears.contains(y)) continue;
      _loadingYears.add(y);
      try {
        final days = await Get.find<HolidayApi>().holidays(country, y);
        setHolidayYear(it, y, days);
        _holidayError = null;
        session.changed(item: it);
      } on HolidayException catch (e) {
        _holidayError = e.message;
      } finally {
        _loadingYears.remove(y);
        if (mounted) setState(() {});
      }
    }
  }

  void _goMonth(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
    _ensureHolidays();
  }

  void _pick(DateTime d) {
    setState(() {
      _selected = d;
      if (d.month != _month.month || d.year != _month.year) _month = DateTime(d.year, d.month);
    });
    _ensureHolidays();
  }

  Future<void> _openEvent(Map<String, dynamic>? event) async {
    await Get.to(() => EventEditorPage(session: session, itemId: widget.itemId, eventId: strOf(event?['id']), day: _selected));
    if (mounted) setState(() {});
  }

  /// The account's country (or the phone's, for a guest).
  String get _myCountry => Get.find<AuthService>().user.value?.country ?? '';

  /// "Turn on": public holidays of the account's country, without asking again.
  Future<void> _turnOnHolidays() async {
    final it = item!;
    final code = _myCountry;
    if (code.isEmpty) {
      await _holidays();
      return;
    }
    final year = _month.year;
    try {
      final days = await BusyOverlay.run(() => Get.find<HolidayApi>().holidays(code, year), label: 'Finding holidays…');
      setHolidays(it, enabled: true, country: code, countryName: countryName(code));
      setHolidayYear(it, year, days);
      session.changed(item: it);
      if (mounted) setState(() => _holidayError = null);
      _ensureHolidays();
    } on HolidayException catch (e) {
      showMessage('${e.message} Choose another country instead.', error: true);
      await _holidays();
    }
  }

  Future<void> _holidays() async {
    final changed = await showHolidaySheet(context, session: session, itemId: widget.itemId);
    if (changed == true && mounted) {
      setState(() => _holidayError = null);
      _ensureHolidays();
    }
  }

  Future<void> _menu(String action) async {
    final it = item!;
    switch (action) {
      case 'delete':
        final ok = await confirmDialog(
          'Delete calendar?',
          'Delete "${strOf(it['name'])}" and all its events? This also removes it from the website and cannot be undone.',
        );
        if (!ok) return;
        (widget.session.office['items'] as List).remove(it);
        widget.session.changed();
        if (mounted) await Navigator.of(context).maybePop();
        return;
      case 'rename':
        final name = await textInputDialog('Rename calendar', initial: strOf(it['name']));
        if (name == null || name.isEmpty) return;
        it['name'] = name;
        session.changed(item: it);
        setState(() {});
      case 'holidays':
        await _holidays();
      case 'email':
        if (!await requireAccount('Sending a calendar by email')) return;
        await _emailCalendar();
      case 'settings':
        if (!await requireAccount('Sending events to another calendar')) return;
        if (mounted) await showCalendarSettings(context, session: session, itemId: widget.itemId);
        if (mounted) setState(() {});
    }
  }

  Future<void> _emailCalendar() async {
    final it = item!;
    final email = TextEditingController(text: strOf(syncSettings(it)['email']));
    var withHolidays = false;
    final ok = await Get.dialog<bool>(
      barrierColor: kDialogBarrier,
      StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          icon: const Nestiy(NestiyPose.wink, size: 80),
          title: const Text('Send to another calendar'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('I’ll email a calendar file (.ics). Open it to add every event to Apple Calendar, Google Calendar or Outlook.'),
              const SizedBox(height: 14),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Email address'),
              ),
              if (holidaysOn(it))
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: withHolidays,
                  onChanged: (v) => setLocal(() => withHolidays = v ?? false),
                  title: const Text('Include public holidays'),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Get.back(result: false), child: const Text('Cancel')),
            TextButton(onPressed: () => Get.back(result: true), child: const Text('Send')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (!emailRe.hasMatch(email.text.trim())) {
      showMessage('Please enter a valid email address.', error: true);
      return;
    }
    final events = [for (final e in calendarEvents(it)) eventForInvite(e), if (withHolidays) ...holidayEvents(it)];
    if (events.isEmpty) {
      showMessage('Add an event first.', error: true);
      return;
    }
    try {
      await BusyOverlay.run(
        () => Get.find<CalendarApi>().sendCalendar(calendar: strOf(it['name']), events: events, email: email.text.trim()),
        label: 'Sending…',
      );
      showMessage('Sent ${events.length} event${events.length == 1 ? '' : 's'} to ${email.text.trim()}.');
    } on ApiException catch (e) {
      showMessage(e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      session.revision.value;
      final it = item;
      if (it == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).maybePop();
        });
        return const Scaffold();
      }
      return Scaffold(
        appBar: AppBar(
          title: Text(strOf(it['name']), overflow: TextOverflow.ellipsis),
          actions: [
            SaveStatus(session: session),
            PopupMenuButton<String>(
              onSelected: _menu,
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'settings', child: Text('Calendar settings')),
                PopupMenuItem(value: 'holidays', child: Text('Public holidays')),
                PopupMenuItem(value: 'email', child: Text('Send all events by email')),
                PopupMenuItem(value: 'rename', child: Text('Rename')),
                PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete calendar', style: TextStyle(color: Color(0xFFD64545))),
                ),
              ],
            ),
          ],
        ),
        floatingActionButton: AddFab(key: const ValueKey('calendar-add-event'), tooltip: 'New event', onPressed: () => _openEvent(null)),
        body: FairyBackdrop(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 110),
            children: [
              const GuestBanner(),
              if (holidaySettings(it) == null) _HolidayPrompt(country: countryName(_myCountry), onTurnOn: _turnOnHolidays, onNo: () => _noHolidays(it)),
              _monthCard(it),
              const SizedBox(height: 14),
              _dayAgenda(it),
            ],
          ),
        ),
      );
    });
  }

  void _noHolidays(Map<String, dynamic> it) {
    setHolidays(it, enabled: false);
    session.changed(item: it);
    setState(() {});
  }

  /* ---------------- month ---------------- */

  Widget _monthCard(Map<String, dynamic> it) {
    final loc = MaterialLocalizations.of(context);
    final firstDow = loc.firstDayOfWeekIndex; // 0 = Sunday
    final first = DateTime(_month.year, _month.month);
    final lead = (first.weekday % 7 - firstDow + 7) % 7;
    final start = first.subtract(Duration(days: lead));
    final weeks = ((lead + DateUtils.getDaysInMonth(_month.year, _month.month)) / 7).ceil();
    final names = [for (var i = 0; i < 7; i++) loc.narrowWeekdays[(firstDow + i) % 7]];
    final holiday = holidaySettings(it);
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
      child: GestureDetector(
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v.abs() > 200) _goMonth(v < 0 ? 1 : -1);
        },
        child: Column(
          children: [
            Row(
              children: [
                IconButton(tooltip: 'Previous month', onPressed: () => _goMonth(-1), icon: const Icon(Icons.chevron_left)),
                Expanded(
                  child: Text(
                    DateFormat('MMMM y').format(_month),
                    textAlign: TextAlign.center,
                    style: heading(20, weight: FontWeight.w900),
                  ),
                ),
                IconButton(tooltip: 'Next month', onPressed: () => _goMonth(1), icon: const Icon(Icons.chevron_right)),
              ],
            ),
            Row(
              children: [
                if (_month.year != _today.year || _month.month != _today.month || _selected != _today)
                  TextButton.icon(onPressed: () => _pick(_today), icon: const Icon(Icons.today, size: 18), label: const Text('Today')),
                const Spacer(),
                if (syncSettings(it)['enabled'] == true)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: IconButton(
                      tooltip: 'Sending to ${strOf(syncSettings(it)['email'])}',
                      onPressed: () => _menu('settings'),
                      icon: Icon(Icons.sync, color: AppColors.blue),
                    ),
                  ),
                if (holiday?['enabled'] == true)
                  ActionChip(
                    avatar: const Nestiy(NestiyPose.celebrate, size: 22),
                    label: Text(strOf(holiday!['countryName']).isEmpty ? 'Holidays' : strOf(holiday['countryName'])),
                    onPressed: _holidays,
                  ),
              ],
            ),
            if (_holidayError != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(_holidayError!, style: TextStyle(color: AppColors.danger, fontSize: 12.5)),
              ),
            const SizedBox(height: 4),
            Row(
              children: [
                for (final n in names)
                  Expanded(
                    child: Text(
                      n,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            for (var w = 0; w < weeks; w++)
              Row(children: [for (var d = 0; d < 7; d++) Expanded(child: _dayCell(it, DateTime(start.year, start.month, start.day + w * 7 + d)))]),
          ],
        ),
      ),
    );
  }

  Widget _dayCell(Map<String, dynamic> it, DateTime day) {
    final inMonth = day.month == _month.month;
    final selected = day == _selected;
    final today = day == _today;
    final hols = holidaysOnDay(it, day);
    final events = eventsOn(it, day);
    final textColor = selected
        ? AppColors.onPrimary
        : (inMonth ? (hols.isNotEmpty ? AppColors.primaryDeep : AppColors.ink) : AppColors.muted.withValues(alpha: 0.6));
    return Semantics(
      button: true,
      label: '${DateFormat.yMMMMEEEEd().format(day)}${hols.isNotEmpty ? ', ${hols.first['name']}' : ''}${events.isNotEmpty ? ', ${events.length} events' : ''}',
      child: InkWell(
        key: ValueKey('day-${ymdOf(day)}'),
        borderRadius: BorderRadius.circular(14),
        onTap: () => _pick(day),
        child: Container(
          height: 52,
          margin: const EdgeInsets.all(1.5),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary
                : hols.isNotEmpty && inMonth
                ? (AppColors.dark ? const Color(0x334CAF50) : const Color(0xFFE8F5E9))
                : null,
            borderRadius: BorderRadius.circular(14),
            border: today && !selected ? Border.all(color: AppColors.primary, width: 2) : null,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${day.day}',
                      style: TextStyle(fontWeight: today || selected || hols.isNotEmpty ? FontWeight.w800 : FontWeight.w500, color: textColor),
                    ),
                    const SizedBox(height: 3),
                    SizedBox(
                      height: 6,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final e in events.take(3))
                            Container(
                              width: 6,
                              height: 6,
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              decoration: BoxDecoration(shape: BoxShape.circle, color: selected ? AppColors.onPrimary : Color(eventColor(it, e))),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // a tiny Nestiy dressed for the holiday
              if (hols.isNotEmpty && inMonth) Positioned(top: -4, right: -4, child: HolidayNestiy(name: strOf(hols.first['name']), size: 22)),
            ],
          ),
        ),
      ),
    );
  }

  /* ---------------- the selected day ---------------- */

  Widget _dayAgenda(Map<String, dynamic> it) {
    final hols = holidaysOnDay(it, _selected);
    final events = eventsOn(it, _selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(
            _selected == _today ? 'Today · ${DateFormat('EEEE d MMMM').format(_selected)}' : DateFormat('EEEE d MMMM y').format(_selected),
            style: heading(18),
          ),
        ),
        for (final h in hols) _HolidayCard(holiday: h, country: strOf(holidaySettings(it)?['countryName'])),
        for (final e in events)
          _EventCard(
            item: it,
            event: e,
            onTap: () => _openEvent(e),
            onStatus: () async {
              await showEventActions(session, widget.itemId, e);
              if (mounted) setState(() {});
            },
          ),
        if (hols.isEmpty && events.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: NestiyBubble(pose: NestiyPose.sleeping, text: 'Nothing planned for this day. Tap + Event to add one.'),
          ),
      ],
    );
  }
}

String ymdOf(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

class _HolidayPrompt extends StatelessWidget {
  const _HolidayPrompt({required this.country, required this.onTurnOn, required this.onNo});
  final String country;
  final VoidCallback onTurnOn, onNo;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          children: [
            const Nestiy(NestiyPose.idea, size: 64),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Add public holidays?', style: heading(16)),
                  Text(
                    country.isEmpty ? 'Pick your country and I’ll mark them for you.' : 'I’ll mark the public holidays in $country for you.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                  Row(
                    children: [
                      TextButton(onPressed: onTurnOn, child: Text(country.isEmpty ? 'Choose country' : 'Turn on')),
                      TextButton(
                        onPressed: onNo,
                        style: TextButton.styleFrom(foregroundColor: AppColors.muted),
                        child: const Text('Not now'),
                      ),
                    ],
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

class _HolidayCard extends StatelessWidget {
  const _HolidayCard({required this.holiday, required this.country});
  final Map<String, dynamic> holiday;
  final String country;

  @override
  Widget build(BuildContext context) {
    final local = strOf(holiday['local']);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(colors: AppColors.dark ? const [Color(0x404CAF50), Color(0x40FBBF24)] : const [Color(0xFFE8F5E9), Color(0xFFFFF8E1)]),
        border: Border.all(color: AppColors.cardRim),
      ),
      child: Row(
        children: [
          HolidayNestiy(name: strOf(holiday['name']), size: 72),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(strOf(holiday['name']), style: heading(16.5)),
                Text(
                  [if (local.isNotEmpty) local, 'Public holiday${country.isEmpty ? '' : ' · $country'}'].join(' · '),
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({required this.item, required this.event, required this.onTap, required this.onStatus});
  final Map<String, dynamic> item;
  final Map<String, dynamic> event;
  final VoidCallback onTap;

  /// Completed, Cancelled, Reschedule….
  final VoidCallback onStatus;

  @override
  Widget build(BuildContext context) {
    final color = Color(eventColor(item, event));
    final status = shownStatus(item, event);
    final cancelled = status == EventStatus.cancelled;
    final allDay = event['allDay'] == true;
    final guests = guestsOf(event);
    final multi = lastDay(event) != strOf(event['date']);
    final time = allDay
        ? (multi ? 'All day · until ${DateFormat('d MMM').format(dayOf(lastDay(event)))}' : 'All day')
        : '${DateFormat.jm().format(eventStart(event))} – ${DateFormat.jm().format(eventEnd(event))}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 6, color: color),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              time,
                              style: TextStyle(color: AppColors.muted, fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (status != EventStatus.planned) ...[const SizedBox(width: 8), EventStatusChip(status: status)],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        strOf(event['title']).isEmpty ? '(No title)' : strOf(event['title']),
                        style: heading(16.5).copyWith(decoration: cancelled ? TextDecoration.lineThrough : null),
                      ),
                      if (repeats(event))
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Row(
                            children: [
                              Icon(Icons.repeat, size: 15, color: AppColors.muted),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(repeatLabel(event), style: TextStyle(color: AppColors.muted, fontSize: 13)),
                              ),
                            ],
                          ),
                        ),
                      if (strOf(event['location']).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Row(
                            children: [
                              Icon(Icons.place_outlined, size: 15, color: AppColors.muted),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(strOf(event['location']), style: TextStyle(color: AppColors.muted, fontSize: 13)),
                              ),
                            ],
                          ),
                        ),
                      if (guests.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Row(
                            children: [
                              Icon(event['invitedAt'] != null ? Icons.mark_email_read_outlined : Icons.people_outline, size: 15, color: AppColors.muted),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  '${guests.length} guest${guests.length == 1 ? '' : 's'}${event['invitedAt'] != null ? ' · invited' : ''}',
                                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('event-status-${strOf(event['id'])}'),
                tooltip: 'Completed, cancelled or reschedule',
                onPressed: onStatus,
                icon: Icon(switch (EventStatus.of(event)) {
                  EventStatus.done => Icons.check_circle,
                  EventStatus.cancelled => Icons.cancel,
                  EventStatus.rescheduled => Icons.event_repeat,
                  EventStatus.planned => Icons.task_alt,
                }, color: EventStatus.of(event) == EventStatus.planned ? AppColors.muted : color),
              ),
              const SizedBox(width: 2),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nestiy dressed for a public holiday (presents under a tree for Christmas, a lantern
/// for Mid-Autumn…), or celebrating for any other holiday.
class HolidayNestiy extends StatelessWidget {
  const HolidayNestiy({super.key, required this.name, this.size = 64});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    holidayAsset(name),
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    errorBuilder: (_, _, _) => Nestiy(NestiyPose.celebrate, size: size),
  );
}
