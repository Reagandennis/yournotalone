import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../brand.dart';
import 'tokens.dart';

/// The app's drawings. One family, drawn in code: people are the logo's
/// pillars with a head on (a rounded column and a circle), standing on a
/// soft shadow, with a warm glow behind and one small thing that says
/// where they are. Nothing has a face but the resting blob, nothing has an
/// outline, and every colour is one of the logo's.
enum Scene {
  /// Someone watching the sun come up: Today.
  today,

  /// Someone beside an open notebook: Journal & mood.
  journal,

  /// Someone sitting still: Meditate.
  meditate,

  /// Someone on their way up a flight of steps: Recovery.
  recovery,

  /// Someone listening under the moon: Wellbeing and sounds.
  wellbeing,

  /// Two people talking: Therapy.
  therapy,

  /// A small sleeper: nothing here yet, and that is fine.
  rest,
}

/// One [Scene], square, drawn on the page or on a hero card.
class SceneArt extends StatelessWidget {
  const SceneArt(this.scene, {super.key, this.size = 140, this.on});

  final Scene scene;
  final double size;

  /// The tone of the hero card it sits on. Null: it sits on the page.
  final PillarTone? on;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(size),
          painter: _ScenePainter(
            scene,
            on == null ? _Inks.onPage(c, scene) : _Inks.onCard(on!),
          ),
        ),
      ),
    );
  }
}

/// The colours one drawing is made of.
@immutable
class _Inks {
  const _Inks({
    required this.figure,
    required this.other,
    required this.paper,
    required this.mark,
    required this.sun,
    required this.glow,
    required this.land,
    required this.ground,
    required this.leaf,
    required this.face,
  });

  /// The person the scene is about.
  final Color figure;

  /// A second person, or the things around the first.
  final Color other;

  /// A page, a speech bubble.
  final Color paper;

  /// What is written on [paper].
  final Color mark;

  /// The sun, the moon, a spark.
  final Color sun;

  /// The wash behind everything.
  final Color glow;

  /// A hill, a step.
  final Color land;

  /// The shadow people stand on.
  final Color ground;
  final Color leaf;

  /// Eyes and a mouth, where there are any.
  final Color face;

  factory _Inks.onPage(BrandColors c, Scene scene) {
    final red = c.art(Pillars.red);
    final blue = c.art(Pillars.blue);
    final yellow = c.art(Pillars.yellow);
    final (figure, other) = switch (scene) {
      Scene.today => (blue, red),
      Scene.journal => (red, blue),
      Scene.meditate => (blue, yellow),
      Scene.recovery => (c.ink, blue),
      Scene.wellbeing => (c.ink, blue),
      Scene.therapy => (red, blue),
      Scene.rest => (blue, yellow),
    };
    return _Inks(
      figure: figure,
      other: other,
      paper: c.isDark ? const Color(0xFFEEF1F6) : Colors.white,
      mark: const Color(0xFF1A2238).withValues(alpha: 0.26),
      sun: yellow,
      glow: yellow.withValues(alpha: c.isDark ? 0.13 : 0.20),
      land: blue.withValues(alpha: c.isDark ? 0.30 : 0.18),
      ground: c.ink.withValues(alpha: c.isDark ? 0.10 : 0.07),
      leaf: c.green,
      face: c.isDark ? c.background : Colors.white,
    );
  }

