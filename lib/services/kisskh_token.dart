import 'dart:typed_data';

/// Pure-Dart KissKH `kkey` token generator (ported from `kisskh.is/common.js`).
/// Generates the AES-128-CBC encrypted `kkey` query parameter required by
/// `api/DramaList/Episode/{id}.png?kkey=...` and `api/Sub/{id}?kkey=...`
/// without requiring a JavaScript runtime or headless browser.
class KissKhToken {
  KissKhToken._();

  static const String videoUid = '62f176f3bb1b5b8e70e39932ad34a0c7';
  static const String subtitleUid = 'VgV52sWhwvBSf8BsM3BRY9weWiiCbtGp';
  static const String _appVer = '2.8.10';
  static const int _platformVer = 4830201;
  static const String _magic = 'mg3c3b04ba';
  static const String _tag = 'kisskh';

  static const List<int> _roundKey = [
    0x4f6bdaa3,
    -0x61d07350,
    0x7f5e722d,
    -0x61210cec,
    0x536620a8,
    -0x32b653e8,
    -0x4de821cb,
    0x2cc92d21,
    -0x73412227,
    0x41f771c1,
    -0xc1f500c,
    -0x20d67d2b,
    0x2dadde47,
    0x6c5aaf86,
    -0x6045ff8e,
    0x409382a7,
    -0x6417db2,
    -0x6a1bd238,
    0xa5e2dba,
    0x4acdaf1d,
    0x54c72698,
    -0x3edcf4b0,
    -0x3482d916,
    -0x7e4f7609,
    -0x6c9fb16c,
    0x524345c4,
    -0x66c19cd2,
    0x188eead9,
    -0x351884c7,
    -0x675bc103,
    0x19a5dd3,
    0x1914b70a,
    -0x4fb1e313,
    0x28ea2210,
    0x29707fc3,
    0x3064c8c9,
    -0x17593e17,
    -0x3fb31c07,
    -0x16c363c6,
    -0x26a7ab0d,
    -0x4b793324,
    0x74ca2f25,
    -0x62094ce1,
    0x44aee7ec,
  ];

  static const List<int> _iv = [
    0x1504af3,
    0x56e619cf,
    0x2e42bba6,
    -0x73c08f07,
  ];

  static final _tables = _buildAesTables();

  static ({
    Uint32List t0,
    Uint32List t1,
    Uint32List t2,
    Uint32List t3,
    Uint8List sbox,
  }) _buildAesTables() {
    final d = List<int>.generate(256, (i) => i < 128 ? i << 1 : (i << 1) ^ 0x11b);
    final sbox = Uint8List(256);
    final t0 = Uint32List(256);
    final t1 = Uint32List(256);
    final t2 = Uint32List(256);
    final t3 = Uint32List(256);

    var p = 0;
    var q = 0;
    for (var i = 0; i < 256; i++) {
      var x = q ^ (q << 1) ^ (q << 2) ^ (q << 3) ^ (q << 4);
      x = ((x & 0xffffffff) >> 8) ^ (0xff & x) ^ 0x63;
      sbox[p] = x;

      final p2 = d[p];
      final p4 = d[p2];
      final p8 = d[p4];
      final t = (0x101 * d[x]) ^ (0x1010100 * x);
      t0[p] = ((t << 24) | ((t & 0xffffffff) >> 8)) & 0xffffffff;
      t1[p] = ((t << 16) | ((t & 0xffffffff) >> 16)) & 0xffffffff;
      t2[p] = ((t << 8) | ((t & 0xffffffff) >> 24)) & 0xffffffff;
      t3[p] = t & 0xffffffff;

      if (p != 0) {
        p = p2 ^ d[d[d[p8 ^ p2]]];
        q ^= d[d[q]];
      } else {
        p = q = 1;
      }
    }
    return (t0: t0, t1: t1, t2: t2, t3: t3, sbox: sbox);
  }

  static int _jsHashCode(String input) {
    var h = 0;
    for (var i = 0; i < input.length; i++) {
      h = ((h << 5).toSigned(32) - h) + input.codeUnitAt(i);
    }
    return h;
  }

  static String _trunc48(String? value) {
    if (value == null || value.isEmpty) return '';
    return value.length <= 48 ? value : value.substring(0, 48);
  }

