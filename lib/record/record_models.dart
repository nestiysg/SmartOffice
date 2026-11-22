import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:archive/archive_io.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'record_engine.dart';

/// Nestiy Record's speech models: downloaded once (about 150 MB), then everything runs on
/// the phone. They are open models published with sherpa-onnx (Apache 2.0 / MIT).
/// Why the download stopped, with the detail to show.
class RecordDownloadError implements Exception {
  RecordDownloadError(this.detail);
  final String detail;
  @override
  String toString() => detail;
}

class RecordModels {
  RecordModels._();

  static const _base = 'https://github.com/k2-fsa/sherpa-onnx/releases/download';
  static const _vad = '$_base/asr-models/silero_vad.onnx';
  static const _speaker = '$_base/speaker-recongition-models/nemo_en_titanet_small.onnx';
  static const _speech = '$_base/asr-models/sherpa-onnx-moonshine-tiny-en-int8.tar.bz2';
  static const _speechFiles = ['preprocess.onnx', 'encode.int8.onnx', 'uncached_decode.int8.onnx', 'cached_decode.int8.onnx', 'tokens.txt'];

  /// About how much is downloaded the first time.
  static const downloadMb = 150;

  /// Kept with the app's caches (not backed up); downloaded again if iOS clears them.
  static Future<Directory> folder() async => Directory('${(await getApplicationCacheDirectory()).path}/nestiy-record');

  static Future<RecordModelFiles?> ready() async {
    final dir = await folder();
    return File('${dir.path}/.ready').existsSync() ? RecordModelFiles(dir.path) : null;
  }

  /// Downloads what is missing; [onProgress] gets 0…1.
  static Future<RecordModelFiles> download({required void Function(double progress, String step) onProgress}) async {
    final dir = await folder();
    await dir.create(recursive: true);
    final files = RecordModelFiles(dir.path);
    final client = http.Client();
    try {
      // the share of the progress bar each part gets (by size)
      if (!File(files.vad).existsSync()) await _get(client, _vad, files.vad, (p) => onProgress(p * 0.01, 'Voice detection'));
      if (!File(files.speaker).existsSync()) await _get(client, _speaker, files.speaker, (p) => onProgress(0.01 + p * 0.26, 'Voice matching'));
      if (!_speechFiles.every((f) => File('${dir.path}/$f').existsSync())) {
        final archive = '${dir.path}/speech.tar.bz2';
        await _get(client, _speech, archive, (p) => onProgress(0.27 + p * 0.63, 'Speech to text'));
        onProgress(0.9, 'Unpacking');
        try {
          await _unpackInBackground(archive, dir.path);
        } catch (e) {
          // a broken archive: download it again next time
          if (File(archive).existsSync()) File(archive).deleteSync();
          throw RecordDownloadError('unpacking: $e');
        }
      }
      await File('${dir.path}/.ready').writeAsString('1');
      onProgress(1, 'Ready');
      return files;
    } finally {
      client.close();
    }
  }

  /// The exact size of each download, to know it arrived whole.
  static const _sizes = {_vad: 643854, _speaker: 40257283, _speech: 107600538};

  /// Downloads [url] to [path], picking up where it stopped when the connection drops
  /// (a few tries), and checks the size.
  static Future<void> _get(http.Client client, String url, String path, void Function(double) onProgress) async {
    final total = _sizes[url] ?? 0;
    final part = File('$path.part');
    Object? lastError;
    for (var attempt = 0; attempt < 5; attempt++) {
      if (attempt > 0) await Future<void>.delayed(Duration(seconds: 2 * attempt));
      var got = part.existsSync() ? part.lengthSync() : 0;
      if (total > 0 && got > total) {
        part.deleteSync();
        got = 0;
      }
      if (total > 0 && got == total) break;
      try {
        final req = http.Request('GET', Uri.parse(url))
          ..headers['Accept-Encoding'] = 'identity'
          ..headers['User-Agent'] = 'MyOffice-NestiyRecord';
        if (got > 0) req.headers['Range'] = 'bytes=$got-';
        final res = await client.send(req).timeout(const Duration(seconds: 45));
        if (res.statusCode == 200 && got > 0) {
          got = 0; // the server sent the whole file again
        } else if (res.statusCode != 200 && res.statusCode != 206) {
          await res.stream.drain<void>();
          throw HttpException('the server answered ${res.statusCode}');
        }
        final sink = part.openWrite(mode: got > 0 ? FileMode.append : FileMode.write);
        try {
          await for (final chunk in res.stream.timeout(const Duration(seconds: 45))) {
            sink.add(chunk);
            got += chunk.length;
            if (total > 0) onProgress(math.min(1, got / total));
          }
        } finally {
          await sink.close();
        }
        if (total == 0 || got == total) break;
        lastError = 'only $got of $total bytes arrived';
      } catch (e) {
        lastError = e;
      }
    }
    final size = part.existsSync() ? part.lengthSync() : 0;
    if (total > 0 && size != total) throw RecordDownloadError('${url.split('/').last}: $lastError');
    await part.rename(path);
  }

  /// Unpacks in a background isolate. Only the two paths are sent to it: a closure would
  /// also carry what's around it (the screen), which can't go to another isolate.
  static Future<void> _unpackInBackground(String archive, String dir) async {
    final done = ReceivePort();
    final errors = ReceivePort();
    try {
      await Isolate.spawn(_unpackMain, (done.sendPort, archive, dir), onError: errors.sendPort);
      final result = await Future.any([done.first, errors.first.then((e) => 'error: ${e is List && e.isNotEmpty ? e.first : e}')]);
      if (result != 'ok') throw RecordDownloadError('$result');
    } finally {
      done.close();
      errors.close();
    }
  }

  static Future<void> _unpack(String archive, String dir) async {
    final tar = '$dir/speech.tar';
    final input = InputFileStream(archive);
    final output = OutputFileStream(tar);
    BZip2Decoder().decodeStream(input, output);
    await input.close();
    await output.close();
    final tmp = Directory('$dir/unpack');
    await extractFileToDisk(tar, tmp.path);
    for (final f in tmp.listSync(recursive: true).whereType<File>()) {
      final name = f.uri.pathSegments.last;
      if (_speechFiles.contains(name)) f.renameSync('$dir/$name');
    }
    tmp.deleteSync(recursive: true);
    File(tar).deleteSync();
    File(archive).deleteSync();
  }

  /// Frees the space; the next recording downloads them again.
  static Future<void> remove() async {
    final dir = await folder();
    if (dir.existsSync()) await dir.delete(recursive: true);
  }
}

/// The background isolate that unpacks the speech model (top-level, so nothing else is sent).
Future<void> _unpackMain((SendPort, String, String) args) async {
  final (reply, archive, dir) = args;
  try {
    await RecordModels._unpack(archive, dir);
    reply.send('ok');
  } catch (e) {
    reply.send('error: $e');
  }
}
