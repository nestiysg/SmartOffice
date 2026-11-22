import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:record/record.dart';

import 'flac_encoder.dart';
import 'record_engine.dart';

/// Records from the microphone and listens in a background isolate (so the screen stays
/// smooth). [phrases] gets each phrase as it is finished.
class RecordListener {
  /// With [audioPath], the meeting is also kept there as raw 16 kHz 16-bit audio (paused
  /// parts left out), to send to the website's AI for an accurate transcript.
  RecordListener(this.files, {this.audioPath});
  final RecordModelFiles files;
  final String? audioPath;
  IOSink? _audio;
  int audioBytes = 0;

  final _recorder = AudioRecorder();
  final _phrases = StreamController<HeardPhrase>.broadcast();
  Stream<HeardPhrase> get phrases => _phrases.stream;

  Isolate? _isolate;
  SendPort? _toEngine;
  ReceivePort? _fromEngine;
  StreamSubscription<Uint8List>? _mic;
  Completer<void>? _finished;
  bool paused = false;

  Future<bool> hasPermission() => _recorder.hasPermission();

  /// Loads the models and starts the microphone. Throws if either fails.
  Future<void> start() async {
    final ready = Completer<SendPort>();
    final port = ReceivePort();
    _fromEngine = port;
    port.listen((m) {
      if (m is SendPort) {
        ready.complete(m);
      } else if (m is Map && m['error'] != null) {
        if (!ready.isCompleted) ready.completeError(StateError('${m['error']}'));
        _phrases.addError(StateError('${m['error']}'));
      } else if (m is Map && m['voice'] != null) {
        _phrases.add(
          HeardPhrase(voice: m['voice'] as int, text: m['text'] as String, start: m['start'] as double, end: m['end'] as double, newVoice: m['new'] as bool),
        );
      } else if (m == 'finished') {
        _finished?.complete();
      }
    });
    _isolate = await Isolate.spawn(_engineMain, (port.sendPort, files.dir));
    _toEngine = await ready.future;
    final stream = await _recorder.startStream(
      const RecordConfig(encoder: AudioEncoder.pcm16bits, sampleRate: kRecordSampleRate, numChannels: 1, noiseSuppress: true, autoGain: true),
    );
    final path = audioPath;
    if (path != null) _audio = File(path).openWrite();
    _mic = stream.listen((bytes) {
      if (paused) return;
      _toEngine?.send(TransferableTypedData.fromList([bytes]));
      _audio?.add(bytes);
      audioBytes += bytes.length;
    });
  }

  Future<void> pause() async {
    paused = true;
    await _recorder.pause();
  }

  Future<void> resume() async {
    paused = false;
    await _recorder.resume();
  }

  /// Stops the microphone and waits for the last phrase.
  Future<void> stop() async {
    await _mic?.cancel();
    _mic = null;
    await _recorder.stop();
    await _audio?.close();
    _audio = null;
    final f = _finished = Completer<void>();
    _toEngine?.send('finish');
    await f.future.timeout(const Duration(seconds: 30), onTimeout: () {});
    await dispose();
  }

  Future<void> dispose() async {
    await _mic?.cancel();
    _mic = null;
    await _audio?.close();
    _audio = null;
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _fromEngine?.close();
    await _recorder.dispose();
    await _phrases.close();
  }
}

/// The background isolate: 16-bit audio in, phrases out.
Future<void> _engineMain((SendPort, String) args) async {
  final (out, dir) = args;
  final RecordEngine engine;
  try {
    initRecordBindings();
    engine = RecordEngine(RecordModelFiles(dir));
  } catch (e) {
    out.send({'error': 'Nestiy Record could not start: $e'});
    return;
  }
  final inbox = ReceivePort();
  out.send(inbox.sendPort);
  void send(List<HeardPhrase> ps) {
    for (final p in ps) {
      out.send({'voice': p.voice, 'text': p.text, 'start': p.start, 'end': p.end, 'new': p.newVoice});
    }
  }

  await for (final m in inbox) {
    if (m is TransferableTypedData) {
      send(engine.accept(pcm16ToFloat(m.materialize().asUint8List())));
    } else if (m == 'finish') {
      send(engine.finish());
      engine.free();
      out.send('finished');
      inbox.close();
    }
  }
}

/// 16-bit little-endian samples to -1…1.
Float32List pcm16ToFloat(Uint8List bytes) {
  final n = bytes.length ~/ 2;
  final data = ByteData.sublistView(bytes);
  final out = Float32List(n);
  for (var i = 0; i < n; i++) {
    out[i] = data.getInt16(i * 2, Endian.little) / 32768.0;
  }
  return out;
}

/// Makes a FLAC file of the raw recording at [pcmPath] in a background isolate (only the
/// paths are sent to it). 16 kHz; long meetings (over about 40 MB) at 8 kHz to keep the
/// upload small. Returns the file and its sample rate.
Future<({String path, int sampleRate, int seconds})> encodeRecording(String pcmPath, String flacPath) async {
  final done = ReceivePort();
  final errors = ReceivePort();
  try {
    await Isolate.spawn(_encodeMain, (done.sendPort, pcmPath, flacPath), onError: errors.sendPort);
    final r = await Future.any([done.first, errors.first.then((e) => 'error: ${e is List && e.isNotEmpty ? e.first : e}')]);
    if (r is! List) throw StateError('$r');
    return (path: flacPath, sampleRate: r[0] as int, seconds: r[1] as int);
  } finally {
    done.close();
    errors.close();
  }
}

Future<void> _encodeMain((SendPort, String, String) args) async {
  final (reply, pcmPath, flacPath) = args;
  try {
    final raw = await File(pcmPath).readAsBytes();
    var pcm = Int16List.sublistView(raw, 0, raw.length & ~1);
    final seconds = pcm.length ~/ kRecordSampleRate;
    var rate = kRecordSampleRate;
    // about 0.6 of raw at 16 kHz: over ~40 MB, halve the rate
    if (raw.length * 0.62 > 40 * 1024 * 1024) {
      pcm = halveRate(pcm);
      rate = kRecordSampleRate ~/ 2;
    }
    await File(flacPath).writeAsBytes(encodeFlac(pcm, sampleRate: rate));
    reply.send([rate, seconds]);
  } catch (e) {
    reply.send('error: $e');
  }
}
