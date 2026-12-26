import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../brand.dart';
import 'tokens.dart';

/// The four pillars as characters: soft fluted columns with a scroll at
/// each shoulder and a face of their own. Journal looks at you, Meditate
/// has its eyes closed, Recovery is steady, Wellbeing is laughing.
///
/// Drawn from scratch in 3D (docs/design/headspace_look/column.py) and kept
/// in assets/pillars/ with nothing behind them.
class PillarFigure extends StatelessWidget {
  const PillarFigure(this.pillar, {super.key, required this.width});

  final Pillar pillar;
  final double width;

  /// Height over width of every picture in assets/pillars/.
  static const aspect = 1177 / 500;

  /// The picture of [pillar]. In the dark the ink pillar turns off-white,
  /// as it does in the logo.
  static ImageProvider image(Pillar pillar, {required bool dark}) => AssetImage(
    dark && pillar == Pillar.recovery
        ? 'assets/pillars/recovery_dark.webp'
        : 'assets/pillars/${pillar.name}.webp',
  );

  /// Decodes all four ahead of the first screen that shows them, so none
  /// arrives a moment after the page it stands on.
  static Future<void> precache(BuildContext context) {
    final dark = context.brand.isDark;
    return Future.wait([
      for (final pillar in Pillar.values)
        precacheImage(image(pillar, dark: dark), context),
    ]);
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Image(
      image: image(pillar, dark: context.brand.isDark),
      width: width,
      height: width * aspect,
      fit: BoxFit.fill,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
    ),
  );
}

/// A [PillarFigure] looking up over the bottom edge of whatever it is in:
/// its head at the top of the box and the rest cut off below. In a box
/// taller than it is, it stands on the edge instead.
class PillarPeek extends StatelessWidget {
  const PillarPeek(this.pillar, {super.key, required this.width});

  final Pillar pillar;
  final double width;

  /// The least height, over [width], that shows the whole face.
  static const face = 1.24;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: CustomSingleChildLayout(
      delegate: _PeekLayout(Size(width, width * PillarFigure.aspect)),
      child: PillarFigure(pillar, width: width),
    ),
  );
}

class _PeekLayout extends SingleChildLayoutDelegate {
  const _PeekLayout(this.figure);

  final Size figure;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tight(figure);

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    (size.width - childSize.width) / 2,
    childSize.height > size.height ? 0 : size.height - childSize.height,
  );

  @override
  bool shouldRelayout(_PeekLayout oldDelegate) => oldDelegate.figure != figure;
}

/// What is behind the pillars: one flat colour and a sun in three bands.
@immutable
class Sky {
  const Sky._(this.ground, this.bands, this.on);

  /// Behind everything.
  final Color ground;

  /// The sun's rings, from the outside in.
  final List<Color> bands;

  /// Text on any of it.
  final Color on;

  static const _ink = Color(0xFF1A2238);
  static const _sun = [Color(0xFFFFC62B), Color(0xFFFFD250), Color(0xFFFFDE7C)];

  static const day = Sky._(Color(0xFFFFC62B), [
    Color(0xFFFFD250),
    Color(0xFFFFDE7C),
    Color(0xFFFFEBAE),
  ], _ink);

  static const evening = Sky._(Color(0xFFFF9D87), [
    Color(0xFFFFB09D),
    Color(0xFFFFC4B5),
    Color(0xFFFFD8CD),
  ], _ink);

  static const night = Sky._(Color(0xFF0C2C66), [
    Color(0xFF14387C),
    Color(0xFF1E4692),
    Color(0xFF2A56AA),
  ], Colors.white);

  static const _welcome = Sky._(Color(0xFF2B6BEA), _sun, Colors.white);

  /// Over Today at [hour]. Always the night's in dark mode: a yellow
  /// screen is no kindness to someone who asked for a dark one.
  static Sky at(int hour, BrandColors c) {
    if (c.isDark || hour < 5 || hour >= 21) return night;
    return hour < 18 ? day : evening;
  }

  /// Over the welcome screen.
  static Sky welcome(BrandColors c) => c.isDark ? night : _welcome;

  /// Whether the status bar's icons should be light over it.
  bool get isDark => on == Colors.white;
}

/// Paints a [Sky]: the ground, then the sun, centred [centre] across and
/// [drop] above the foot of the box, its outer ring [radius] wide.
class SkyPainter extends CustomPainter {
  const SkyPainter(
    this.sky, {
    this.centre = 0.5,
    this.drop = 0,
    required this.radius,
    this.within = false,
    this.hill,
  });

  final Sky sky;
  final double centre;
  final double drop;
  final double radius;

  /// Keeps the whole sun inside the box, smaller than [radius] if need be:
  /// there are words on the ground just above it.
  final bool within;

  /// A rise in the ground along the foot of the box, in this colour.
  final Color? hill;

  @override
  void paint(Canvas canvas, Size size) {
    // A point over at the top and the foot: where the box meets the same
    // colour next to it, no line shows between them.
    final box = Rect.fromLTRB(0, -1, size.width, size.height + 1);
    canvas.clipRect(box);
    canvas.drawRect(box, Paint()..color = sky.ground);
    final sun = Offset(size.width * centre, size.height - drop);
    final outer = within ? math.min(radius, sun.dy - 8) : radius;
    for (final (i, colour) in sky.bands.indexed) {
      canvas.drawCircle(sun, outer * (1 - i * 0.24), Paint()..color = colour);
    }
    if (hill case final colour?) {
      canvas.drawOval(
        Rect.fromLTWH(
          -size.width * 0.25,
          size.height - 44,
          size.width * 1.5,
          // 44 lower at the edges of the box than in the middle, at any
          // width.
          346,
        ),
        Paint()..color = colour,
      );
    }
  }

  @override
  bool shouldRepaint(SkyPainter oldDelegate) =>
      oldDelegate.sky != sky ||
      oldDelegate.centre != centre ||
      oldDelegate.drop != drop ||
      oldDelegate.radius != radius ||
      oldDelegate.within != within ||
      oldDelegate.hill != hill;
}
