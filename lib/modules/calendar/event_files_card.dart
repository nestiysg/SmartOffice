import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/theme.dart';
import '../../office/event_files.dart';
import '../../office/office_doc.dart';
import '../../widgets/dialogs.dart';

/// The files attached to an event: tap one to open or share it, ✕ to remove it, and
/// "Attach a file" to add one (up to [kMaxEventFileBytes] each).
class EventFilesList extends StatelessWidget {
  const EventFilesList({super.key, required this.event, required this.onChanged});
  final Map<String, dynamic> event;
  final VoidCallback onChanged;

  Future<void> _attach() async {
    final List<XFile> picked;
    try {
      picked = await openFiles();
    } catch (e) {
      showMessage('Could not open your files: $e', error: true);
      return;
    }
    for (final x in picked) {
      final bytes = await x.readAsBytes();
      final problem = eventFileProblem(event, bytes.length);
      if (problem != null) {
        showMessage('${x.name}: $problem', error: true);
        continue;
      }
      addEventFile(event, name: x.name, type: x.mimeType ?? mimeFor(x.name), bytes: bytes);
    }
    if (picked.isNotEmpty) onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final files = eventFiles(event);
    return Column(
      key: const ValueKey('event-files'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final f in files)
          ListTile(
            key: ValueKey('event-file-${f['id']}'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(_iconFor(strOf(f['type'])), color: AppColors.primary),
            title: Text(strOf(f['name']), maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(fileSizeLabel(numOr(f['size'], 0).toInt())),
            onTap: () => openEventFile(f),
            trailing: IconButton(
              tooltip: 'Remove',
              icon: const Icon(Icons.close),
              onPressed: () {
                removeEventFile(event, strOf(f['id']));
                onChanged();
              },
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('event-attach'),
            onPressed: _attach,
            icon: const Icon(Icons.attach_file),
            label: const Text('Attach a file'),
          ),
        ),
      ],
    );
  }
}

IconData _iconFor(String type) {
  if (type.startsWith('image/')) return Icons.image_outlined;
  if (type == 'application/pdf') return Icons.picture_as_pdf_outlined;
  if (type.startsWith('audio/')) return Icons.audiotrack_outlined;
  if (type.startsWith('video/')) return Icons.movie_outlined;
  return Icons.insert_drive_file_outlined;
}

/// Opens an attached file in the share sheet (Quick Look, Save to Files, other apps).
Future<void> openEventFile(Map f) async {
  try {
    final dir = await getTemporaryDirectory();
    final safe = strOf(f['name']).replaceAll(RegExp(r'[/\\:]'), '_');
    final file = File('${dir.path}/${safe.isEmpty ? 'file' : safe}');
    await file.writeAsBytes(eventFileBytes(f));
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path, mimeType: strOf(f['type']))]));
  } catch (e) {
    showMessage('Could not open the file: $e', error: true);
  }
}
