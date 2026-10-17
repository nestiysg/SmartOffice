import 'package:get/get.dart';

import '../../api/api_client.dart';
import '../../office/calendar_doc.dart';
import '../../office/office_doc.dart';
import '../../services/auth_service.dart';
import '../../services/calendar_api.dart';

/// Sends [event] to the calendar's other calendar when its settings say so
/// (an invitation on create / update, a cancellation on delete). Call after the
/// event's sequence is set. Returns a line to show, or null if nothing was sent.
Future<String?> syncEvent(Map<String, dynamic> item, Map<String, dynamic> event, CalendarChange change) async {
  if (Get.find<AuthService>().isGuest) return null;
  final to = syncTarget(item, change, event: event);
  if (to == null) return null;
  try {
    await Get.find<CalendarApi>().sendInvite(
      calendar: strOf(item['name']),
      event: eventForInvite(event),
      guests: [(name: '', email: to)],
      cancel: change == CalendarChange.delete,
    );
    if (change != CalendarChange.delete) event['syncedAt'] = DateTime.now().millisecondsSinceEpoch;
    return change == CalendarChange.delete ? 'Removed from your other calendar ($to).' : 'Sent to your other calendar ($to).';
  } on ApiException catch (e) {
    return 'Not sent to your other calendar: ${e.message}';
  }
}

/// Whether anything was emailed for this event before (so a change needs a higher sequence).
bool wasSent(Map event) => event['invitedAt'] != null || event['syncedAt'] != null;