  factory _Inks.onCard(PillarTone tone) {
    final ink = tone.onSolid;
    // A card with dark words on it is a bright card (the yellow one, the
    // off-white one in the dark): draw on it in ink. Otherwise in white,
    // with the sun in yellow.
    if (ink.computeLuminance() < 0.5) {
      final warm = tone.solid.r - tone.solid.b > 0.3;
      return _Inks(
        figure: ink,
        other: ink.withValues(alpha: 0.42),
        paper: Colors.white,
        mark: ink.withValues(alpha: 0.30),
        sun: warm ? Colors.white : const Color(0xFFF4BB40),
        glow: Colors.white.withValues(alpha: warm ? 0.26 : 0.55),
        land: ink.withValues(alpha: 0.14),
        ground: ink.withValues(alpha: 0.12),
        leaf: ink.withValues(alpha: 0.72),
        face: tone.solid,
      );
    }
    return _Inks(
      figure: Colors.white,
      other: Colors.white.withValues(alpha: 0.55),
      paper: Colors.white,
      mark: tone.solid.withValues(alpha: 0.45),
      sun: const Color(0xFFFFD466),
      glow: Colors.white.withValues(alpha: 0.10),
      land: Colors.white.withValues(alpha: 0.20),
      ground: Colors.black.withValues(alpha: 0.14),
      leaf: Colors.white.withValues(alpha: 0.85),
      face: tone.solid,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _Inks &&
      other.figure == figure &&
      other.other == this.other &&
      other.paper == paper &&
      other.mark == mark &&
      other.sun == sun &&
      other.glow == glow &&
      other.land == land &&
      other.ground == ground &&
      other.leaf == leaf &&
      other.face == face;

  @override
  int get hashCode => Object.hash(
    figure,
    other,
    paper,
    mark,
    sun,
    glow,
    land,
    ground,
    leaf,
    face,
  );
}

/// Draws on a 100 by 100 grid, scaled to the box.
class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene, this.inks);

  final Scene scene;
  final _Inks inks;

  Paint _fill(Color colour) => Paint()..color = colour;

  Paint _stroke(Color colour, double width) => Paint()
    ..color = colour
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round;

