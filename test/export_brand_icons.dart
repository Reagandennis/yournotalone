// Draws the app icon, its layers and the logo from the print-size pillar in
// docs/design/headspace_look/print/. Not a test: the name keeps it out of
// `flutter test`'s default run. Run with:
//   flutter test test/export_brand_icons.dart
//   dart run flutter_launcher_icons
// The pictures land in assets/icon/, ios/Runner/AppIcon.icon/Assets/ and
// build/brand_icons/ (the stores' icons and the logo).
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yournotalone/brand.dart';

const _s = 1024.0;
const _tile = Rect.fromLTWH(0, 0, _s, _s);

/// A ground and the rings of the sun on it, outside in.
class _Sky {
  const _Sky(this.ground, this.rings);

  final Color ground;
  final List<Color> rings;
}

const _day = _Sky(Color(0xFFFFC62B), [
  Color(0xFFFFD250),
  Color(0xFFFFDE7C),
  Color(0xFFFFEBAE),
]);
const _night = _Sky(Color(0xFF0C2C66), [
  Color(0xFFF2A50C),
  Color(0xFFFFC62B),
  Color(0xFFFFD250),
]);
const _grey = _Sky(Color(0xFF141414), [
  Color(0xFF2A2A2A),
  Color(0xFF3A3A3A),
  Color(0xFF4C4C4C),
]);

const _noColour = ColorFilter.matrix([
  0.299, 0.587, 0.114, 0, 0, //
  0.299, 0.587, 0.114, 0, 0, //
  0.299, 0.587, 0.114, 0, 0, //
  0, 0, 0, 1, 0, //
]);

/// How the pillar stands on the tile: its left edge, top and width.
typedef _Stand = ({double left, double top, double width});

const _icon = (left: 72.0, top: 96.0, width: 880.0);

/// Android shows the middle two thirds of a layer, often in a circle: the
/// pillar is smaller here, so that the circle clears its corners, and still
/// runs off the foot of the layer, so that nothing shows when a launcher
/// moves it.
const _android = (left: 239.0, top: 290.0, width: 546.0);

Future<ui.Image> _load(String name) async {
  final bytes = File(
    'docs/design/headspace_look/print/$name.webp',
  ).readAsBytesSync();
  final codec = await ui.instantiateImageCodec(bytes);
  return (await codec.getNextFrame()).image;
}

