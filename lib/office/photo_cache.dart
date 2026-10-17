import 'dart:convert';
import 'dart:ui' as ui;

import 'office_doc.dart';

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
      final codec = await ui.instantiateImageCodec(bytes);
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
    }
  }
}
