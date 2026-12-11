import 'dart:convert';
import 'dart:typed_data';

import 'package:waltzjotter/domain/geometry/box.dart';
import 'package:waltzjotter/domain/models/canvas_object.dart';
import 'package:waltzjotter/domain/models/page_content.dart';
import 'package:waltzjotter/domain/models/stroke_brush.dart';

/// Binary format for one page's content: the blob stored per page.
///
/// Strokes are nearly all of a page's bytes, so they are packed binary;
/// other objects are JSON, so their fields can grow without a format bump.
/// Little-endian, and every record starts 8-byte aligned so stroke samples
/// copy straight into a [Float32List].
///
/// ```
/// header, 16 bytes: 'WJPG', u16 version, u16 flags (0), u32 object count,
///                   u32 reserved (0)
/// stroke, 48 bytes + 16 per sample:
///   u8 tag 1, u8 brush code, u8 flags (bit 0: has shade pressure), u8 0,
///   u32 colour (ARGB), f64 min width, f64 max width, f64 unit,
///   f64 shade pressure (0 when absent), u32 sample count, u32 0,
///   then per sample f32 x, y, pressure, time ms
/// other object: u8 tag 2, 3 zero bytes, u32 byte length, UTF-8 JSON,
///   zero-padded to a multiple of 8
/// ```
abstract final class PageCodec {
  /// Bump when the layout changes, and keep reading older versions.
  static const int version = 1;

  static const List<int> _magic = [0x57, 0x4A, 0x50, 0x47]; // WJPG
  static const int _headerSize = 16;
  static const int _strokeHeaderSize = 48;
  static const int _sampleSize = Stroke.stride * 4;
  static const int _tagStroke = 1;
  static const int _tagJson = 2;
  static const int _flagShade = 1;

  static Uint8List encode(PageContent page) {
    final objects = page.objects;
    final json = List<Uint8List?>.filled(objects.length, null);
    var size = _headerSize;
    for (var i = 0; i < objects.length; i++) {
      switch (objects[i]) {
        case final Stroke s:
          size += _strokeHeaderSize + s.length * _sampleSize;
        case final BoxedObject o:
          final bytes = utf8.encode(jsonEncode(_toJson(o)));
          json[i] = bytes;
          size += 8 + _pad8(bytes.length);
      }
    }

    final out = Uint8List(size);
    final w = ByteData.sublistView(out);
    out.setAll(0, _magic);
    w
      ..setUint16(4, version, Endian.little)
      ..setUint32(8, objects.length, Endian.little);
    var at = _headerSize;
    for (var i = 0; i < objects.length; i++) {
      switch (objects[i]) {
        case final Stroke s:
          final shade = s.shadePressure;
          w
            ..setUint8(at, _tagStroke)
            ..setUint8(at + 1, s.brush.code)
            ..setUint8(at + 2, shade == null ? 0 : _flagShade)
            ..setUint32(at + 4, s.color, Endian.little)
            ..setFloat64(at + 8, s.minWidth, Endian.little)
            ..setFloat64(at + 16, s.maxWidth, Endian.little)
            ..setFloat64(at + 24, s.unit, Endian.little)
            ..setFloat64(at + 32, shade ?? 0, Endian.little)
            ..setUint32(at + 40, s.length, Endian.little);
          at += _strokeHeaderSize;
          final samples = s.samples;
          if (Endian.host == Endian.little) {
            out.buffer.asFloat32List(at, samples.length).setAll(0, samples);
          } else {
            for (var k = 0; k < samples.length; k++) {
              w.setFloat32(at + k * 4, samples[k], Endian.little);
            }
          }
          at += samples.length * 4;
        case BoxedObject():
          final bytes = json[i]!;
          w
            ..setUint8(at, _tagJson)
            ..setUint32(at + 4, bytes.length, Endian.little);
          out.setAll(at + 8, bytes);
          at += 8 + _pad8(bytes.length);
      }
    }
    return out;
  }

