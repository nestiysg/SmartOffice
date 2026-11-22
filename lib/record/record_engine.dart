// Nestiy Record's listening, all on the phone (nothing is sent anywhere): speech is cut
// into phrases (Silero voice activity detection), each phrase is written down (Moonshine
// speech recognition) and its voice is matched with the voices heard before (TitaNet
// speaker embeddings). Pure Dart + sherpa-onnx, so it also runs in tests on a computer.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as so;

const int kRecordSampleRate = 16000;

/// The model files, inside the folder they were downloaded to.
class RecordModelFiles {
  const RecordModelFiles(this.dir);
  final String dir;

  String get vad => '$dir/silero_vad.onnx';
  String get speaker => '$dir/nemo_en_titanet_small.onnx';
  String get preprocessor => '$dir/preprocess.onnx';
  String get encoder => '$dir/encode.int8.onnx';
  String get uncachedDecoder => '$dir/uncached_decode.int8.onnx';
  String get cachedDecoder => '$dir/cached_decode.int8.onnx';
  String get tokens => '$dir/tokens.txt';
}

/// A phrase that was said: by which voice (1, 2, 3…), what was said, and when (seconds
/// from the start). [newVoice] is true the first time a voice is heard.
class HeardPhrase {
  HeardPhrase({required this.voice, required this.text, required this.start, required this.end, required this.newVoice});
  final int voice;
  final String text;
  final double start, end;
  final bool newVoice;
}

/// The voices heard so far, each kept as the average of its phrases' voice prints.
class VoiceBook {
  VoiceBook({this.threshold = 0.5});

  /// How alike two voice prints must be (cosine similarity) to be the same person.
  final double threshold;
  final _sums = <List<double>>[];
  final _counts = <int>[];

  int get length => _sums.length;

  /// The voice (1-based) [embedding] belongs to, and whether it is a new one.
  (int, bool) match(Float32List embedding) {
    final e = _unit(embedding);
    var best = -1;
    var bestScore = -2.0;
    for (var i = 0; i < _sums.length; i++) {
      final s = _cos(_unit(_sums[i]), e);
      if (s > bestScore) {
        bestScore = s;
        best = i;
      }
    }
    if (best >= 0 && bestScore >= threshold) {
      for (var k = 0; k < e.length; k++) {
        _sums[best][k] += e[k];
      }
      _counts[best]++;
      return (best + 1, false);
    }
    _sums.add(List<double>.of(e));
    _counts.add(1);
    return (_sums.length, true);
  }

  static List<double> _unit(List<double> v) {
    var n = 0.0;
    for (final x in v) {
      n += x * x;
    }
    n = math.sqrt(n);
    return n == 0 ? List<double>.of(v) : [for (final x in v) x / n];
  }

  static double _cos(List<double> a, List<double> b) {
    var s = 0.0;
    for (var i = 0; i < a.length && i < b.length; i++) {
      s += a[i] * b[i];
    }
    return s;
  }
}

/// Listens to 16 kHz mono audio and returns the phrases it heard. Call [initRecordBindings]
/// once in the isolate first.
class RecordEngine {
  RecordEngine(RecordModelFiles files, {int threads = 2, double voiceThreshold = 0.5}) : voices = VoiceBook(threshold: voiceThreshold) {
    _vad = so.VoiceActivityDetector(
      config: so.VadModelConfig(
        sileroVad: so.SileroVadModelConfig(model: files.vad, minSilenceDuration: 0.6, minSpeechDuration: 0.3, maxSpeechDuration: 20),
        sampleRate: kRecordSampleRate,
        numThreads: 1,
        debug: false,
      ),
      bufferSizeInSeconds: 60,
    );
    _asr = so.OfflineRecognizer(
      so.OfflineRecognizerConfig(
        model: so.OfflineModelConfig(
          moonshine: so.OfflineMoonshineModelConfig(
            preprocessor: files.preprocessor,
            encoder: files.encoder,
            uncachedDecoder: files.uncachedDecoder,
            cachedDecoder: files.cachedDecoder,
          ),
          tokens: files.tokens,
          numThreads: threads,
          debug: false,
        ),
      ),
    );
    _speaker = so.SpeakerEmbeddingExtractor(
      config: so.SpeakerEmbeddingExtractorConfig(model: files.speaker, numThreads: threads, debug: false),
    );
  }

  late final so.VoiceActivityDetector _vad;
  late final so.OfflineRecognizer _asr;
  late final so.SpeakerEmbeddingExtractor _speaker;
  final VoiceBook voices;
  final _window = <double>[];
  int _lastVoice = 0;

  /// Phrases shorter than this keep the voice before them (too short to tell voices apart).
  static const double minVoiceSeconds = 1.0;

  /// Feeds more audio (samples in -1…1); returns the phrases finished so far.
  List<HeardPhrase> accept(Float32List samples) {
    _window.addAll(samples);
    const w = 512; // the VAD's window
    while (_window.length >= w) {
      _vad.acceptWaveform(Float32List.fromList(_window.sublist(0, w)));
      _window.removeRange(0, w);
    }
    return _drain();
  }

  /// The last phrase, when listening stops.
  List<HeardPhrase> finish() {
    if (_window.isNotEmpty) {
      _vad.acceptWaveform(Float32List.fromList(_window));
      _window.clear();
    }
    _vad.flush();
    return _drain();
  }

  List<HeardPhrase> _drain() {
    final out = <HeardPhrase>[];
    while (!_vad.isEmpty()) {
      final seg = _vad.front();
      _vad.pop();
      final p = _phrase(seg.samples, seg.start / kRecordSampleRate);
      if (p != null) out.add(p);
    }
    return out;
  }

  HeardPhrase? _phrase(Float32List samples, double start) {
    final s = _asr.createStream();
    s.acceptWaveform(samples: samples, sampleRate: kRecordSampleRate);
    _asr.decode(s);
    final text = _asr.getResult(s).text.trim();
    s.free();
    if (text.isEmpty) return null;
    final seconds = samples.length / kRecordSampleRate;
    var voice = _lastVoice;
    var isNew = false;
    if (seconds >= minVoiceSeconds || _lastVoice == 0) {
      final es = _speaker.createStream();
      es.acceptWaveform(samples: samples, sampleRate: kRecordSampleRate);
      es.inputFinished();
      final emb = _speaker.isReady(es) ? _speaker.compute(es) : Float32List(0);
      es.free();
      if (emb.isNotEmpty) (voice, isNew) = voices.match(emb);
    }
    if (voice == 0) (voice, isNew) = (1, voices.length == 0);
    _lastVoice = voice;
    return HeardPhrase(voice: voice, text: text, start: start, end: start + seconds, newVoice: isNew);
  }

  void free() {
    _vad.free();
    _asr.free();
    _speaker.free();
  }
}

/// Loads sherpa-onnx in this isolate (once per isolate); [libraryDir] only for tests on a computer.
void initRecordBindings([String? libraryDir]) => so.initBindings(libraryDir);
