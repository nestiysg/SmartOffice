import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../api/api_client.dart';
import '../../app/theme.dart';
import '../../office/calendar_doc.dart';
import '../../office/office_doc.dart';
import '../../services/auth_service.dart';
import '../../services/calendar_api.dart';
import '../../widgets/dialogs.dart';
import '../office/office_session.dart';
import 'calendar_sync.dart';
import 'event_editor_page.dart';
import 'event_files_card.dart';
import '../../office/event_files.dart';

/// The status button on an event: Completed, Cancelled or Reschedule (and back to planned).
Future<void> showEventActions(OfficeSession session, String itemId, Map<String, dynamic> event) async {
  final item = session.itemById(itemId);
  if (item == null) return;
  final status = EventStatus.of(event);
  final date = strOf(event['occurrence']);
  // a date of a repeating event that was moved: the one-off event it was moved to
  final next = date.isNotEmpty
      ? calendarEvents(item).where((e) => e['rescheduledFrom'] == event['id'] && e['rescheduledFromDate'] == date).firstOrNull
      : event['rescheduledTo'] == null
      ? null
      : calendarEvents(item).where((e) => e['id'] == event['rescheduledTo']).firstOrNull;
  final choice = await optionSheet<String>([
    Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Text(strOf(event['title']).isEmpty ? 'Event' : strOf(event['title']), style: heading(18), maxLines: 2, overflow: TextOverflow.ellipsis),
    ),
    if (date.isNotEmpty)
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
        child: Text('This date only: ${DateFormat('EEE d MMM y').format(dayOf(date))}', style: TextStyle(color: AppColors.muted)),
      ),
    if (status == EventStatus.rescheduled)
      ListTile(
        key: const ValueKey('event-open-next'),
        leading: Icon(Icons.event_repeat, color: Color(kRescheduledColor)),
        title: const Text('Open the new date'),
        subtitle: next == null ? null : Text(eventWhen(next)),
        onTap: () => Get.back(result: 'next'),
      )
    else ...[
      if (status != EventStatus.done)
        ListTile(
          key: const ValueKey('event-done'),
          leading: Icon(Icons.check_circle, color: Color(kDoneColor)),
          title: const Text('Completed'),
          onTap: () => Get.back(result: 'done'),
        ),
      if (status != EventStatus.cancelled)
        ListTile(
          key: const ValueKey('event-cancel'),
          leading: Icon(Icons.cancel, color: Color(kCancelledColor)),
          title: const Text('Cancelled'),
          onTap: () => Get.back(result: 'cancelled'),
        ),
      ListTile(
        key: const ValueKey('event-reschedule'),
        leading: Icon(Icons.event_repeat, color: Color(kRescheduledColor)),
        title: const Text('Reschedule…'),
        subtitle: const Text('Pick a new date and time'),
        onTap: () => Get.back(result: 'reschedule'),
      ),
      if (status != EventStatus.planned)
        ListTile(
          key: const ValueKey('event-planned'),
          leading: Icon(Icons.undo, color: AppColors.muted),
          title: const Text('Mark as planned again'),
          onTap: () => Get.back(result: 'planned'),
        ),
    ],
  ]);
  switch (choice) {
    case 'done':
      await setStatus(session, itemId, event, EventStatus.done);
    case 'cancelled':
      await setStatus(session, itemId, event, EventStatus.cancelled);
    case 'planned':
      await setStatus(session, itemId, event, EventStatus.planned);
    case 'reschedule':
      await reschedule(session, itemId, event);
    case 'next':
      if (next != null) await Get.to(() => EventEditorPage(session: session, itemId: itemId, eventId: strOf(next['id']), day: dayOf(strOf(next['date']))));
  }
}

/// Marks [event] completed, cancelled or planned. A cancellation can also be emailed to the
/// guests, and takes the event off the calendar it is sent to; planned again puts it back.
Future<void> setStatus(OfficeSession session, String itemId, Map<String, dynamic> event, EventStatus status) async {
  final item = session.itemById(itemId);
  if (item == null) return;
  // one date of a repeating event: kept on the event, for that date only
  final date = strOf(event['occurrence']);
  if (date.isNotEmpty) {
    final base = calendarEvents(item).where((e) => e['id'] == event['id']).firstOrNull;
    if (base == null) return;
    setOccurrenceStatus(base, date, status);
    setEventStatus(event, status);
    session.changed(item: item);
    showMessage(
      status == EventStatus.planned ? 'Marked as planned.' : '${DateFormat('EEE d MMM').format(dayOf(date))} marked as ${status.label.toLowerCase()}.',
    );
    return;
  }
  final was = EventStatus.of(event);
  final invited = listOf(event['invited']).map(strOf).where((e) => e.isNotEmpty).toList();
  var tellGuests = false;
  if (status == EventStatus.cancelled && invited.isNotEmpty && !Get.find<AuthService>().isGuest) {
    final r = await Get.dialog<String>(
      barrierColor: kDialogBarrier,
      AlertDialog(
        title: const Text('Tell the guests?'),
        content: Text('Email ${invited.join(', ')} that “${strOf(event['title'])}” is cancelled, so it leaves their calendars too.'),
        actions: [
          TextButton(
            onPressed: () => Get.back(result: 'no'),
            child: const Text('Don’t tell them'),
          ),
          TextButton(
            onPressed: () => Get.back(result: 'yes'),
            child: const Text('Tell guests'),
          ),
        ],
      ),
    );
    if (r == null) return;
    tellGuests = r == 'yes';
  }
  setEventStatus(event, status);
  session.changed(item: item);

  // the calendar it is sent to: a cancelled event is taken off, one planned again goes back
  final cancelling = status == EventStatus.cancelled;
  final restoring = was == EventStatus.cancelled && status == EventStatus.planned;
  final messages = <String>[status == EventStatus.planned ? 'Marked as planned.' : 'Marked as ${status.label.toLowerCase()}.'];
  if (cancelling || restoring) {
    final change = cancelling ? CalendarChange.delete : CalendarChange.update;
    if (syncTarget(item, change, event: event) != null || tellGuests) event['sequence'] = numOr(event['sequence'], 0).toInt() + 1;
    final synced = await BusyOverlay.run(() => syncEvent(item, event, change), label: 'Updating your other calendar…');
    if (synced != null) messages.add(synced);
  }
  if (tellGuests) {
    try {
      await BusyOverlay.run(
        () => Get.find<CalendarApi>().sendInvite(
          calendar: strOf(item['name']),
          event: eventForInvite(event),
          guests: [for (final e in invited) (name: '', email: e)],
          cancel: true,
        ),
        label: 'Telling guests…',
      );
      messages.add('The guests were told.');
    } on ApiException catch (e) {
      messages.add('The cancellation wasn’t emailed: ${e.message}');
    }
  }
  session.changed(item: item);
  showMessage(messages.join('\n'));
}

