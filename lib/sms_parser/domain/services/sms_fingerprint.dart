import 'dart:convert';
import 'dart:typed_data';

/// Deterministic pure-Dart SHA-256 and canonical fingerprint utilities for
/// SMS deduplication and learned template identification without external
/// networking/crypto dependencies.
class SmsFingerprint {
  SmsFingerprint._();

  static const List<int> _k = <int>[
    0x428a2f98,
    0x71374491,
    0xb5c0fbcf,
    0xe9b5dba5,
    0x3956c25b,
    0x59f111f1,
    0x923f82a4,
    0xab1c5ed5,
    0xd807aa98,
    0x12835b01,
    0x243185be,
    0x550c7dc3,
    0x72be5d74,
    0x80deb1fe,
    0x9bdc06a7,
    0xc19bf174,
    0xe49b69c1,
    0xefbe4786,
    0x0fc19dc6,
    0x240ca1cc,
    0x2de92c6f,
    0x4a7484aa,
    0x5cb0a9dc,
    0x76f988da,
    0x983e5152,
    0xa831c66d,
    0xb00327c8,
    0xbf597fc7,
    0xc6e00bf3,
    0xd5a79147,
    0x06ca6351,
    0x14292967,
    0x27b70a85,
    0x2e1b2138,
    0x4d2c6dfc,
    0x53380d13,
    0x650a7354,
    0x766a0abb,
    0x81c2c92e,
    0x92722c85,
    0xa2bfe8a1,
    0xa81a664b,
    0xc24b8b70,
    0xc76c51a3,
    0xd192e819,
    0xd6990624,
    0xf40e3585,
    0x106aa070,
    0x19a4c116,
    0x1e376c08,
    0x2748774c,
    0x34b0bcb5,
    0x391c0cb3,
    0x4ed8aa4a,
    0x5b9cca4f,
    0x682e6ff3,
    0x748f82ee,
    0x78a5636f,
    0x84c87814,
    0x8cc70208,
    0x90befffa,
    0xa4506ceb,
    0xbef9a3f7,
    0xc67178f2,
  ];

  static const List<int> _hInit = <int>[
    0x6a09e667,
    0xbb67ae85,
    0x3c6ef372,
    0xa54ff53a,
    0x510e527f,
    0x9b05688c,
    0x1f83d9ab,
    0x5be0cd19,
  ];

  /// Computes a stable SHA-256 content fingerprint across
  /// [normalizedSender] and [normalizedSingleLineBody], intentionally excluding
  /// volatile notification delivery timestamps and keys.
  ///
  /// Preserves the canonical `'deferred|...'` prefix so previously stored
  /// learned-template positive-example hashes remain valid.
  static String messageContentFingerprint({
    required String normalizedSender,
    required String normalizedSingleLineBody,
  }) {
    final String canonical =
        'deferred|${normalizedSender.trim().toUpperCase()}|'
        '${normalizedSingleLineBody.trim()}';
    return sha256Hex(canonical);
  }

  /// Computes a stable SHA-256 fingerprint for a structural learned template.
  static String templateFingerprint({
    required String bankFormat,
    required String structuralPreview,
  }) {
    final String canonical =
        'template|${bankFormat.trim()}|${structuralPreview.trim()}';
    return sha256Hex(canonical);
  }

  /// Computes a lower-case 64-character SHA-256 hex digest of UTF-8 [input].
  static String sha256Hex(String input) {
    final Uint8List bytes = Uint8List.fromList(utf8.encode(input));
    final int bitLength = bytes.length * 8;

    final int paddedLength = ((bytes.length + 9 + 63) ~/ 64) * 64;
    final Uint8List padded = Uint8List(paddedLength);
    padded.setRange(0, bytes.length, bytes);
    padded[bytes.length] = 0x80;

    final ByteData view = ByteData.view(padded.buffer);
    // Write 64-bit big-endian bit length safely across both web/VM.
    final int highBits = bitLength ~/ 0x100000000;
    final int lowBits = bitLength & 0xffffffff;
    view.setUint32(paddedLength - 8, highBits, Endian.big);
    view.setUint32(paddedLength - 4, lowBits, Endian.big);

    final List<int> h = List<int>.of(_hInit);
    final List<int> w = List<int>.filled(64, 0);

    for (int offset = 0; offset < paddedLength; offset += 64) {
      for (int i = 0; i < 16; i++) {
        w[i] = view.getUint32(offset + i * 4, Endian.big);
      }
      for (int i = 16; i < 64; i++) {
        final int s0 =
            _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final int s1 =
            _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      int a = h[0];
      int b = h[1];
      int c = h[2];
      int d = h[3];
      int e = h[4];
      int f = h[5];
      int g = h[6];
      int hh = h[7];

      for (int i = 0; i < 64; i++) {
        final int s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
        final int ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final int temp1 = (hh + s1 + ch + _k[i] + w[i]) & 0xffffffff;
        final int s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
        final int maj = (a & b) ^ (a & c) ^ (b & c);
        final int temp2 = (s0 + maj) & 0xffffffff;

        hh = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h[0] = (h[0] + a) & 0xffffffff;
      h[1] = (h[1] + b) & 0xffffffff;
      h[2] = (h[2] + c) & 0xffffffff;
      h[3] = (h[3] + d) & 0xffffffff;
      h[4] = (h[4] + e) & 0xffffffff;
      h[5] = (h[5] + f) & 0xffffffff;
      h[6] = (h[6] + g) & 0xffffffff;
      h[7] = (h[7] + hh) & 0xffffffff;
    }

    final StringBuffer buffer = StringBuffer();
    for (final int word in h) {
      buffer.write(word.toRadixString(16).padLeft(8, '0'));
    }
    return buffer.toString();
  }

  static int _rotr(int value, int bits) {
    return ((value >>> bits) | (value << (32 - bits))) & 0xffffffff;
  }
}