  /// Throws [FormatException] for anything that is not a valid page.
  static PageContent decode(Uint8List input) {
    // Float32 views need an aligned offset; a blob from SQLite may not be.
    final bytes = input.offsetInBytes % 8 == 0
        ? input
        : Uint8List.fromList(input);
    final r = _Reader(bytes);

    r.need(_headerSize);
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) {
        throw const FormatException('Not a Waltzjotter page');
      }
    }
    final v = r.data.getUint16(4, Endian.little);
    if (v != version) {
      throw FormatException('Unsupported page version $v');
    }
    final count = r.data.getUint32(8, Endian.little);
    r.at = _headerSize;

    final objects = <CanvasObject>[];
    for (var n = 0; n < count; n++) {
      r.need(8);
      final tag = r.data.getUint8(r.at);
      switch (tag) {
        case _tagStroke:
          objects.add(_readStroke(r));
        case _tagJson:
          final length = r.data.getUint32(r.at + 4, Endian.little);
          r
            ..at += 8
            ..need(length);
          final text = utf8.decode(
            Uint8List.sublistView(bytes, r.at, r.at + length),
          );
          objects.add(_fromJson(jsonDecode(text)));
          r.at += _pad8(length);
        default:
          throw FormatException('Unknown object tag $tag', bytes, r.at);
      }
    }
    return PageContent(objects);
  }

  static Stroke _readStroke(_Reader r) {
    r.need(_strokeHeaderSize);
    final d = r.data;
    final at = r.at;
    final brushCode = d.getUint8(at + 1);
    final brush = StrokeBrush.fromCode(brushCode);
    if (brush == null) {
      throw FormatException('Unknown brush $brushCode', r.bytes, at);
    }
    final hasShade = (d.getUint8(at + 2) & _flagShade) != 0;
    final length = d.getUint32(at + 40, Endian.little);
    r
      ..at += _strokeHeaderSize
      ..need(length * _sampleSize);
    final floats = length * Stroke.stride;
    final Float32List samples;
    if (Endian.host == Endian.little) {
      samples = Float32List.fromList(
        r.bytes.buffer.asFloat32List(r.bytes.offsetInBytes + r.at, floats),
      );
    } else {
      samples = Float32List(floats);
      for (var k = 0; k < floats; k++) {
        samples[k] = d.getFloat32(r.at + k * 4, Endian.little);
      }
    }
    r.at += floats * 4;
    return Stroke.sealed(
      brush: brush,
      color: d.getUint32(at + 4, Endian.little),
      minWidth: d.getFloat64(at + 8, Endian.little),
      maxWidth: d.getFloat64(at + 16, Endian.little),
      unit: d.getFloat64(at + 24, Endian.little),
      shadePressure: hasShade ? d.getFloat64(at + 32, Endian.little) : null,
      samples: samples,
    );
  }

  static int _pad8(int n) => (n + 7) & ~7;

  static Map<String, Object?> _toJson(BoxedObject o) {
    final box = o.box;
    final frame = [box.x, box.y, box.width, box.height, box.rotation];
    return switch (o) {
      TextBlock() => {
        'type': 'text',
        'box': frame,
        'text': o.text,
        'color': o.color,
        'fontSize': o.fontSize,
      },
      StickyNote() => {
        'type': 'sticky',
        'box': frame,
        'text': o.text,
        'color': o.color,
      },
      ShapeObj() => {
        'type': 'shape',
        'box': frame,
        'kind': o.kind.name,
        'strokeColor': o.strokeColor,
        'strokeWidth': o.strokeWidth,
        if (o.fillColor != null) 'fillColor': o.fillColor,
      },
      ImageObj() => {'type': 'image', 'box': frame, 'imageId': o.imageId},
    };
  }

  static BoxedObject _fromJson(Object? json) {
    if (json is! Map<String, Object?>) {
      throw const FormatException('Object is not a JSON map');
    }
    final j = _Json(json);
    final box = j.box();
    final type = j.string('type');
    return switch (type) {
      'text' => TextBlock(
        box: box,
        text: j.string('text'),
        color: j.integer('color'),
        fontSize: j.number('fontSize'),
      ),
      'sticky' => StickyNote(
        box: box,
        text: j.string('text'),
        color: j.integer('color'),
      ),
      'shape' => ShapeObj(
        box: box,
        kind:
            ShapeKind.values.asNameMap()[j.string('kind')] ??
            (throw FormatException('Unknown shape ${json['kind']}')),
        strokeColor: j.integer('strokeColor'),
        strokeWidth: j.number('strokeWidth'),
        fillColor: json.containsKey('fillColor')
            ? j.integer('fillColor')
            : null,
      ),
      'image' => ImageObj(box: box, imageId: j.string('imageId')),
      _ => throw FormatException('Unknown object type $type'),
    };
  }
}

/// Read position over the page bytes, with bounds checks that report
/// truncation as a [FormatException].
class _Reader {
  _Reader(this.bytes) : data = ByteData.sublistView(bytes);

  final Uint8List bytes;
  final ByteData data;
  int at = 0;

  void need(int n) {
    if (at + n > bytes.length) {
      throw FormatException('Page data is truncated', bytes, at);
    }
  }
}

/// Typed field access that reports bad values as [FormatException].
extension type _Json(Map<String, Object?> map) {
  Object? _field(String key) {
    if (!map.containsKey(key)) throw FormatException('Missing "$key"');
    return map[key];
  }

  String string(String key) => switch (_field(key)) {
    final String s => s,
    final v => throw FormatException('"$key" is not a string: $v'),
  };

  double number(String key) => switch (_field(key)) {
    final num n => n.toDouble(),
    final v => throw FormatException('"$key" is not a number: $v'),
  };

  int integer(String key) => switch (_field(key)) {
    final int n => n,
    final v => throw FormatException('"$key" is not an integer: $v'),
  };

  Box box() {
    final v = _field('box');
    if (v is! List<Object?> || v.length != 5 || v.any((e) => e is! num)) {
      throw FormatException('"box" is not five numbers: $v');
    }
    double at(int i) => (v[i]! as num).toDouble();
    return Box(
      x: at(0),
      y: at(1),
      width: at(2),
      height: at(3),
      rotation: at(4),
    );
  }
}
