import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import 'calendar_sync.dart';
import 'event_status.dart';

import '../../api/api_client.dart';
import '../../app/theme.dart';
import '../../models/user.dart';
import '../../office/calendar_doc.dart';
import '../../office/minutes_share.dart' show collectMinutes, emailRe, ymd;
import '../../office/office_doc.dart';
import '../../services/calendar_api.dart';
import '../../widgets/dialogs.dart';
import '../../services/auth_service.dart';
import '../../widgets/fairy.dart';
import '../../widgets/guest_banner.dart';
import '../office/office_session.dart';

/// Add or change an event; guests get an email invitation their calendar app adds.
class EventEditorPage extends StatefulWidget {
  const EventEditorPage({
    super.key,
    required this.session,
    required this.itemId,
    this.eventId = '',
    required this.day,
    this.rescheduleOf,
    this.rescheduleDate,
    this.rescheduleStart,
  });

  final OfficeSession session;
  final String itemId;

  /// Empty for a new event.
  final String eventId;

  /// The day a new event starts on.
  final DateTime day;

  /// Rescheduling: the event moved to [day] (and [rescheduleStart], 'HH:mm'). Saving marks it
  /// rescheduled and links the two into one series.
  final String? rescheduleOf;
  final String? rescheduleStart;

  /// Rescheduling one date ('YYYY-MM-DD') of a repeating event: that date moves on its own.
  final String? rescheduleDate;

  @override
  State<EventEditorPage> createState() => _EventEditorPageState();
}

class _EventEditorPageState extends State<EventEditorPage> {
  late final Map<String, dynamic> _e; // working copy, saved on Save
  Map<String, dynamic>? _original;
  late final _title = TextEditingController(text: strOf(_e['title']));
  late final _location = TextEditingController(text: strOf(_e['location']));
  late final _notes = TextEditingController(text: strOf(_e['notes']));
  final _guestEmail = TextEditingController();
  late bool _sendInvites;
  bool _busy = false;

  /// The event being rescheduled, when this is its new date.
  Map<String, dynamic>? _movedFrom;

  /// The repeating event a moved date belongs to (the same as [_movedFrom] for a one-off).
  Map<String, dynamic>? _movedBase;

  OfficeSession get session => widget.session;
  Map<String, dynamic>? get item => session.itemById(widget.itemId);
  bool get isNew => _original == null;

  /// Invitations are emailed by the website, so they need an account.
  bool get _guest => Get.find<AuthService>().isGuest;

  @override
  void initState() {
    super.initState();
    if (widget.eventId.isNotEmpty) {
      for (final e in calendarEvents(item!)) {
        if (e['id'] == widget.eventId) _original = e;
      }
    }
    if (widget.rescheduleOf != null) {
      _movedBase = calendarEvents(item!).where((e) => e['id'] == widget.rescheduleOf).firstOrNull;
      final date = widget.rescheduleDate;
      _movedFrom = _movedBase == null || date == null ? _movedBase : occurrenceOf(_movedBase!, dayOf(date));
    }
    final o = _original;
    final from = _movedFrom;
    _e = from != null
        ? rescheduledCopy(from, widget.day, start: widget.rescheduleStart)
        : o == null
        ? newEvent(day: widget.day)
        : {
            ...o,
            'guests': [for (final g in listOf(o['guests']).whereType<Map>()) Map<String, dynamic>.from(g)],
          };
    // New events invite their guests; changes go to guests who were invited, so their calendars stay up to date.
    _sendInvites = !_guest && (from != null ? from['invitedAt'] != null : isNew || o?['invitedAt'] != null);
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _notes.dispose();
    _guestEmail.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _guests => (_e['guests'] as List).cast<Map<String, dynamic>>();

  /// People with an email in this Office's meeting minutes, to invite quickly.
  List<({String name, String email})> get _people {
    final out = <String, ({String name, String email})>{};
    for (final it in session.items) {
      if (it['kind'] != ItemKind.minutes.id) continue;
      for (final a in collectMinutes(it).attendees) {
        if (a.email.isNotEmpty) out[a.email] = (name: a.name, email: a.email);
      }
    }
    final have = _guests.map((g) => strOf(g['email']).toLowerCase()).toSet();
    return out.values.where((p) => !have.contains(p.email.toLowerCase())).toList();
  }

  Future<void> _pickDate(bool end) async {
    final current = dayOf(end ? lastDay(_e) : strOf(_e['date']));
    final d = await showDatePicker(context: context, initialDate: current, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d == null) return;
    setState(() {
      if (end) {
        _e['endDate'] = ymd(d).compareTo(strOf(_e['date'])) > 0 ? ymd(d) : '';
      } else {
        // keep the length of a multi-day event
        final len = dayOf(lastDay(_e)).difference(dayOf(strOf(_e['date']))).inDays;
        // a weekly repeat on one day follows the new start day; several days picked stay as they are
        if (repeatOf(_e)['freq'] == 'weekly' && listOf(repeatOf(_e)['days']).length <= 1) {
          _e['repeat'] = <String, dynamic>{...repeatOf(_e).cast<String, dynamic>(), 'days': [d.weekday]};
        }
        _e['date'] = ymd(d);
        _e['endDate'] = len > 0 ? ymd(d.add(Duration(days: len))) : '';
      }
    });
  }

  Future<void> _pickTime(bool end) async {
    final s = end ? eventEnd(_e) : eventStart(_e);
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(s));
    if (t == null) return;
    final hhmm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    setState(() {
      if (end) {
        _e['end'] = hhmm;
      } else {
        // move the end with the start
        final length = eventEnd(_e).difference(eventStart(_e));
        _e['start'] = hhmm;
        final newEnd = eventStart(_e).add(length);
        _e['end'] = DateFormat('HH:mm').format(newEnd);
        if (ymd(newEnd) != strOf(_e['date'])) _e['endDate'] = ymd(newEnd);
      }
    });
  }

