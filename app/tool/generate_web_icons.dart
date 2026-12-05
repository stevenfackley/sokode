// Generates the web favicon and PWA icons from code: a crate sitting on a
// target, on the app's teal. No artwork files, no image packages — the PNGs
// are rasterised and encoded here.
//
// Regenerate (from app/):  dart run tool/generate_web_icons.dart
import 'dart:io';
import 'dart:typed_data';

const _teal = 0xFF00695C; // manifest.json theme_color
const _target = 0xFFE0C341; // TilePaletteColors.target
const _crate = 0xFFC98A4B; // the crate icon color on the maker canvas
const _crateEdge = 0xFF6B4220;

void main() {
  final web = Directory.fromUri(Platform.script.resolve('../web/'));
  final outputs = <String, Uint8List>{
    'favicon.png': _png(32, maskable: false),
    'icons/Icon-192.png': _png(192, maskable: false),
    'icons/Icon-512.png': _png(512, maskable: false),
    'icons/Icon-maskable-192.png': _png(192, maskable: true),
    'icons/Icon-maskable-512.png': _png(512, maskable: true),
  };
  outputs.forEach((name, bytes) {
    File('${web.path}$name').writeAsBytesSync(bytes);
    stdout.writeln('wrote web/$name (${bytes.length} bytes)');
  });
}

/// The mark's color at ([x], [y]) in unit coordinates, as ARGB; 0 is
/// transparent. A maskable icon is full-bleed with the mark shrunk into the
/// central safe zone; a regular icon is a rounded tile.
int _colorAt(double x, double y, {required bool maskable}) {
  if (!maskable && !_inRoundedSquare(x, y, 0.5, 0.5, 0.5, 0.2)) return 0;
  // Scale the mark about the centre so a maskable crop never clips it.
  final scale = maskable ? 0.8 : 1.0;
  final u = 0.5 + (x - 0.5) / scale;
  final v = 0.5 + (y - 0.5) / scale;
  if (_inRoundedSquare(u, v, 0.5, 0.5, 0.22, 0.03)) {
    const inner = 0.22 - 0.05;
    final onEdge = !_inRoundedSquare(u, v, 0.5, 0.5, inner, 0.0);
    // One diagonal brace, bottom-left to top-right.
    final onBrace = ((u - 0.5) + (v - 0.5)).abs() < 0.05;
    return onEdge || onBrace ? _crateEdge : _crate;
  }
  if (_inRoundedSquare(u, v, 0.5, 0.5, 0.29, 0.05)) return _target;
  return _teal;
}

bool _inRoundedSquare(
  double x,
  double y,
  double cx,
  double cy,
  double half,
  double radius,
) {
  final dx = (x - cx).abs() - (half - radius);
  final dy = (y - cy).abs() - (half - radius);
  if (dx > radius || dy > radius) return false;
  if (dx <= 0 || dy <= 0) return true;
  return dx * dx + dy * dy <= radius * radius;
}

/// Rasterises the mark at [size] px with 6x6 supersampling, as PNG bytes.
Uint8List _png(int size, {required bool maskable}) {
  const samples = 6;
  final rgba = Uint8List(size * size * 4);
  for (var py = 0; py < size; py++) {
    for (var px = 0; px < size; px++) {
      var a = 0.0, r = 0.0, g = 0.0, b = 0.0;
      for (var sy = 0; sy < samples; sy++) {
        for (var sx = 0; sx < samples; sx++) {
          final c = _colorAt(
            (px + (sx + 0.5) / samples) / size,
            (py + (sy + 0.5) / samples) / size,
            maskable: maskable,
          );
          final ca = (c >> 24 & 0xFF) / 255;
          a += ca;
          r += (c >> 16 & 0xFF) * ca;
          g += (c >> 8 & 0xFF) * ca;
          b += (c & 0xFF) * ca;
        }
      }
      final i = (py * size + px) * 4;
      if (a > 0) {
        rgba[i] = (r / a).round();
        rgba[i + 1] = (g / a).round();
        rgba[i + 2] = (b / a).round();
      }
      rgba[i + 3] = (a / (samples * samples) * 255).round();
    }
  }
  return _encodePng(size, size, rgba);
}

Uint8List _encodePng(int width, int height, Uint8List rgba) {
  // Each scanline gets filter type 0 (none).
  final raw = BytesBuilder();
  for (var y = 0; y < height; y++) {
    raw.addByte(0);
    raw.add(Uint8List.sublistView(rgba, y * width * 4, (y + 1) * width * 4));
  }
  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bit depth
    ..setUint8(9, 6) // color type: RGBA
    ..setUint8(10, 0) // compression
    ..setUint8(11, 0) // filter
    ..setUint8(12, 0); // interlace
  final out = BytesBuilder()
    ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  _chunk(out, 'IHDR', header.buffer.asUint8List());
  _chunk(out, 'IDAT', ZLibCodec(level: 9).encode(raw.takeBytes()));
  _chunk(out, 'IEND', const []);
  return out.takeBytes();
}

void _chunk(BytesBuilder out, String type, List<int> data) {
  final typeBytes = type.codeUnits;
  final length = ByteData(4)..setUint32(0, data.length);
  final crc = ByteData(4)..setUint32(0, _crc32([...typeBytes, ...data]));
  out
    ..add(length.buffer.asUint8List())
    ..add(typeBytes)
    ..add(data)
    ..add(crc.buffer.asUint8List());
}

final List<int> _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}
