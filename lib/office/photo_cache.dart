import 'dart:convert';
import 'dart:ui' as ui;

import 'office_doc.dart';

/// Longest side photos are decoded at, in pixels.
const int kMaxPhotoPx = 1600;

/// Decoded photos (the website stores them inside the Office as data: URLs).
class PhotoCache {
  PhotoCache._();
  static final PhotoCache instance = PhotoCache._();

  final Map<String, ui.Image> _images = {};
  final Map<String, Future<ui.Image?>> _loading = {};

  Map<String, ui.Image> get images => _images;

  /// Decodes every photo on [pages] that isn't decoded yet.
  Future<void> loadAll(Iterable<Map<String, dynamic>> pages) async {
    final jobs = <Future<void>>[];
    for (final page in pages) {
      for (final o in pageObjects(page)) {
        if (o['type'] == 'image') jobs.add(load(o));
      }
    }
    await Future.wait(jobs);
  }

  Future<void> load(Map<String, dynamic> o) async {
    final id = strOf(o['id']);
    if (_images.containsKey(id)) return;
    final img = await _loading.putIfAbsent(id, () => _decode(strOf(o['src'])));
    _loading.remove(id);
    if (img != null) _images[id] = img;
  }

  void put(String id, ui.Image image) => _images[id] = image;

  static Future<ui.Image?> _decode(String src) async {
    final comma = src.indexOf(',');
    if (!src.startsWith('data:') || comma < 0) return null;
    try {
      final bytes = base64Decode(src.substring(comma + 1));
      // Decode big photos smaller: a page is at most ~800 units wide, and full-size
      // photos from the website can use hundreds of MB of memory on a phone.
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final desc = await ui.ImageDescriptor.encoded(buffer);
      final scale = desc.width > kMaxPhotoPx || desc.height > kMaxPhotoPx ? kMaxPhotoPx / (desc.width > desc.height ? desc.width : desc.height) : 1.0;
      final codec = await desc.instantiateCodec(
        targetWidth: (desc.width * scale).round(),
        targetHeight: (desc.height * scale).round(),
      );
      buffer.dispose();
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }
}