  void _addGuest(String email, [String name = '']) {
    final m = emailRe.firstMatch(email.trim());
    if (m == null) {
      showMessage('That doesn’t look like an email address.', error: true);
      return;
    }
    final addr = m.group(0)!.toLowerCase();
    if (_guests.any((g) => strOf(g['email']).toLowerCase() == addr)) return;
    setState(() {
      _guests.add({'name': name, 'email': addr});
      _guestEmail.clear();
      _sendInvites = !_guest;
    });
  }

  Future<void> _save() async {
    final it = item;
    if (it == null || _busy) return;
    if (_guestEmail.text.trim().isNotEmpty) _addGuest(_guestEmail.text);
    final title = _title.text.trim();
    if (title.isEmpty) {
      showMessage('Give the event a title.', error: true);
      return;
    }
    _e['title'] = title;
    _e['location'] = _location.text.trim();
    _e['notes'] = _notes.text.trim();
    if (!eventEnd(_e).isAfter(eventStart(_e)) && _e['allDay'] != true) {
      showMessage('The event has to end after it starts.', error: true);
      return;
    }

    final guests = guestsOf(_e);
    final invitedBefore = listOf(_original?['invited']).map(strOf).toSet();
    final removed = invitedBefore.difference(guests.map((g) => g.email).toSet());
    final change = isNew ? CalendarChange.create : CalendarChange.update;
    final syncing = !_guest && syncTarget(it, change) != null;
    if (!isNew && wasSent(_original!) && ((_sendInvites && guests.isNotEmpty) || removed.isNotEmpty || syncing)) {
      _e['sequence'] = numOr(_e['sequence'], 0).toInt() + 1; // calendars replace the earlier invitation
    }

    // the status and series may have changed (status buttons) since this page opened
    for (final k in const ['status', 'series', 'rescheduledFrom', 'rescheduledTo']) {
      final o = _original;
      if (o == null) continue;
      if (o.containsKey(k)) {
        _e[k] = o[k];
      } else {
        _e.remove(k);
      }
    }

    // Save first: the event is kept even if the email can't be sent.
    final target = _original ?? <String, dynamic>{};
    target
      ..clear()
      ..addAll(_e);
    if (isNew) (calendarOf(it)['events'] as List).add(target);
    final from = _movedFrom;
    final movedDate = strOf(from?['occurrence']);
    if (isNew && from != null) {
      if (movedDate.isEmpty) {
        linkReschedule(from, target);
      } else {
        // one date of a repeating event: that date shows as rescheduled, the new date is a one-off
        setOccurrenceStatus(_movedBase!, movedDate, EventStatus.rescheduled);
        target
          ..['rescheduledFrom'] = strOf(_movedBase!['id'])
          ..['rescheduledFromDate'] = movedDate;
      }
    }
    session.changed(item: it);

    final api = Get.find<CalendarApi>();
    final messages = <String>[];
    setState(() => _busy = true);
    try {
      if (_sendInvites && guests.isNotEmpty) {
        final res = await api.sendInvite(calendar: strOf(it['name']), event: eventForInvite(target), guests: guests);
        target['invitedAt'] = DateTime.now().millisecondsSinceEpoch;
        target['invited'] = {...invitedBefore, ...res.sent}.where((e) => !removed.contains(e)).toList();
        messages.add('Invitation emailed to ${res.sent.join(', ')}${res.failed.isNotEmpty ? ' (not sent to ${res.failed.join(', ')})' : ''}.');
      }
      if (removed.isNotEmpty) {
        await api.sendInvite(
          calendar: strOf(it['name']),
          event: eventForInvite(target),
          guests: [for (final r in removed) (name: '', email: r)],
          cancel: true,
        );
        target['invited'] = listOf(target['invited']).map(strOf).where((e) => !removed.contains(e)).toList();
        messages.add('Told ${removed.join(', ')} they’re no longer invited.');
      }
      final synced = await syncEvent(it, target, change);
      if (synced != null) messages.add(synced);
      if (from != null && movedDate.isEmpty) messages.addAll(await _retireOld(it, from));
    } on ApiException catch (e) {
      messages.add('Saved, but the email wasn’t sent: ${e.message}');
    } finally {
      session.changed(item: it);
      if (mounted) setState(() => _busy = false);
    }
    Get.back();
    if (messages.isNotEmpty) showMessage(messages.join('\n'), error: messages.last.startsWith('Saved, but'));
  }