Future<Uint8List> _png(
  void Function(Canvas canvas) draw, {
  double scale = 1,
  Size size = const Size(_s, _s),
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(scale);
  draw(canvas);
  final image = await recorder.endRecording().toImage(
    (size.width * scale).round(),
    (size.height * scale).round(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

void _ground(Canvas canvas, _Sky sky) =>
    canvas.drawRect(_tile, Paint()..color = sky.ground);

void _rings(
  Canvas canvas,
  _Sky sky, {
  Offset centre = const Offset(512, 600),
  double radius = 600,
}) {
  for (final (i, colour) in sky.rings.indexed) {
    canvas.drawCircle(
      centre,
      radius * (1 - i * 0.25),
      Paint()
        ..isAntiAlias = true
        ..color = colour,
    );
  }
}

void _pillar(Canvas canvas, ui.Image image, _Stand at, {Paint? paint}) {
  final source = Rect.fromLTWH(
    0,
    0,
    image.width.toDouble(),
    image.height.toDouble(),
  );
  canvas.drawImageRect(
    image,
    source,
    Rect.fromLTWH(
      at.left,
      at.top,
      at.width,
      at.width * image.height / image.width,
    ),
    (paint ?? Paint())
      ..isAntiAlias = true
      ..filterQuality = FilterQuality.medium,
  );
}

/// The pillar in one colour: its outline filled in, with the face, the
/// scrolls and the seams cut out of it.
void _single(Canvas canvas, ui.Image pale, _Stand at) {
  const k = 6.0;
  canvas.saveLayer(_tile, Paint());
  _pillar(
    canvas,
    pale,
    at,
    paint: Paint()
      ..colorFilter = const ColorFilter.matrix([
        0, 0, 0, 0, 255, //
        0, 0, 0, 0, 255, //
        0, 0, 0, 0, 255, //
        0.299 * k, 0.587 * k, 0.114 * k, 0, -0.27 * k * 255, //
      ]),
  );
  // The matrix loses the soft edge: the picture's own is put back.
  _pillar(canvas, pale, at, paint: Paint()..blendMode = BlendMode.dstIn);

  // column.py measures in units, 3.9 of them across the picture, from the
  // top of the pillar down.
  final unit = at.width / 3.9;
  final middle = at.left + at.width / 2;
  final top = at.top + at.width * 0.032;
  final cut = Paint()
    ..blendMode = BlendMode.dstOut
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = unit * 0.085;
  for (final side in const [-1, 1]) {
    final scroll = Path();
    for (var i = 0; i <= 60; i++) {
      final t = i / 60;
      final angle = -math.pi / 2 + 2 * math.pi * 1.45 * t;
      final r = unit * (0.45 - 0.36 * t);
      final x = middle + side * (unit * 1.29 + r * math.cos(angle));
      final y = top + unit * 0.93 + r * math.sin(angle);
      i == 0 ? scroll.moveTo(x, y) : scroll.lineTo(x, y);
    }
    canvas.drawPath(scroll, cut);
  }
  for (final (down, half) in const [(1.93, 0.86)]) {
    canvas.drawLine(
      Offset(middle - unit * half, top + unit * down),
      Offset(middle + unit * half, top + unit * down),
      cut,
    );
  }
  canvas.restore();
}

TextPainter _name(Color ink) => TextPainter(
  text: TextSpan(
    text: appName,
    style: TextStyle(
      fontFamily: 'Poppins',
      fontWeight: FontWeight.w700,
      fontSize: 176,
      letterSpacing: -4,
      color: ink,
    ),
  ),
  textDirection: TextDirection.ltr,
)..layout();

/// The icon with the name beside it, on nothing.
void _logo(Canvas canvas, ui.Image pillar, TextPainter name) {
  canvas.save();
  canvas.clipRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(10, 10, 300, 300),
      const Radius.circular(67),
    ),
  );
  canvas.translate(10, 10);
  canvas.scale(300 / _s);
  _ground(canvas, _day);
  _rings(canvas, _day);
  _pillar(canvas, pillar, _icon);
  canvas.restore();
  name.paint(canvas, Offset(368, 160 - name.height / 2 + 4));
}

void main() {
  testWidgets('brand icons', (tester) async {
    await tester.runAsync(() async {
      await (FontLoader(
        'Poppins',
      )..addFont(rootBundle.load('assets/fonts/Poppins-Bold.ttf'))).load();
      final blue = await _load('icon_meditate');
      final pale = await _load('icon_pale');
      final icon = Directory('assets/icon')..createSync(recursive: true);
      final glass = Directory('ios/Runner/AppIcon.icon/Assets')
        ..createSync(recursive: true);
      final out = Directory('build/brand_icons')..createSync(recursive: true);
      void save(Directory dir, String name, Uint8List png) =>
          File('${dir.path}/$name').writeAsBytesSync(png);

      void Function(Canvas) whole(_Sky sky, ui.Image pillar) => (canvas) {
        _ground(canvas, sky);
        _rings(canvas, sky);
        _pillar(canvas, pillar, _icon);
      };

      save(icon, 'app_icon.png', await _png(whole(_day, blue)));
      save(icon, 'app_icon_dark.png', await _png(whole(_night, blue)));
      save(
        icon,
        'app_icon_tinted.png',
        await _png((c) {
          _ground(c, _grey);
          _rings(c, _grey);
          _pillar(c, pale, _icon, paint: Paint()..colorFilter = _noColour);
        }),
      );

      // Android's adaptive layers.
      save(
        icon,
        'app_icon_background.png',
        await _png((c) {
          _ground(c, _day);
          _rings(c, _day, centre: const Offset(512, 575), radius: 400);
        }),
      );
      save(
        icon,
        'app_icon_foreground.png',
        await _png((c) => _pillar(c, blue, _android)),
      );
      save(
        icon,
        'app_icon_monochrome.png',
        await _png((c) => _single(c, pale, _android)),
      );

      // The iPhone's layers, from iOS 26: the system adds the shadow and
      // swaps them for its dark and tinted icons.
      for (final (name, sky) in const [
        ('sun_day', _day),
        ('sun_night', _night),
        ('sun_grey', _grey),
      ]) {
        save(glass, '$name.png', await _png((c) => _rings(c, sky)));
      }
      save(
        glass,
        'pillar_blue.png',
        await _png((c) => _pillar(c, blue, _icon)),
      );
      save(
        glass,
        'pillar_pale.png',
        await _png((c) => _pillar(c, pale, _icon)),
      );

      // The stores' icons and the logo.
      save(out, 'app_store_1024.png', await _png(whole(_day, blue)));
      save(out, 'play_512.png', await _png(whole(_day, blue), scale: 0.5));
      for (final (file, ink) in const [
        ('logo', Color(0xFF1A2238)),
        ('logo_on_dark', Colors.white),
      ]) {
        final name = _name(ink);
        save(
          out,
          '$file.png',
          await _png(
            (c) => _logo(c, blue, name),
            size: Size(368 + name.width + 10, 320),
            scale: 2,
          ),
        );
      }
    });
  });
}
