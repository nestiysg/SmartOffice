import '../api/api_client.dart';

/// Calendar invitations by email (`api/calendar.php`).
class CalendarApi {
  CalendarApi(this.api);
  final ApiClient api;

  /// Emails each guest an invitation (or, with [cancel], a cancellation) for [event]
  /// (see eventForInvite()). Returns the addresses it went to and the ones that failed.
  Future<({List<String> sent, List<String> failed})> sendInvite({
    required String calendar,
    required Map<String, dynamic> event,
    required List<({String name, String email})> guests,
    bool cancel = false,
    String note = '',
  }) async {
    final res = await api.post('calendar', 'send_invite', {
      'calendar': calendar,
      'method': cancel ? 'CANCEL' : 'REQUEST',
      'event': event,
      'recipients': [
        for (final g in guests) {'name': g.name, 'email': g.email},
      ],
      'note': note,
    }, const Duration(seconds: 90));
    List<String> strs(dynamic v) => (v as List? ?? const []).map((e) => e.toString()).toList();
    return (sent: strs(res['sent']), failed: strs(res['failed']));
  }

  /// Emails a copy of the calendar (.ics) to [email], to add to another calendar.
  Future<void> sendCalendar({required String calendar, required List<Map<String, dynamic>> events, required String email, String note = ''}) async {
    await api.post('calendar', 'send_calendar', {'calendar': calendar, 'events': events, 'email': email, 'note': note}, const Duration(seconds: 90));
  }
}