  /// The old date of a rescheduled event: its invitation and its copy in the other calendar
  /// are cancelled, since the new date is a new invitation.
  Future<List<String>> _retireOld(Map<String, dynamic> it, Map<String, dynamic> old) async {
    final out = <String>[];
    final invited = listOf(old['invited']).map(strOf).where((e) => e.isNotEmpty).toList();
    final synced = syncTarget(it, CalendarChange.delete, event: old) != null;
    if (invited.isEmpty && !synced) return out;
    old['sequence'] = numOr(old['sequence'], 0).toInt() + 1;
    if (invited.isNotEmpty) {
      await Get.find<CalendarApi>().sendInvite(
        calendar: strOf(it['name']),
        event: eventForInvite(old),
        guests: [for (final e in invited) (name: '', email: e)],
        cancel: true,
      );
      out.add('The old date was cancelled for ${invited.join(', ')}.');
    }
    final s = await syncEvent(it, old, CalendarChange.delete);
    if (s != null) out.add(s);
    return out;
  }

  /// Completed, Cancelled, Reschedule… (the same as the button on the calendar).
  Future<void> _status() async {
    final o = _original;
    if (o == null) return;
    await showEventActions(session, widget.itemId, o);
    if (!mounted) return;
    // rescheduled: the new date was saved on its own page
    if (EventStatus.of(o) == EventStatus.rescheduled && _e['status'] != EventStatus.rescheduled.id) {
      Get.back();
      return;
    }
    setState(() {
      for (final k in const ['status', 'series', 'rescheduledFrom', 'rescheduledTo', 'sequence', 'syncedAt']) {
        if (o.containsKey(k)) {
          _e[k] = o[k];
        } else {
          _e.remove(k);
        }
      }
    });
  }

