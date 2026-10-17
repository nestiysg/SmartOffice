import 'dart:io';
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../office/office_doc.dart';
import '../../office/page_layout.dart';
import '../../office/page_painter.dart';
import '../../office/photo_cache.dart';
import '../../widgets/dialogs.dart';

const double _exportScale = 2; // like the website: pages are rendered at 2x for a crisp PDF

/// Renders an item's pages to an A4 PDF file.
Future<File> buildPdf(Map<String, dynamic> item) async {
  final pages = itemPages(item);
  await PhotoCache.instance.loadAll(pages);
  final kind = strOf(item['kind']);
  final doc = pw.Document(title: strOf(item['name']), creator: 'Nestiy Smart Office');
  for (final page in pages) {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.scale(_exportScale);
    paintPage(canvas, kind, page, PhotoCache.instance.images, forExport: true);
    final image = await recorder.endRecording().toImage((kPageW * _exportScale).round(), (kPageH * _exportScale).round());
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final mem = pw.MemoryImage(png!.buffer.asUint8List());
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(mem, fit: pw.BoxFit.fill),
      ),
    );
  }
  final dir = await getTemporaryDirectory();
  final safe = strOf(item['name']).replaceAll(RegExp(r'[^\w\- ]+'), '').trim().replaceAll(RegExp(r'\s+'), '-');
  final file = File('${dir.path}/${safe.isEmpty ? 'smart-office' : safe}.pdf');
  await file.writeAsBytes(await doc.save());
  return file;
}

Future<void> sharePdf(Map<String, dynamic> item) async {
  try {
    final file = await BusyOverlay.run(() => buildPdf(item), label: 'Making PDF…');
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        subject: strOf(item['name']),
      ),
    );
  } catch (e) {
    showMessage('Could not make the PDF: $e', error: true);
  }
}
