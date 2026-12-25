// Draws the app icon and its layers from the same painter the app uses for
// its logo (lib/design/pillars_mark.dart). Not a test: the name keeps it
// out of flutter test's default run. Run with:
//   flutter test test/export_brand_icons.dart
// The pictures land in assets/icon/ and build/brand_icons/. Then:
//   dart run flutter_launcher_icons
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yournotalone/design/pillars_mark.dart';

const _s = 1024.0;

const _light = PillarsMark.lightColours;
const _dark = PillarsMark.darkColours;
const _grey = [
  Color(0xFFBDBDBD),
  Color(0xFF8E8E8E),
  Color(0xFFFFFFFF),
  Color(0xFFD9D9D9),
];

Future<Uint8List> _png(
  void Function(Canvas canvas) draw, [
  double size = _s,
]) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  if (size != _s) canvas.scale(size / _s);
  draw(canvas);
  final image = await recorder.endRecording().toImage(
    size.round(),
    size.round(),
  );
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

const _tile = Rect.fromLTWH(0, 0, _s, _s);

void _background(Canvas canvas, List<Color> gradient) {
  canvas.drawRect(
    _tile,
    Paint()
      ..shader = ui.Gradient.linear(
        _tile.topCenter,
        _tile.bottomCenter,
        gradient,
      ),
  );
}

/// The mark, [width] wide and centred on the tile.
Rect _markRect(double width) {
  final height = width / PillarsMark.aspect;
  return Rect.fromCenter(center: _tile.center, width: width, height: height);
}

void _mark(
  Canvas canvas,
  List<Color> colours, {
  double width = 780,
  MarkFinish finish = MarkFinish.glass,
  bool glow = true,
}) {
  final rect = _markRect(width);
  canvas.save();
  canvas.translate(rect.left, rect.top);
  PillarsMarkPainter(
    colours: colours,
    finish: finish,
    glow: glow,
  ).paint(canvas, rect.size);
  canvas.restore();
}

/// Colour pooled under the columns, as if they stood on a lit floor.
void _pool(Canvas canvas, List<Color> colours, double width, double alpha) {
  final rect = _markRect(width);
  final column = rect.width / PillarsMarkPainter.markWidth;
  for (var i = 0; i < 4; i++) {
    final left = rect.left + column * PillarsMarkPainter.pitch * i;
    canvas.drawOval(
      Rect.fromLTWH(
        left - 30,
        rect.top + rect.height * 0.2,
        column + 60,
        rect.height * 0.86,
      ),
      Paint()
        ..color = colours[i].withValues(alpha: alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 75),
    );
  }
}

/// One sheet of gloss over the tile, like the face of a glass block.
void _gloss(Canvas canvas, double alpha) {
  canvas.drawOval(
    const Rect.fromLTRB(-250, -650, _s + 250, 360),
    Paint()
      ..color = Colors.white.withValues(alpha: alpha)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
  );
}

void _lightIcon(Canvas canvas) {
  _background(canvas, const [Color(0xFFFEFCF9), Color(0xFFEAE3D7)]);
  _pool(canvas, _light, 780, 0.16);
  _mark(canvas, _light);
  _gloss(canvas, 0.12);
}

void _darkIcon(Canvas canvas) {
  _background(canvas, const [Color(0xFF122E60), Color(0xFF001430)]);
  _pool(canvas, _dark, 780, 0.34);
  _mark(canvas, _dark);
  _gloss(canvas, 0.085);
}

void _tintedIcon(Canvas canvas) {
  _background(canvas, const [Color(0xFF2A2A2C), Color(0xFF0A0A0B)]);
  _mark(canvas, _grey, glow: false);
}

/// A silhouette of the mark in one colour.
void _silhouette(Canvas canvas, double width, Color colour) {
  final rect = _markRect(width);
  final column = rect.width / PillarsMarkPainter.markWidth;
  for (var i = 0; i < 4; i++) {
    final origin = Offset(
      rect.left + column * PillarsMarkPainter.pitch * i,
      rect.top,
    );
    final body = PillarsMarkPainter.column(origin, column, rect.height);
    final cut = PillarsMarkPainter.detail(origin, column, rect.height);
    canvas.drawPath(
      Path.combine(PathOperation.difference, body, cut),
      Paint()..color = colour,
    );
  }
}

void main() {
  testWidgets('brand icons', (tester) async {
    await tester.runAsync(() async {
      final icon = Directory('assets/icon')..createSync(recursive: true);
      final out = Directory('build/brand_icons')..createSync(recursive: true);
      void save(Directory dir, String name, Uint8List png) =>
          File('${dir.path}/$name').writeAsBytesSync(png);

      save(icon, 'app_icon.png', await _png(_lightIcon));
      save(icon, 'app_icon_dark.png', await _png(_darkIcon));
      save(icon, 'app_icon_tinted.png', await _png(_tintedIcon));
      // Android's adaptive layers. The launcher shows the middle two
      // thirds of each, and flutter_launcher_icons insets the foreground and
      // the single-colour layer by 16% a side (so they are drawn at 68%):
      // 700 wide here is 476 on the background, inside the safe circle.
      save(
        icon,
        'app_icon_foreground.png',
        await _png((c) => _mark(c, _light, width: 700)),
      );
      save(
        icon,
        'app_icon_background.png',
        await _png((c) {
          _background(c, const [Color(0xFFFEFCF9), Color(0xFFEAE3D7)]);
          _pool(c, _light, 476, 0.16);
        }),
      );
      save(
        icon,
        'app_icon_monochrome.png',
        await _png((c) => _silhouette(c, 700, Colors.white)),
      );
      // The store listing's icon.
      save(out, 'app_icon_512.png', await _png(_lightIcon, 512));
      // Layers for the iPhone's glass icon: each column alone, flat, for
      // the system to light.
      for (final (i, name) in const [
        'red',
        'blue',
        'ink',
        'yellow',
        'white',
      ].indexed) {
        // The fifth is the ink column again, off-white, for the dark icon.
        final white = i == 4;
        final slot = white ? 2 : i;
        final colour = white ? _dark[2] : _light[i];
        save(
          out,
          'column_$name.png',
          await _png((canvas) {
            final rect = _markRect(780);
            final column = rect.width / PillarsMarkPainter.markWidth;
            final origin = Offset(
              rect.left + column * PillarsMarkPainter.pitch * slot,
              rect.top,
            );
            final body = PillarsMarkPainter.column(origin, column, rect.height);
            canvas.drawPath(
              body,
              Paint()
                ..shader = ui.Gradient.linear(
                  Offset(0, rect.top),
                  Offset(0, rect.bottom),
                  [Color.lerp(colour, Colors.white, 0.28)!, colour],
                ),
            );
            canvas.drawPath(
              PillarsMarkPainter.detail(origin, column, rect.height),
              Paint()
                ..color = white
                    ? const Color(0xFF0B2350).withValues(alpha: 0.14)
                    : Colors.white.withValues(alpha: 0.30),
            );
          }),
        );
      }
    });
  });
}