  Future<void> _delete() async {
    final it = item;
    final o = _original;
    if (it == null || o == null) return;
    final invited = listOf(o['invited']).map(strOf).where((e) => e.isNotEmpty).toList();
    final choice = await Get.dialog<String>(
      barrierColor: kDialogBarrier,
      AlertDialog(
        icon: const Nestiy(NestiyPose.oops, size: 80),
        title: const Text('Delete this event?'),
        content: Text(
          invited.isEmpty
              ? '“${strOf(o['title'])}” will be removed from this calendar.'
              : '“${strOf(o['title'])}” will be removed. You can also email the guests a cancellation, so it disappears from their calendars too.',
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('Keep')),
          if (invited.isNotEmpty)
            TextButton(
              onPressed: () => Get.back(result: 'cancel'),
              child: const Text('Delete & tell guests'),
            ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => Get.back(result: 'delete'),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (choice == null) return;
    (calendarOf(it)['events'] as List).remove(o);
    session.changed(item: it);
    if (choice == 'cancel' || syncTarget(it, CalendarChange.delete, event: o) != null) o['sequence'] = numOr(o['sequence'], 0).toInt() + 1;
    final synced = await BusyOverlay.run(() => syncEvent(it, o, CalendarChange.delete), label: 'Updating your other calendar…');
    if (synced != null) showMessage(synced, error: synced.startsWith('Not sent'));
    if (choice == 'cancel') {
      try {
        await BusyOverlay.run(
          () => Get.find<CalendarApi>().sendInvite(
            calendar: strOf(it['name']),
            event: eventForInvite(o),
            guests: [for (final e in invited) (name: '', email: e)],
            cancel: true,
          ),
          label: 'Telling guests…',
        );
        showMessage('Deleted, and the guests were told.');
      } on ApiException catch (e) {
        showMessage('Deleted, but the cancellation wasn’t sent: ${e.message}', error: true);
      }
    }
    Get.back();
  }

  /// The repeat choices for the start date: "Every month on the third Monday" and so on.
  List<(String, Map<String, dynamic>?)> _repeatChoices() {
    final first = dayOf(strOf(_e['date']));
    final day = DateFormat('EEEE').format(first);
    const nth = ['first', 'second', 'third', 'fourth', 'fifth'];
    return [
      ('Does not repeat', null),
      ('Every day', {'freq': 'daily'}),
      ('Every weekday (Mon–Fri)', {'freq': 'weekly', 'days': [1, 2, 3, 4, 5]}),
      ('Every week on $day', {'freq': 'weekly', 'days': [first.weekday]}),
      ('Every month on day ${first.day}', {'freq': 'monthly', 'by': 'date'}),
      ('Every month on the ${nth[weekOfMonth(first) - 1]} $day', {'freq': 'monthly', 'by': 'weekday'}),
      if (isLastWeekday(first)) ('Every month on the last $day', {'freq': 'monthly', 'by': 'lastWeekday'}),
      ('Every year on ${DateFormat('d MMMM').format(first)}', {'freq': 'yearly'}),
    ];
  }

  /// Which of [_repeatChoices] the event's repeat is (weekly with other days counts as weekly).
  int _repeatIndex(List<(String, Map<String, dynamic>?)> choices) {
    if (!repeats(_e)) return 0;
    final r = repeatOf(_e);
    final days = repeatDays(_e);
    for (var i = 1; i < choices.length; i++) {
      final c = choices[i].$2!;
      if (c['freq'] != r['freq']) continue;
      if (c['freq'] == 'weekly') {
        final weekdays = days.length == 5 && days.every((d) => d <= 5);
        if ((c['days'] as List).length == 5 ? weekdays : !weekdays) return i;
        continue;
      }
      if (c['freq'] == 'monthly' && (c['by'] ?? 'date') != (strOf(r['by']).isEmpty ? 'date' : r['by'])) continue;
      return i;
    }
    return 0;
  }

  Widget _repeatSection() {
    final choices = _repeatChoices();
    final index = _repeatIndex(choices);
    final r = repeatOf(_e);
    final freq = strOf(r['freq']);
    final every = numOr(r['interval'], 1).toInt().clamp(1, 99);
    final unit = switch (freq) {
      'daily' => every == 1 ? 'day' : 'days',
      'weekly' => every == 1 ? 'week' : 'weeks',
      'monthly' => every == 1 ? 'month' : 'months',
      _ => every == 1 ? 'year' : 'years',
    };
    final until = strOf(r['until']);
    void update(void Function(Map<String, dynamic> r) change) => setState(() {
      final m = Map<String, dynamic>.from(_e['repeat'] as Map);
      change(m);
      _e['repeat'] = m;
    });
    final style = (Theme.of(context).textTheme.bodyLarge ?? const TextStyle()).copyWith(fontSize: 15, color: AppColors.deep);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.repeat, color: AppColors.muted, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  key: const ValueKey('event-repeat'),
                  value: index,
                  isExpanded: true,
                  style: style,
                  dropdownColor: AppColors.card,
                  borderRadius: BorderRadius.circular(16),
                  items: [
                    for (var i = 0; i < choices.length; i++)
                      DropdownMenuItem(value: i, child: Text(choices[i].$1, overflow: TextOverflow.ellipsis, style: style)),
                  ],
                  onChanged: (i) => setState(() {
                    final c = i == null ? null : choices[i].$2;
                    if (c == null) {
                      _e.remove('repeat');
                    } else {
                      _e['repeat'] = <String, dynamic>{...c, 'interval': every, if (until.isNotEmpty) 'until': until};
                    }
                  }),
                ),
              ),
            ),
          ],
        ),
        if (freq.isNotEmpty) ...[
          if (freq == 'weekly') ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              children: [
                for (var d = 1; d <= 7; d++)
                  FilterChip(
                    key: ValueKey('repeat-day-$d'),
                    label: Text(const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][d - 1]),
                    showCheckmark: false,
                    selected: repeatDays(_e).contains(d),
                    onSelected: (on) => update((m) {
                      final days = repeatDays(_e).toSet();
                      on ? days.add(d) : days.remove(d);
                      if (days.isNotEmpty) m['days'] = days.toList()..sort();
                    }),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Text('Every', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
              IconButton(
                tooltip: 'Less often',
                onPressed: every > 1 ? () => update((m) => m['interval'] = every - 1) : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text('$every', key: const ValueKey('repeat-interval'), style: heading(16)),
              IconButton(
                tooltip: 'More apart',
                onPressed: every < 99 ? () => update((m) => m['interval'] = every + 1) : null,
                icon: const Icon(Icons.add_circle_outline),
              ),
              Text(unit, style: TextStyle(color: AppColors.deep)),
            ],
          ),
          Row(
            children: [
              Text('Ends', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('repeat-until'),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42)),
                  onPressed: () async {
                    final start = dayOf(strOf(_e['date']));
                    final d = await showDatePicker(
                      context: context,
                      helpText: 'Repeat until',
                      initialDate: until.isEmpty ? DateTime(start.year, start.month + 3, start.day) : dayOf(until),
                      firstDate: start,
                      lastDate: DateTime(2100),
                    );
                    if (d != null) update((m) => m['until'] = ymd(d));
                  },
                  child: Text(until.isEmpty ? 'Never' : DateFormat('EEE d MMM y').format(dayOf(until))),
                ),
              ),
              if (until.isNotEmpty)
                IconButton(tooltip: 'Never ends', onPressed: () => update((m) => m.remove('until')), icon: const Icon(Icons.close)),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(repeatLabel(_e), key: const ValueKey('repeat-summary'), style: TextStyle(color: AppColors.muted, fontSize: 13)),
          ),
        ],
      ],
    );
  }

  Widget _whenRow(String label, bool end) {
    final allDay = _e['allDay'] == true;
    final d = end ? dayOf(lastDay(_e)) : dayOf(strOf(_e['date']));
    final t = end ? eventEnd(_e) : eventStart(_e);
    return Row(
      children: [
        SizedBox(
          width: 56,
          child: Text(
            label,
            style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(
          child: OutlinedButton(
            key: ValueKey('$label-date'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
            onPressed: () => _pickDate(end),
            child: Text(DateFormat(d.year == DateTime.now().year ? 'EEE d MMM' : 'd MMM y').format(d)),
          ),
        ),
        if (!allDay) ...[
          const SizedBox(width: 8),
          SizedBox(
            width: 112,
            child: OutlinedButton(
              key: ValueKey('$label-time'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
              onPressed: () => _pickTime(end),
              child: Text(DateFormat.jm().format(t)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _statusCard() {
    final it = item!;
    final status = EventStatus.of(_original!);
    final series = eventSeries(it, _original!);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        key: const ValueKey('event-status-card'),
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text('Status', style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
                const SizedBox(width: 10),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: status == EventStatus.planned
                        ? Text('Planned', style: TextStyle(color: AppColors.deep, fontWeight: FontWeight.w700))
                        : EventStatusChip(status: status),
                  ),
                ),
                FilledButton.tonalIcon(
                  key: const ValueKey('event-status-button'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    textStyle: heading(14.5, weight: FontWeight.w700),
                  ),
                  onPressed: _busy ? null : _status,
                  icon: const Icon(Icons.task_alt, size: 18),
                  label: Text(status == EventStatus.rescheduled ? 'New date' : 'Update'),
                ),
              ],
            ),
            if (series.length > 1) ...[
              const SizedBox(height: 10),
              Text('Timeline', style: heading(15)),
              const SizedBox(height: 4),
              EventTimeline(
                item: it,
                event: _original!,
                onOpen: (e) => Get.off(() => EventEditorPage(session: session, itemId: widget.itemId, eventId: strOf(e['id']), day: dayOf(strOf(e['date'])))),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final people = _people;
    final guests = _guests;
    final invitedBefore = _original?['invitedAt'] != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(_movedFrom != null ? 'Reschedule' : (isNew ? 'New event' : 'Event')),
        actions: [
          if (!isNew)
            IconButton(
              tooltip: 'Delete event',
              onPressed: _busy ? null : _delete,
              icon: Icon(Icons.delete_outline, color: AppColors.danger),
            ),
          TextButton(onPressed: _busy ? null : _save, child: const Text('Save')),
        ],
      ),
      body: FairyBackdrop(
        sparkles: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_movedFrom != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: GlassCard(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Row(
                    children: [
                      Icon(Icons.event_repeat, color: Color(kRescheduledColor)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Moving from ${eventWhen(_movedFrom!)}. Check the new date and time, then Save.',
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            // a repeating event's dates each have their own status, on the calendar
            if (!isNew && !repeats(_original!)) _statusCard(),
            GlassCard(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const ValueKey('event-title'),
                    controller: _title,
                    autofocus: isNew,
                    textCapitalization: TextCapitalization.sentences,
                    style: heading(19),
                    decoration: const InputDecoration(hintText: 'Title, e.g. Team lunch'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final c in kEventColors.entries)
                        GestureDetector(
                          onTap: () => setState(() => _e['color'] = c.key),
                          child: Container(
                            width: 30,
                            height: 30,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: Color(c.value),
                              shape: BoxShape.circle,
                              border: Border.all(color: _e['color'] == c.key ? AppColors.deep : Colors.transparent, width: 2.5),
                            ),
                            child: _e['color'] == c.key ? const Icon(Icons.check, size: 16, color: Colors.white) : null,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('All day'),
                    value: _e['allDay'] == true,
                    onChanged: (v) => setState(() => _e['allDay'] = v),
                  ),
                  _whenRow('Starts', false),
                  const SizedBox(height: 8),
                  _whenRow('Ends', true),
                  // a moved date is a one-off event
                  if (_movedFrom == null) ...[const SizedBox(height: 12), _repeatSection()],
                ],
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                children: [
                  TextField(
                    controller: _location,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.place_outlined), hintText: 'Location or video call link'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _notes,
                    minLines: 2,
                    maxLines: 6,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.notes), hintText: 'Notes'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            GlassCard(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Guests', style: heading(17)),
                  const SizedBox(height: 4),
                  Text(
                    'They get an email invitation; one tap adds the event to their own calendar.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final g in guests)
                        InputChip(
                          avatar: Icon(
                            listOf(_original?['invited']).contains(g['email']) ? Icons.mark_email_read_outlined : Icons.person_outline,
                            size: 18,
                          ),
                          label: Text(strOf(g['name']).isEmpty ? strOf(g['email']) : '${g['name']} · ${g['email']}'),
                          onDeleted: () => setState(() => guests.remove(g)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('guest-email'),
                          controller: _guestEmail,
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          decoration: const InputDecoration(hintText: 'Add a guest’s email', isDense: true),
                          onSubmitted: _addGuest,
                        ),
                      ),
                      IconButton(tooltip: 'Add guest', onPressed: () => _addGuest(_guestEmail.text), icon: const Icon(Icons.person_add_alt_1)),
                    ],
                  ),
                  if (people.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('From your meeting minutes', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final p in people.take(12))
                          ActionChip(avatar: const Icon(Icons.add, size: 16), label: Text(p.name), onPressed: () => _addGuest(p.email, p.name)),
                      ],
                    ),
                  ],
                  if (guests.isNotEmpty && _guest)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.lock_outline, color: AppColors.muted),
                      title: const Text('Sign in to email invitations'),
                      trailing: TextButton(onPressed: signInFromGuest, child: const Text('Sign in')),
                    )
                  else if (guests.isNotEmpty)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _sendInvites,
                      onChanged: (v) => setState(() => _sendInvites = v ?? false),
                      title: Text(invitedBefore ? 'Email the changes to guests' : 'Email invitations when I save'),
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
