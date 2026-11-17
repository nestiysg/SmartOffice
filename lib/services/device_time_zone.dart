import 'package:flutter_timezone/flutter_timezone.dart';

import '../office/calendar_doc.dart';

/// Reads the phone's time zone ("Asia/Singapore") once at start-up, for invitations of
/// repeating events (see [deviceTimeZone]).
Future<void> loadDeviceTimeZone() async {
  try {
    deviceTimeZone = (await FlutterTimezone.getLocalTimezone()).identifier;
  } catch (_) {
    deviceTimeZone = ''; // the website then repeats in UTC
  }
}
