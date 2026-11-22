// Files attached to a calendar event, kept in the event itself (like photos on a page),
// so the website and the app see the same files:
//   event['files'] = [{id, name, type, size, data}]   (data: the file, base64)

import 'dart:convert';
import 'dart:typed_data';

import 'office_doc.dart';

/// The largest file that can be attached, and the most an event can hold.
const int kMaxEventFileBytes = 4 * 1024 * 1024;
const int kMaxEventFilesBytes = 10 * 1024 * 1024;

List<Map<String, dynamic>> eventFiles(Map e) => [
  for (final f in listOf(e['files']))
    if (f is Map) f.cast<String, dynamic>(),
];

int eventFilesBytes(Map e) => eventFiles(e).fold(0, (a, f) => a + numOr(f['size'], 0).toInt());

/// Why [bytes] can't be attached to [e] (null when it can).
String? eventFileProblem(Map e, int bytes) {
  if (bytes > kMaxEventFileBytes) return 'That file is over ${kMaxEventFileBytes ~/ (1024 * 1024)} MB.';
  if (eventFilesBytes(e) + bytes > kMaxEventFilesBytes) {
    return 'An event can hold up to ${kMaxEventFilesBytes ~/ (1024 * 1024)} MB of files. Remove one first.';
  }
  return null;
}

/// Attaches a file to [e]; returns it.
Map<String, dynamic> addEventFile(Map<String, dynamic> e, {required String name, required String type, required Uint8List bytes}) {
  final f = <String, dynamic>{'id': newId('file'), 'name': name, 'type': type, 'size': bytes.length, 'data': base64Encode(bytes)};
  e['files'] = [...eventFiles(e), f];
  return f;
}

void removeEventFile(Map<String, dynamic> e, String id) {
  final left = eventFiles(e).where((f) => f['id'] != id).toList();
  if (left.isEmpty) {
    e.remove('files');
  } else {
    e['files'] = left;
  }
}

Uint8List eventFileBytes(Map f) {
  try {
    return base64Decode(strOf(f['data']));
  } catch (_) {
    return Uint8List(0);
  }
}

/// "240 KB", "1.2 MB".
String fileSizeLabel(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// The MIME type for a file name, for files picked without one.
String mimeFor(String name) {
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  return switch (ext) {
    'pdf' => 'application/pdf',
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'heic' => 'image/heic',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    'txt' => 'text/plain',
    'csv' => 'text/csv',
    'doc' => 'application/msword',
    'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls' => 'application/vnd.ms-excel',
    'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt' => 'application/vnd.ms-powerpoint',
    'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'm4a' => 'audio/mp4',
    'mp3' => 'audio/mpeg',
    'mp4' => 'video/mp4',
    'mov' => 'video/quicktime',
    _ => 'application/octet-stream',
  };
}