/// Picks a new day (and start time), then opens the moved copy to check and save. Saving it
/// marks [event] rescheduled and links the two (see [EventEditorPage.rescheduleOf]).
Future<void> reschedule(OfficeSession session, String itemId, Map<String, dynamic> event) async {
  final ctx = Get.context;
  if (ctx == null) return;
  final day = await showDatePicker(
    context: ctx,
    helpText: 'New date',
    initialDate: dayOf(strOf(event['date'])),
    firstDate: DateTime(2000),
    lastDate: DateTime(2100),
  );
  if (day == null || !ctx.mounted) return;
  String? start;
  if (event['allDay'] != true) {
    final t = await showTimePicker(context: ctx, helpText: 'New start time', initialTime: TimeOfDay.fromDateTime(eventStart(event)));
    if (t == null) return;
    start = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }
  await Get.to(
    () => EventEditorPage(
      session: session,
      itemId: itemId,
      day: day,
      rescheduleOf: strOf(event['id']),
      rescheduleDate: strOf(event['occurrence']).isEmpty ? null : strOf(event['occurrence']),
      rescheduleStart: start,
    ),
  );
}

/// A small coloured label with the event's status (nothing for a planned event).
class EventStatusChip extends StatelessWidget {
  const EventStatusChip({super.key, required this.status});
  final EventStatus status;

  @override
  Widget build(BuildContext context) {
    if (status == EventStatus.planned) return const SizedBox.shrink();
    final c = Color(switch (status) {
      EventStatus.done => kDoneColor,
      EventStatus.cancelled => kCancelledColor,
      _ => kRescheduledColor,
    });
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)),
      child: Text(
        status.label,
        style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Every date of a rescheduled event, the latest on top, with what happened to each and
/// its notes and files.
class EventTimeline extends StatelessWidget {
  const EventTimeline({super.key, required this.item, required this.event, required this.onOpen});
  final Map<String, dynamic> item;
  final Map event;
  final ValueChanged<Map<String, dynamic>> onOpen;

  @override
  Widget build(BuildContext context) {
    final series = eventSeries(item, event).reversed.toList();
    return Column(
      key: const ValueKey('event-timeline'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < series.length; i++)
          InkWell(
            onTap: series[i]['id'] == event['id'] ? null : () => onOpen(series[i]),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 28,
                    child: Column(
                      children: [
                        Expanded(child: Container(width: 2, color: i == 0 ? Colors.transparent : AppColors.muted.withValues(alpha: 0.35))),
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: Color(eventColor(item, series[i])),
                            shape: BoxShape.circle,
                            border: series[i]['id'] == event['id'] ? Border.all(color: AppColors.deep, width: 2) : null,
                          ),
                        ),
                        Expanded(child: Container(width: 2, color: i == series.length - 1 ? Colors.transparent : AppColors.muted.withValues(alpha: 0.35))),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            series[i]['allDay'] == true
                                ? DateFormat('EEE d MMM y').format(eventStart(series[i]))
                                : DateFormat('EEE d MMM y, h:mm a').format(eventStart(series[i])),
                            style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.deep),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              if (i == 0 && series.length > 1)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: Text(
                                    'Latest',
                                    style: TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.w800),
                                  ),
                                ),
                              EventStatusChip(status: EventStatus.of(series[i])),
                              if (EventStatus.of(series[i]) == EventStatus.planned)
                                Text(
                                  'Planned',
                                  style: TextStyle(color: AppColors.muted, fontSize: 12, fontWeight: FontWeight.w600),
                                ),
                              if (series[i]['id'] == event['id']) Text('  · this one', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                            ],
                          ),
                          if (strOf(series[i]['notes']).isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              strOf(series[i]['notes']),
                              key: ValueKey('timeline-notes-${series[i]['id']}'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: AppColors.deep, fontSize: 13),
                            ),
                          ],
                          if (eventFiles(series[i]).isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                for (final f in eventFiles(series[i]))
                                  ActionChip(
                                    visualDensity: VisualDensity.compact,
                                    avatar: const Icon(Icons.attach_file, size: 16),
                                    label: Text(strOf(f['name']), overflow: TextOverflow.ellipsis),
                                    onPressed: () => openEventFile(f),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (series[i]['id'] != event['id']) Icon(Icons.chevron_right, color: AppColors.muted),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
