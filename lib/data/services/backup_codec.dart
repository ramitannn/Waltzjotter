import 'dart:convert';
import 'dart:io' show GZipCodec;
import 'dart:typed_data';

/// The `.wjbackup` file: named files packed one after another, gzipped.
///
/// ```
/// 'WJBK', u32 version, u32 file count, then per file:
///   u32 name length, UTF-8 name, u32 data length, data
/// ```
/// Little-endian. Names are relative paths such as `pages/<id>.wjp`.
///
/// shortcut: built whole in memory; stream it if libraries grow past a
/// few hundred MB.
abstract final class BackupCodec {
  static const int version = 1;
  static const List<int> _magic = [0x57, 0x4A, 0x42, 0x4B]; // WJBK

  static Uint8List encode(Map<String, List<int>> files) {
    final out = BytesBuilder(copy: false);
    final word = ByteData(4);
    void u32(int v) {
      word.setUint32(0, v, Endian.little);
      out.add(Uint8List.fromList(word.buffer.asUint8List()));
    }

    out.add(_magic);
    u32(version);
    u32(files.length);
    for (final MapEntry(key: name, value: data) in files.entries) {
      final n = utf8.encode(name);
      u32(n.length);
      out.add(n);
      u32(data.length);
      out.add(data);
    }
    return Uint8List.fromList(GZipCodec().encode(out.takeBytes()));
  }

  /// Throws [FormatException] for anything that is not a valid backup.
  static Map<String, Uint8List> decode(Uint8List input) {
    final List<int> raw;
    try {
      raw = GZipCodec().decode(input);
    } on Object {
      throw const FormatException('Not a Waltzjotter backup');
    }
    final bytes = Uint8List.fromList(raw);
    final d = ByteData.sublistView(bytes);
    var at = 0;
    int u32() {
      if (at + 4 > bytes.length) throw const FormatException('Truncated');
      final v = d.getUint32(at, Endian.little);
      at += 4;
      return v;
    }

    Uint8List take(int n) {
      if (at + n > bytes.length) throw const FormatException('Truncated');
      return Uint8List.sublistView(bytes, at, at += n);
    }

    final magic = take(4);
    for (var i = 0; i < 4; i++) {
      if (magic[i] != _magic[i]) {
        throw const FormatException('Not a Waltzjotter backup');
      }
    }
    final v = u32();
    if (v != version) throw FormatException('Unsupported backup version $v');
    final count = u32();
    return {
      for (var i = 0; i < count; i++) utf8.decode(take(u32())): take(u32()),
    };
  }
}
