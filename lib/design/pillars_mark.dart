import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../brand.dart';

/// How the mark is finished: [glass] for anything large enough to show it
/// (the splash, the welcome screen, the icon), [flat] for small sizes,
/// where highlights and glow turn to noise.
enum MarkFinish { glass, flat }

/// The MindPillars mark: four columns, one in each pillar colour, drawn in
/// code so the app icon, the splash and the logo on every screen are one
/// drawing that stays sharp at any size.
///
/// In logo order: red (Journal & mood), blue (Meditate), ink (Recovery),
/// yellow (Wellbeing).
class PillarsMark extends StatelessWidget {
  const PillarsMark({
    super.key,
    required this.height,
    this.finish,
    this.rise,
    this.colours,
  });

  final double height;

  /// Glass from 96pt up unless said otherwise.
  final MarkFinish? finish;

  /// How far each column has risen into place, 0 to 1, for the splash.
  /// Null: all four standing.
  final List<double>? rise;

  /// The four colours, in logo order. [lightColours] or [darkColours] by
  /// default, with the theme.
  final List<Color>? colours;

  /// The logo's colours on paper.
  static const lightColours = [
    Pillars.red,
    Pillars.blue,
    Color(0xFF1A2238),
    Pillars.yellow,
  ];

  /// On navy each is a little lighter and the ink column turns off-white,
  /// as on the dark logo.
  static const darkColours = [
    Color(0xFFE83E32),
    Color(0xFF4876E2),
    Color(0xFFEEF1F6),
    Color(0xFFFAB81E),
  ];

  /// Width of the four columns over their height.
  static const aspect =
      PillarsMarkPainter.markWidth / PillarsMarkPainter.columnHeight;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size(height * aspect, height),
        painter: PillarsMarkPainter(
          colours:
              colours ?? (context.brand.isDark ? darkColours : lightColours),
          finish: finish ?? (height >= 96 ? MarkFinish.glass : MarkFinish.flat),
          rise: rise,
        ),
      ),
    );
  }
}

class PillarsMarkPainter extends CustomPainter {
  PillarsMarkPainter({
    required this.colours,
    this.finish = MarkFinish.glass,
    this.rise,
    this.glow = true,
  }) : assert(colours.length == 4);

  final List<Color> colours;
  final MarkFinish finish;
  final List<double>? rise;

  /// The soft coloured light each glass column throws below itself.
  final bool glow;

  // One column is 1 wide; everything else is in column widths.
  static const columnHeight = 3.07;
  static const pitch = 0.886;
  static const markWidth = 1 + pitch * 3;

  /// The outline of one column standing in a [w] by [h] box at [origin]:
  /// abacus, scroll band and volutes, neck ring, shaft, two base rings and
  /// the plinth, joined into one shape.
  static Path column(Offset origin, double w, double h) {
    // Joining the parts is the costly step, and the splash asks for the
    // same four columns every frame: keep the last size's outline.
    if (_outlineWidth != w || _outlineHeight != h || _outline == null) {
      _outline = _columnAt(w, h);
      _outlineWidth = w;
      _outlineHeight = h;
    }
    return _outline!.shift(origin);
  }

  static Path? _outline;
  static double? _outlineWidth;
  static double? _outlineHeight;

  static Path _columnAt(double w, double h) {
    double x(double f) => f * w;
    double y(double f) => f * h;
    RRect box(double l, double t, double r, double b, double radius) =>
        RRect.fromLTRBR(x(l), y(t), x(r), y(b), Radius.circular(radius * w));
    final volute = 0.135 * w;
    final parts = <Path>[
      Path()..addRRect(box(0.02, 0, 0.98, 0.045, 0.05)),
      Path()..addRRect(box(0.10, 0.04, 0.90, 0.135, 0.06)),
      for (final cx in const [0.135, 0.865])
        Path()..addOval(
          Rect.fromCircle(center: Offset(x(cx), y(0.095)), radius: volute),
        ),
      Path()..addRRect(box(0.15, 0.150, 0.85, 0.180, 0.046)),
      Path()..addRRect(box(0.19, 0.185, 0.81, 0.850, 0.075)),
      Path()..addRRect(box(0.13, 0.855, 0.87, 0.895, 0.061)),
      Path()..addRRect(box(0.06, 0.900, 0.94, 0.945, 0.069)),
      Path()..addRRect(box(0, 0.950, 1, 1, 0.05)),
    ];
    return parts.reduce((a, b) => Path.combine(PathOperation.union, a, b));
  }

