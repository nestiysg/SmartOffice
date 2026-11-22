// A small FLAC encoder (mono, 16-bit) in pure Dart, so Nestiy Record can send the meeting
// recording to the website's AI at about half the size of plain audio, without a native
// library. Fixed predictors (orders 0–4) with partitioned Rice coding; lossless.

import 'dart:typed_data';

class _Bits {
  final _out = BytesBuilder(copy: false);
  var _buf = Uint8List(1 << 16);
  var _len = 0; // bytes in _buf
  var _acc = 0; // pending bits
  var _n = 0; // number of pending bits

  void write(int value, int bits) {
    // write in pieces of at most 24 bits to keep _acc small
    while (bits > 24) {
      bits -= 24;
      write((value >> bits) & 0xFFFFFF, 24);
    }
    _acc = (_acc << bits) | (value & ((1 << bits) - 1));
    _n += bits;
    while (_n >= 8) {
      _n -= 8;
      _byte((_acc >> _n) & 0xFF);
    }
    _acc &= (1 << _n) - 1;
  }

  void unary(int zeros) {
    while (zeros >= 24) {
      write(0, 24);
      zeros -= 24;
    }
    write(1, zeros + 1);
  }

  void _byte(int b) {
    if (_len == _buf.length) {
      _out.add(_buf);
      _buf = Uint8List(1 << 16);
      _len = 0;
    }
    _buf[_len++] = b;
  }

  void alignByte() {
    if (_n > 0) write(0, 8 - _n);
  }

  Uint8List take() {
    alignByte();
    _out.add(Uint8List.sublistView(_buf, 0, _len));
    _buf = Uint8List(1 << 16);
    _len = 0;
    return _out.takeBytes();
  }
}

int _crc8(Uint8List d) {
  var c = 0;
  for (final b in d) {
    c ^= b;
    for (var i = 0; i < 8; i++) {
      c = (c & 0x80) != 0 ? ((c << 1) ^ 0x07) & 0xFF : (c << 1) & 0xFF;
    }
  }
  return c;
}

int _crc16(Uint8List d) {
  var c = 0;
  for (final b in d) {
    c ^= b << 8;
    for (var i = 0; i < 8; i++) {
      c = (c & 0x8000) != 0 ? ((c << 1) ^ 0x8005) & 0xFFFF : (c << 1) & 0xFFFF;
    }
  }
  return c;
}

const _sampleRateCodes = {8000: 4, 16000: 5, 22050: 6, 24000: 7, 32000: 8, 44100: 9, 48000: 10};

/// Encodes mono 16-bit [samples] at [sampleRate] (8000, 16000, … Hz) as a FLAC file.
Uint8List encodeFlac(Int16List samples, {int sampleRate = 16000, int blockSize = 4096}) {
  final rateCode = _sampleRateCodes[sampleRate];
  if (rateCode == null) throw ArgumentError('Unsupported sample rate $sampleRate');
  final out = BytesBuilder(copy: false);
  // "fLaC" + STREAMINFO (last metadata block)
  final info = _Bits()
    ..write(0x664C6143, 32)
    ..write(1, 1) // last block
    ..write(0, 7) // STREAMINFO
    ..write(34, 24)
    ..write(blockSize, 16)
    ..write(blockSize, 16)
    ..write(0, 24) // min frame size unknown
    ..write(0, 24) // max frame size unknown
    ..write(sampleRate, 20)
    ..write(0, 3) // channels - 1
    ..write(15, 5) // bits per sample - 1
    ..write(samples.length >> 32, 4)
    ..write(samples.length & 0xFFFFFFFF, 32);
  for (var i = 0; i < 4; i++) {
    info.write(0, 32); // MD5 unknown
  }
  out.add(info.take());
  var frame = 0;
  for (var start = 0; start < samples.length; start += blockSize, frame++) {
    final end = start + blockSize > samples.length ? samples.length : start + blockSize;
    out.add(_frame(Int32List.fromList(samples.sublist(start, end)), frame, rateCode, blockSize));
  }
  return out.takeBytes();
}

Uint8List _frame(Int32List x, int number, int rateCode, int fullBlock) {
  final n = x.length;
  final h = _Bits()
    ..write(0x3FFE, 14)
    ..write(0, 1)
    ..write(0, 1) // fixed block size
    ..write(n == fullBlock && fullBlock == 4096 ? 12 : 7, 4)
    ..write(rateCode, 4)
    ..write(0, 4) // mono
    ..write(4, 3) // 16 bits
    ..write(0, 1);
  // frame number, UTF-8 style
  if (number < 0x80) {
    h.write(number, 8);
  } else {
    final bytes = <int>[];
    var v = number;
    var lead = 0;
    while (true) {
      bytes.insert(0, 0x80 | (v & 0x3F));
      v >>= 6;
      lead++;
      if (v < (1 << (6 - lead))) break;
    }
    h.write(((0xFF00 >> (lead + 1)) & 0xFF) | v, 8);
    for (final b in bytes) {
      h.write(b, 8);
    }
  }
  if (!(n == fullBlock && fullBlock == 4096)) h.write(n - 1, 16);
  final header = h.take();
  final body = _Bits();
  for (final b in header) {
    body.write(b, 8);
  }
  body.write(_crc8(header), 8);
  _subframe(body, x);
  final data = body.take();
  final crc = _crc16(data);
  final all = Uint8List(data.length + 2)
    ..setAll(0, data)
    ..[data.length] = crc >> 8
    ..[data.length + 1] = crc & 0xFF;
  return all;
}