  /// Generates the uppercase hex `kkey` token for [episodeId].
  static String generate(int episodeId, {String uid = videoUid}) {
    final parts = <String>[
      '',
      '$episodeId',
      '',
      _magic,
      _appVer,
      uid,
      '$_platformVer',
      _trunc48(_tag),
      _trunc48(_tag.toLowerCase()),
      _trunc48(_tag),
      _tag,
      _tag,
      _tag,
      '00',
      '',
    ];
    final hash = _jsHashCode(parts.join('|'));
    parts.insert(1, '$hash');
    final joined = parts.join('|');

    // PKCS7 padding to 16-byte blocks.
    final padLen = 16 - (joined.length % 16);
    final totalBytes = joined.length + padLen;
    final words = Uint32List(totalBytes >> 2);
    for (var i = 0; i < joined.length; i++) {
      words[i >> 2] |= (0xff & joined.codeUnitAt(i)) << (24 - (i % 4) * 8);
    }
    for (var i = joined.length; i < totalBytes; i++) {
      words[i >> 2] |= padLen << (24 - (i % 4) * 8);
    }

    // AES-128-CBC encryption using fixed round keys & IV.
    final t0 = _tables.t0;
    final t1 = _tables.t1;
    final t2 = _tables.t2;
    final t3 = _tables.t3;
    final sbox = _tables.sbox;

    for (var offset = 0; offset < words.length; offset += 4) {
      if (offset == 0) {
        for (var j = 0; j < 4; j++) {
          words[j] = (words[j] ^ (_iv[j] & 0xffffffff)) & 0xffffffff;
        }
      } else {
        for (var j = 0; j < 4; j++) {
          words[offset + j] =
              (words[offset + j] ^ words[offset - 4 + j]) & 0xffffffff;
        }
      }

      var s0 = (words[offset] ^ _roundKey[0]) & 0xffffffff;
      var s1 = (words[offset + 1] ^ _roundKey[1]) & 0xffffffff;
      var s2 = (words[offset + 2] ^ _roundKey[2]) & 0xffffffff;
      var s3 = (words[offset + 3] ^ _roundKey[3]) & 0xffffffff;

      var kIdx = 4;
      for (var round = 1; round < 10; round++) {
        final n0 = (t0[s0 >> 24] ^
                t1[(s1 >> 16) & 0xff] ^
                t2[(s2 >> 8) & 0xff] ^
                t3[s3 & 0xff] ^
                _roundKey[kIdx++]) &
            0xffffffff;
        final n1 = (t0[s1 >> 24] ^
                t1[(s2 >> 16) & 0xff] ^
                t2[(s3 >> 8) & 0xff] ^
                t3[s0 & 0xff] ^
                _roundKey[kIdx++]) &
            0xffffffff;
        final n2 = (t0[s2 >> 24] ^
                t1[(s3 >> 16) & 0xff] ^
                t2[(s0 >> 8) & 0xff] ^
                t3[s1 & 0xff] ^
                _roundKey[kIdx++]) &
            0xffffffff;
        final n3 = (t0[s3 >> 24] ^
                t1[(s0 >> 16) & 0xff] ^
                t2[(s1 >> 8) & 0xff] ^
                t3[s2 & 0xff] ^
                _roundKey[kIdx++]) &
            0xffffffff;
        s0 = n0;
        s1 = n1;
        s2 = n2;
        s3 = n3;
      }

      words[offset] = (((sbox[s0 >> 24] << 24) |
                  (sbox[(s1 >> 16) & 0xff] << 16) |
                  (sbox[(s2 >> 8) & 0xff] << 8) |
                  sbox[s3 & 0xff]) ^
              _roundKey[kIdx++]) &
          0xffffffff;
      words[offset + 1] = (((sbox[s1 >> 24] << 24) |
                  (sbox[(s2 >> 16) & 0xff] << 16) |
                  (sbox[(s3 >> 8) & 0xff] << 8) |
                  sbox[s0 & 0xff]) ^
              _roundKey[kIdx++]) &
          0xffffffff;
      words[offset + 2] = (((sbox[s2 >> 24] << 24) |
                  (sbox[(s3 >> 16) & 0xff] << 16) |
                  (sbox[(s0 >> 8) & 0xff] << 8) |
                  sbox[s1 & 0xff]) ^
              _roundKey[kIdx++]) &
          0xffffffff;
      words[offset + 3] = (((sbox[s3 >> 24] << 24) |
                  (sbox[(s0 >> 16) & 0xff] << 16) |
                  (sbox[(s1 >> 8) & 0xff] << 8) |
                  sbox[s2 & 0xff]) ^
              _roundKey[kIdx++]) &
          0xffffffff;
    }

    final sb = StringBuffer();
    for (var i = 0; i < totalBytes; i++) {
      final byte = (words[i >> 2] >> (24 - (i % 4) * 8)) & 0xff;
      sb.write(byte.toRadixString(16).padLeft(2, '0').toUpperCase());
    }
    return sb.toString();
  }
}