  /// The three flutes down the shaft and the eye of each volute: the
  /// detail drawn over a column's body.
  static Path detail(Offset origin, double w, double h) {
    double x(double f) => origin.dx + f * w;
    double y(double f) => origin.dy + f * h;
    final path = Path();
    for (final cx in const [0.335, 0.5, 0.665]) {
      path.addRRect(
        RRect.fromLTRBR(
          x(cx - 0.052),
          y(0.215),
          x(cx + 0.052),
          y(0.82),
          Radius.circular(0.052 * w),
        ),
      );
    }
    for (final cx in const [0.135, 0.865]) {
      path.addOval(
        Rect.fromCircle(center: Offset(x(cx), y(0.095)), radius: 0.057 * w),
      );
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Fit the four columns in the box, centred.
    final w = (size.width / markWidth) < (size.height / columnHeight)
        ? size.width / markWidth
        : size.height / columnHeight;
    final h = w * columnHeight;
    final left = (size.width - w * markWidth) / 2;
    final top = (size.height - h) / 2;
    for (var i = 0; i < 4; i++) {
      final risen = rise == null ? 1.0 : rise![i].clamp(0.0, 1.0);
      if (risen <= 0) continue;
      final origin = Offset(left + w * pitch * i, top + h * 0.22 * (1 - risen));
      final bounds = Rect.fromLTWH(origin.dx, origin.dy, w, h);
      if (risen < 1) {
        canvas.saveLayer(
          bounds.inflate(w),
          Paint()..color = Color.fromRGBO(0, 0, 0, risen),
        );
      }
      _column(canvas, origin, w, h, colours[i]);
      if (risen < 1) canvas.restore();
    }
  }

  void _column(Canvas canvas, Offset origin, double w, double h, Color colour) {
    final body = column(origin, w, h);
    final bounds = Rect.fromLTWH(origin.dx, origin.dy, w, h);
    // A pale column (the ink one, off-white in the dark) takes its detail
    // in shadow instead of light.
    final pale = colour.computeLuminance() > 0.72;
    final line = pale ? const Color(0xFF0B2350) : Colors.white;

    if (finish == MarkFinish.flat) {
      canvas.drawPath(body, Paint()..color = colour);
      canvas.drawPath(
        detail(origin, w, h),
        Paint()..color = line.withValues(alpha: pale ? 0.16 : 0.26),
      );
      return;
    }

    if (glow) {
      canvas.drawPath(
        body.shift(Offset(0, h * 0.017)),
        Paint()
          ..color = colour.withValues(alpha: 0.24)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.016),
      );
    }
    canvas.drawPath(
      body,
      Paint()
        ..shader = ui.Gradient.linear(bounds.topCenter, bounds.bottomCenter, [
          Color.lerp(colour, Colors.white, 0.34)!.withValues(alpha: 0.93),
          colour.withValues(alpha: 0.93),
        ]),
    );
    canvas.drawPath(
      detail(origin, w, h),
      Paint()..color = line.withValues(alpha: pale ? 0.13 : 0.30),
    );
    canvas.save();
    canvas.clipPath(body);
    // Light falling down the left of the glass.
    canvas.drawRect(
      Rect.fromLTWH(origin.dx, origin.dy, w * 0.42, h),
      Paint()
        ..shader = ui.Gradient.linear(
          bounds.centerLeft,
          Offset(origin.dx + w * 0.42, bounds.center.dy),
          [
            Colors.white.withValues(alpha: 0.30),
            Colors.white.withValues(alpha: 0),
          ],
        ),
    );
    // The bright edge of the glass, strongest at the top.
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.042
        ..shader = ui.Gradient.linear(bounds.topCenter, bounds.bottomCenter, [
          Colors.white.withValues(alpha: 0.80),
          Colors.white.withValues(alpha: 0.22),
        ]),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(PillarsMarkPainter oldDelegate) =>
      !listEquals(oldDelegate.colours, colours) ||
      oldDelegate.finish != finish ||
      oldDelegate.glow != glow ||
      !listEquals(oldDelegate.rise, rise);
}
