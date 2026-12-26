// Renders the social posts and the poster, from the print-size pillars in
// docs/design/headspace_look/print/. Not a test: the name keeps it out of
// `flutter test`'s default run. Run with:
//   flutter test test/preview_posts.dart
// The pictures land in build/posts/: each post square (1080 × 1080) and as
// a story (1080 × 1920), and the poster at A3 for a printer (3508 × 4961,
// 300 dots an inch).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yournotalone/brand.dart';
import 'package:yournotalone/design/pillar_figure.dart';
import 'package:yournotalone/design/tokens.dart';

const _navy = Color(0xFF1A2238);
const _paper = Color(0xFFF8F5F0);

/// The print renders are 1277 × 3000.
const _tall = 3000 / 1277;

ImageProvider _print(Pillar pillar) =>
    FileImage(File('docs/design/headspace_look/print/${pillar.name}.webp'));

class _Post {
  const _Post(
    this.name,
    this.words,
    this.pillar,
    this.ground,
    this.on,
    this.sun,
  );

  final String name;
  final String words;
  final Pillar pillar;
  final Color ground;
  final Color on;
  final List<Color> sun;
}

const _posts = [
  _Post(
    'breathe',
    'Breathe.\nThen decide.',
    Pillar.meditate,
    Color(0xFFFFC62B),
    _navy,
    [Color(0xFFFFD250), Color(0xFFFFDE7C), Color(0xFFFFEBAE)],
  ),
  _Post(
    'write_it_down',
    'Write it down.\nPut it down.',
    Pillar.journal,
    Color(0xFFA9C8FF),
    _navy,
    [Color(0xFFBED5FF), Color(0xFFD2E2FF), Color(0xFFE6EFFF)],
  ),
  _Post(
    'one_day',
    'One day\nstill counts.',
    Pillar.recovery,
    Color(0xFFFF9D87),
    _navy,
    [Color(0xFFFFB09D), Color(0xFFFFC4B5), Color(0xFFFFD8CD)],
  ),
  _Post(
    'rest',
    'Rest is\nallowed.',
    Pillar.wellbeing,
    Color(0xFF2B6BEA),
    Colors.white,
    [Color(0xFF3F7CF2), Color(0xFF5C91F7), Color(0xFF7EA9FB)],
  ),
];

TextStyle _style(double size, Color colour) => TextStyle(
  fontFamily: 'Poppins',
  fontWeight: FontWeight.w700,
  fontSize: size,
  height: 1.06,
  letterSpacing: -size * 0.02,
  color: colour,
);

class _Sun extends CustomPainter {
  const _Sun(this.ground, this.bands, this.centre, this.radius);

  final Color ground;
  final List<Color> bands;
  final Offset centre;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    for (final (i, colour) in bands.indexed) {
      canvas.drawCircle(
        centre,
        radius * (1 - i * 0.24),
        Paint()..color = colour,
      );
    }
  }

  @override
  bool shouldRepaint(_Sun old) => false;
}

/// 1080 wide, whatever the height.
Widget _post(_Post post, double height) {
  final story = height > 1200;
  final width = story ? 640.0 : 490.0;
  final top = story ? 760.0 : 390.0;
  final right = story ? 110.0 : 50.0;
  return Stack(
    clipBehavior: Clip.hardEdge,
    children: [
      Positioned.fill(
        child: CustomPaint(
          painter: _Sun(
            post.ground,
            post.sun,
            Offset(1080 - right - width / 2, top + width * 0.86),
            story ? 780 : 660,
          ),
        ),
      ),
      Positioned(
        right: right,
        top: top,
        width: width,
        height: width * _tall,
        child: Image(image: _print(post.pillar), fit: BoxFit.fill),
      ),
      Positioned(
        left: 76,
        top: story ? 270 : 70,
        child: Text(post.words, style: _style(story ? 128 : 108, post.on)),
      ),
      Positioned(
        left: 78,
        // A story's foot is under the reply box.
        bottom: story ? 300 : 70,
        child: Text(appName, style: _style(40, post.on)),
      ),
    ],
  );
}

/// The poster, 1000 × 1414.
Widget _poster() {
  const each = 226.0;
  const foot = 1206.0;
  return Stack(
    children: [
      const Positioned.fill(
        child: CustomPaint(
          painter: _Sun(
            Color(0xFFD63A25),
            [Color(0xFFFFC62B), Color(0xFFFFD250), Color(0xFFFFDE7C)],
            Offset(500, 1040),
            618,
          ),
        ),
      ),
      const Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: 170,
        child: ColoredBox(color: _paper),
      ),
      const Positioned(
        left: 0,
        right: 0,
        bottom: 169,
        height: 80,
        child: CustomPaint(painter: HillPainter(_paper, 80)),
      ),
      for (final (i, pillar) in Pillar.values.indexed)
        Positioned(
          left: 33 + i * 236.0,
          top: foot - each * _tall,
          width: each,
          height: each * _tall,
          child: Image(image: _print(pillar), fit: BoxFit.fill),
        ),
      Positioned(
        left: 66,
        top: 84,
        child: Text('Something\nto lean on.', style: _style(136, Colors.white)),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 70,
        child: Text(
          appName,
          textAlign: TextAlign.center,
          style: _style(56, _navy),
        ),
      ),
    ],
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await (FontLoader(
      'Poppins',
    )..addFont(rootBundle.load('assets/fonts/Poppins-Bold.ttf'))).load();
  });

  void draw(String name, Size size, double ratio, Widget Function() build) {
    testWidgets('posts: $name', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      // Loaded before anything asks for them: a file read started on the
      // test's fake clock never ends.
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        for (final pillar in Pillar.values) {
          await precacheImage(
            _print(pillar),
            tester.element(find.byType(SizedBox)),
          );
        }
      });
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Material(child: build()),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: ratio);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        final out = Directory('build/posts')..createSync(recursive: true);
        File(
          '${out.path}/$name.png',
        ).writeAsBytesSync(png!.buffer.asUint8List());
      });
    });
  }

  for (final post in _posts) {
    draw(
      '${post.name}_square',
      const Size(1080, 1080),
      1,
      () => _post(post, 1080),
    );
    draw(
      '${post.name}_story',
      const Size(1080, 1920),
      1,
      () => _post(post, 1920),
    );
  }
  draw('poster_a3', const Size(1000, 1414.2), 3.508, _poster);
}