  /// A person: a pillar with rounded ends and a head just above it,
  /// standing at [base] and leaning by [lean] radians.
  void _person(
    Canvas canvas,
    Offset base,
    double height,
    double width,
    Color colour, [
    double lean = 0,
  ]) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(lean);
    final head = width * 0.46;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(-width / 2, -height, width, height),
        Radius.circular(width / 2),
      ),
      _fill(colour),
    );
    canvas.drawCircle(Offset(0, -height - head * 1.42), head, _fill(colour));
    canvas.restore();
  }

  void _ground(Canvas canvas, double x, double y, double width) {
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x, y), width: width, height: width * 0.1),
      _fill(inks.ground),
    );
  }

  void _glow(Canvas canvas, Offset centre, double radius) {
    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [inks.glow, inks.glow.withValues(alpha: 0)],
          stops: const [0.35, 1],
        ).createShader(Rect.fromCircle(center: centre, radius: radius)),
    );
  }

  Path _crescent(Offset centre, double radius) => Path.combine(
    PathOperation.difference,
    Path()..addOval(Rect.fromCircle(center: centre, radius: radius)),
    Path()..addOval(
      Rect.fromCircle(
        center: centre + Offset(radius * 0.46, -radius * 0.34),
        radius: radius * 0.9,
      ),
    ),
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    canvas.clipRect(const Rect.fromLTWH(0, 0, 100, 100));
    switch (scene) {
      case Scene.today:
        _today(canvas);
      case Scene.journal:
        _journal(canvas);
      case Scene.meditate:
        _meditate(canvas);
      case Scene.recovery:
        _recovery(canvas);
      case Scene.wellbeing:
        _wellbeing(canvas);
      case Scene.therapy:
        _therapy(canvas);
      case Scene.rest:
        _rest(canvas);
    }
    canvas.restore();
  }

  void _today(Canvas canvas) {
    _glow(canvas, const Offset(60, 56), 40);
    final hill = Path()
      ..addOval(
        Rect.fromCenter(center: const Offset(50, 106), width: 98, height: 64),
      );
    // The sun and its rings are cut off by the hill: it is coming up.
    Path above(Path shape) =>
        Path.combine(PathOperation.difference, shape, hill);
    Path disc(double radius) => Path()
      ..addOval(Rect.fromCircle(center: const Offset(63, 70), radius: radius));
    for (final (radius, alpha) in const [(36.0, 0.16), (28.0, 0.30)]) {
      canvas.drawPath(
        above(
          Path.combine(
            PathOperation.difference,
            disc(radius),
            disc(radius - 1.7),
          ),
        ),
        _fill(inks.sun.withValues(alpha: alpha)),
      );
    }
    canvas.drawPath(above(disc(19)), _fill(inks.sun));
    canvas.drawPath(hill, _fill(inks.land));
    // A cloud, two rounded bars.
    final cloud = _fill(inks.other.withValues(alpha: inks.other.a * 0.5));
    canvas.drawRRect(
      RRect.fromLTRBR(10, 27, 33, 33.5, const Radius.circular(3.3)),
      cloud,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(17, 21.5, 29, 28, const Radius.circular(3.3)),
      cloud,
    );
    _person(canvas, const Offset(29, 78), 26, 11.5, inks.figure, -0.04);
  }

  void _journal(Canvas canvas) {
    _glow(canvas, const Offset(54, 50), 46);
    _ground(canvas, 50, 91, 70);
    canvas.save();
    canvas.translate(61, 53);
    canvas.rotate(0.10);
    final page = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 45, height: 58),
      const Radius.circular(6.5),
    );
    canvas.drawRRect(page.shift(const Offset(1.6, 2.2)), _fill(inks.ground));
    canvas.drawRRect(page, _fill(inks.paper));
    // How today went, and a few lines about it.
    canvas.drawCircle(const Offset(-10, -17), 4.6, _fill(inks.sun));
    for (final (i, length) in const [25.0, 29.0, 19.0, 26.0].indexed) {
      final y = -5.0 + i * 8;
      canvas.drawLine(
        Offset(-14, y),
        Offset(-14 + length, y),
        _stroke(inks.mark, 2.7),
      );
    }
    canvas.restore();
    // A pencil, set down across the corner.
    canvas.save();
    canvas.translate(83, 79);
    canvas.rotate(0.82);
    canvas.drawRRect(
      RRect.fromLTRBR(-2.7, -19, 2.7, 6, const Radius.circular(1.6)),
      _fill(inks.other),
    );
    canvas.drawPath(
      Path()
        ..moveTo(-2.7, 7)
        ..lineTo(2.7, 7)
        ..lineTo(0, 12.5)
        ..close(),
      _fill(inks.sun),
    );
    canvas.restore();
    _person(canvas, const Offset(23, 90), 32, 13, inks.figure, 0.09);
  }

  void _meditate(Canvas canvas) {
    // Stillness spreading out: three rings, each fainter.
    final ring = _fill(inks.land.withValues(alpha: inks.land.a * 0.6));
    for (final radius in const [45.0, 34.0, 23.0]) {
      canvas.drawCircle(const Offset(50, 52), radius, ring);
    }
    _ground(canvas, 50, 91, 62);
    final body = _fill(inks.figure);
    // Crossed legs, then the back, straight.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: const Offset(50, 82), width: 48, height: 15),
        const Radius.circular(7.5),
      ),
      body,
    );
    canvas.drawRRect(
      RRect.fromLTRBR(41, 46, 59, 84, const Radius.circular(9)),
      body,
    );
    canvas.drawCircle(const Offset(50, 34.5), 8.3, body);
    // Breath, drifting up.
    for (final (x, y, radius) in const [
      (22.0, 36.0, 2.3),
      (79.0, 27.0, 2.9),
      (84.0, 49.0, 1.8),
      (16.0, 58.0, 1.5),
    ]) {
      canvas.drawCircle(Offset(x, y), radius, _fill(inks.sun));
    }
  }

  void _recovery(Canvas canvas) {
    _glow(canvas, const Offset(66, 36), 34);
    _ground(canvas, 50, 92.5, 88);
    // Three steps, each a little higher and a little surer.
    for (final (left, top, alpha) in const [
      (11.0, 71.0, 0.42),
      (37.0, 57.0, 0.66),
      (63.0, 43.0, 0.92),
    ]) {
      canvas.drawRRect(
        RRect.fromLTRBAndCorners(
          left,
          top,
          left + 26,
          92,
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
        ),
        _fill(inks.other.withValues(alpha: inks.other.a * alpha)),
      );
    }
    // Something growing at the top.
    canvas.drawLine(
      const Offset(76, 43),
      const Offset(76, 28),
      _stroke(inks.leaf, 2.4),
    );
    for (final side in const [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(76, 31);
      canvas.rotate(side * 0.62 - math.pi / 2);
      canvas.drawOval(Rect.fromLTWH(0, -3.1, 12.5, 6.2), _fill(inks.leaf));
      canvas.restore();
    }
    _person(canvas, const Offset(49, 57), 22, 10.5, inks.figure, 0.10);
  }

  void _wellbeing(Canvas canvas) {
    _glow(canvas, const Offset(46, 52), 46);
    _ground(canvas, 46, 91, 56);
    canvas.drawPath(_crescent(const Offset(79, 23), 11.5), _fill(inks.sun));
    for (final (x, y, radius) in const [
      (17.0, 21.0, 1.9),
      (57.0, 12.0, 1.4),
      (90.0, 47.0, 1.6),
    ]) {
      canvas.drawCircle(Offset(x, y), radius, _fill(inks.sun));
    }
    const width = 15.5;
    const height = 33.0;
    _person(canvas, const Offset(46, 90), height, width, inks.figure);
    const head = Offset(46, 90 - height - width * 0.46 * 1.42);
    // Sound, coming in from both sides.
    for (var i = 0; i < 3; i++) {
      final ring = Rect.fromCircle(center: head, radius: 18.0 + i * 7.5);
      final paint = _stroke(
        inks.other.withValues(alpha: inks.other.a * (1 - i * 0.28)),
        2.5,
      );
      canvas.drawArc(ring, -0.44, 0.88, false, paint);
      canvas.drawArc(ring, math.pi - 0.44, 0.88, false, paint);
    }
    // Headphones.
    canvas.drawArc(
      Rect.fromCircle(center: head, radius: width * 0.46 + 3.2),
      math.pi * 1.06,
      math.pi * 0.88,
      false,
      _stroke(inks.sun, 2.6),
    );
    for (final side in const [-1.0, 1.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: head + Offset(side * (width * 0.46 + 3.2), 1.6),
            width: 5.2,
            height: 9.4,
          ),
          const Radius.circular(2.6),
        ),
        _fill(inks.sun),
      );
    }
  }

  void _therapy(Canvas canvas) {
    _glow(canvas, const Offset(50, 48), 46);
    _ground(canvas, 50, 91, 64);
    // The listener: taller, upright, steady.
    _person(canvas, const Offset(65, 90), 40, 15.5, inks.other, -0.06);
    // The person being listened to: a little smaller, leaning in.
    _person(canvas, const Offset(35, 90), 33, 15, inks.figure, 0.10);
    // What is being said.
    final bubble = Path()
      ..addRRect(RRect.fromLTRBR(27, 9, 57, 28, const Radius.circular(9.5)))
      ..addPolygon(const [
        Offset(36, 26),
        Offset(46, 26),
        Offset(38, 35),
      ], true);
    canvas.drawPath(bubble, _fill(inks.paper));
    for (final x in const [35.0, 42.0, 49.0]) {
      canvas.drawCircle(Offset(x, 18.5), 2.1, _fill(inks.mark));
    }
  }

  void _rest(Canvas canvas) {
    _glow(canvas, const Offset(50, 56), 44);
    _ground(canvas, 50, 90, 54);
    canvas.drawPath(_crescent(const Offset(24, 25), 9.5), _fill(inks.sun));
    // A soft body, a little wider than tall, settled.
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(50, 67), width: 52, height: 45),
      _fill(inks.figure),
    );
    final line = _stroke(inks.face, 2.3);
    for (final x in const [40.0, 60.0]) {
      canvas.drawArc(
        Rect.fromCenter(center: Offset(x, 63), width: 9, height: 7),
        0.25,
        math.pi - 0.5,
        false,
        line,
      );
    }
    canvas.drawArc(
      Rect.fromCenter(center: const Offset(50, 71.5), width: 9, height: 6),
      0.3,
      math.pi - 0.6,
      false,
      line,
    );
    // Sleep, rising.
    for (final (x, y, radius) in const [
      (72.0, 39.0, 3.0),
      (79.0, 28.0, 2.3),
      (84.0, 19.0, 1.6),
    ]) {
      canvas.drawCircle(Offset(x, y), radius, _fill(inks.other));
    }
  }

  @override
  bool shouldRepaint(_ScenePainter oldDelegate) =>
      oldDelegate.scene != scene || oldDelegate.inks != inks;
}
