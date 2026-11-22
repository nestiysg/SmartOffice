import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'record_engine.dart';

/// Nestiy Record's speech models: downloaded once (about 150 MB), then everything runs on
/// the phone. They are open models published with sherpa-onnx (Apache 2.0 / MIT).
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
        await Isolate.run(() => _unpack(archive, dir.path));
      }
      await File('${dir.path}/.ready').writeAsString('1');
      onProgress(1, 'Ready');
      return files;
    } finally {
      client.close();
    }
  }

  static Future<void> _get(http.Client client, String url, String path, void Function(double) onProgress) async {
    final res = await client.send(http.Request('GET', Uri.parse(url)));
    if (res.statusCode != 200) throw HttpException('Download failed (${res.statusCode})', uri: Uri.parse(url));
    final total = res.contentLength ?? 0;
    final part = File('$path.part');
    final sink = part.openWrite();
    var got = 0;
    try {
      await for (final chunk in res.stream) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) onProgress(got / total);
      }
    } finally {
      await sink.close();
    }
    if (total > 0 && got != total) {
      await part.delete();
      throw const HttpException('The download was cut off. Please try again.');
    }
    await part.rename(path);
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
