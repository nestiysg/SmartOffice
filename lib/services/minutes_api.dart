import '../api/api_client.dart';

/// What the website's server can do for meeting minutes (`minutes.php?action=capabilities`).
class MinutesCaps {
  const MinutesCaps({required this.email, required this.support, this.summary = false});
  final bool email, support;

  /// Nestiy Record's minutes can be written by the website's AI (`summarise`).
  final bool summary;
}

/// Meeting minutes written by the website's AI from Nestiy Record's conversation.
class MeetingSummary {
  MeetingSummary({required this.summary, required this.topics, required this.decisions, required this.actions});
  final String summary;
  final List<({String title, String notes})> topics;
  final List<({String decision, String agreedBy})> decisions;
  final List<({String task, String owner, String due})> actions;

  factory MeetingSummary.fromJson(Map<String, dynamic> j) {
    String s(Object? v) => (v ?? '').toString().trim();
    List<Map> list(Object? v) => (v is List ? v : const []).whereType<Map>().toList();
    return MeetingSummary(
      summary: s(j['summary']),
      topics: [for (final t in list(j['topics'])) (title: s(t['title']), notes: s(t['notes']))].where((t) => t.notes.isNotEmpty || t.title.isNotEmpty).toList(),
      decisions: [for (final d in list(j['decisions'])) (decision: s(d['decision']), agreedBy: s(d['agreedBy']))].where((d) => d.decision.isNotEmpty).toList(),
      actions: [for (final a in list(j['actions'])) (task: s(a['task']), owner: s(a['owner']), due: s(a['due']))].where((a) => a.task.isNotEmpty).toList(),
    );
  }

  bool get isEmpty => summary.isEmpty && topics.isEmpty && decisions.isEmpty && actions.isEmpty;
}

class SupportReport {
  SupportReport(this.markdown, this.html, this.sentTo);
  final String markdown, html;
  final String? sentTo;
}

/// Emailing minutes, calendar reminders and Nestiy Support (`api/minutes.php`),
/// the same actions as "Finish meeting & share" on the website.
class MinutesApi {
  MinutesApi(this.api);
  final ApiClient api;

  Future<MinutesCaps> capabilities() async {
    final res = await api.get('minutes', 'capabilities');
    return MinutesCaps(email: res['email'] == true, support: res['support'] == true, summary: res['summary'] == true);
  }

  /// The website's AI writes the minutes from Nestiy Record's conversation (text only).
  Future<MeetingSummary> summarise({
    required String title,
    required String meetingDate,
    required List<String> attendees,
    required String transcript,
    String earlier = '',
  }) async {
    final res = await api.post('minutes', 'summarise', {
      'title': title,
      'meetingDate': meetingDate,
      'attendees': attendees,
      'transcript': transcript.length > 60000 ? transcript.substring(transcript.length - 60000) : transcript,
      'earlier': earlier.length > 8000 ? earlier.substring(0, 8000) : earlier,
    }, const Duration(minutes: 5));
    return MeetingSummary.fromJson(res);
  }

  /// Emails the minutes PDF; returns the addresses it went to and the ones that failed.
  Future<({List<String> sent, List<String> failed})> sendMinutes({
    required String title,
    required String meetingDate,
    required String filename,
    required String pdfBase64,
    required List<({String name, String email})> recipients,
    String note = '',
  }) async {
    final res = await api.post('minutes', 'send_minutes', {
      'title': title,
      'meetingDate': meetingDate,
      'filename': filename,
      'pdf': pdfBase64,
      'recipients': [
        for (final r in recipients) {'name': r.name, 'email': r.email},
      ],
      'note': note,
    }, const Duration(seconds: 120));
    List<String> strs(dynamic v) => (v as List? ?? const []).map((e) => e.toString()).toList();
    return (sent: strs(res['sent']), failed: strs(res['failed']));
  }

  /// Emails the task owner a calendar event on the due date (YYYY-MM-DD).
  Future<void> sendReminder({
    required String title,
    required String meetingDate,
    required String task,
    required String owner,
    required String email,
    required String due,
  }) async {
    await api.post('minutes', 'send_reminder', {'title': title, 'meetingDate': meetingDate, 'task': task, 'owner': owner, 'email': email, 'due': due});
  }

  /// Nestiy Support works on one action item (with an optional question) and
  /// writes a report; the server also emails it to the owner (or to you).
  Future<SupportReport> support({
    required String title,
    required String meetingDate,
    required String task,
    required String owner,
    required String email,
    required String due,
    required String context,
    String question = '',
  }) async {
    final res = await api.post('minutes', 'support', {
      'title': title,
      'meetingDate': meetingDate,
      'task': task,
      'owner': owner,
      'email': email,
      'due': due,
      'context': context,
      'question': question,
    }, const Duration(minutes: 5));
    return SupportReport((res['report'] as String?) ?? '', (res['reportHtml'] as String?) ?? '', res['sentTo'] as String?);
  }
}