Int32List _residual(Int32List x, int order) {
  final n = x.length;
  final r = Int32List(n - order);
  for (var i = order; i < n; i++) {
    r[i - order] = switch (order) {
      0 => x[i],
      1 => x[i] - x[i - 1],
      2 => x[i] - 2 * x[i - 1] + x[i - 2],
      3 => x[i] - 3 * x[i - 1] + 3 * x[i - 2] - x[i - 3],
      _ => x[i] - 4 * x[i - 1] + 6 * x[i - 2] - 4 * x[i - 3] + x[i - 4],
    };
  }
  return r;
}

int _zig(int v) => v >= 0 ? v << 1 : ((-v) << 1) - 1;

/// The best Rice parameter for a partition and its cost in bits (escape when cheaper).
(int k, int bits) _bestRice(Int32List r, int from, int to) {
  if (to <= from) return (0, 4);
  var sum = 0;
  var maxAbs = 0;
  for (var i = from; i < to; i++) {
    final u = _zig(r[i]);
    sum += u;
    final a = r[i] < 0 ? -r[i] : r[i];
    if (a > maxAbs) maxAbs = a;
  }
  final count = to - from;
  var bestK = 0;
  var best = 1 << 62;
  for (var k = 0; k <= 14; k++) {
    // unary parts ~ sum >> k, plus k bits and the stop bit per sample
    final bits = 4 + (sum >> k) + count * (k + 1);
    if (bits < best) {
      best = bits;
      bestK = k;
    }
  }
  // escape: raw signed samples
  var raw = 1;
  while (raw < 31 && (maxAbs >= (1 << (raw - 1)))) {
    raw++;
  }
  final escape = 4 + 5 + raw * count;
  if (escape < best) return (15, escape);
  return (bestK, best);
}

void _subframe(_Bits b, Int32List x) {
  final n = x.length;
  // a silent or constant block
  if (x.every((v) => v == x[0])) {
    b
      ..write(0, 1)
      ..write(0, 6)
      ..write(0, 1)
      ..write(x[0] & 0xFFFF, 16);
    return;
  }
  var bestOrder = -1, bestBits = 1 << 62, bestP = 0;
  Int32List? bestRes;
  for (var order = 0; order <= 4 && order < n; order++) {
    final res = _residual(x, order);
    for (var p = 0; p <= 8; p++) {
      if (n % (1 << p) != 0 || (n >> p) <= order) break;
      var bits = order * 16 + 6;
      final part = n >> p;
      for (var i = 0; i < (1 << p); i++) {
        final from = i == 0 ? 0 : i * part - order;
        final to = (i + 1) * part - order;
        bits += _bestRice(res, from, to).$2;
      }
      if (bits < bestBits) {
        bestBits = bits;
        bestOrder = order;
        bestP = p;
        bestRes = res;
      }
    }
  }
  if (bestOrder < 0 || bestBits >= n * 16) {
    // verbatim
    b
      ..write(0, 1)
      ..write(1, 6)
      ..write(0, 1);
    for (final v in x) {
      b.write(v & 0xFFFF, 16);
    }
    return;
  }
  b
    ..write(0, 1)
    ..write(8 | bestOrder, 6)
    ..write(0, 1);
  for (var i = 0; i < bestOrder; i++) {
    b.write(x[i] & 0xFFFF, 16);
  }
  final res = bestRes!;
  b
    ..write(0, 2)
    ..write(bestP, 4);
  final part = n >> bestP;
  for (var i = 0; i < (1 << bestP); i++) {
    final from = i == 0 ? 0 : i * part - bestOrder;
    final to = (i + 1) * part - bestOrder;
    final (k, _) = _bestRice(res, from, to);
    b.write(k, 4);
    if (k == 15) {
      var maxAbs = 0;
      for (var j = from; j < to; j++) {
        final a = res[j] < 0 ? -res[j] : res[j];
        if (a > maxAbs) maxAbs = a;
      }
      var raw = 1;
      while (raw < 31 && (maxAbs >= (1 << (raw - 1)))) {
        raw++;
      }
      b.write(raw, 5);
      for (var j = from; j < to; j++) {
        b.write(res[j] & ((1 << raw) - 1), raw);
      }
    } else {
      for (var j = from; j < to; j++) {
        final u = _zig(res[j]);
        b.unary(u >> k);
        if (k > 0) b.write(u & ((1 << k) - 1), k);
      }
    }
  }
}

/// Halves the sample rate (16 kHz → 8 kHz) with a small low-pass filter, for a smaller upload.
Int16List halveRate(Int16List x) {
  final out = Int16List(x.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    final j = i * 2;
    final a = j > 0 ? x[j - 1] : x[j];
    final c = j + 1 < x.length ? x[j + 1] : x[j];
    out[i] = ((a + 2 * x[j] + c) >> 2).clamp(-32768, 32767);
  }
  return out;
}
