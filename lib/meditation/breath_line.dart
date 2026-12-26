import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'meditation_catalog.dart';

/// A breathing rhythm drawn as the breath itself: up as the lungs fill,
/// level through a hold, down as they empty. Each pattern has its own
/// shape, the way each sound has its own wave.
class BreathLinePainter extends CustomPainter {
  const BreathLinePainter({
    required this.pattern,
    required this.color,
    this.stroke = 1.8,
    this.minWidth = 0,
  });

  final BreathPattern pattern;
  final Color color;
  final double stroke;

  /// Narrower than this and nothing is drawn: a line squeezed that far is
  /// a scribble.
  final double minWidth;

  /// The width two breaths need to read as two.
  static const _roomForTwo = 72.0;

  @override
  void paint(Canvas canvas, Size size) {
    final cycle = pattern.cycleSeconds;
    if (size.width < minWidth || cycle <= 0) return;
    final breaths = size.width >= _roomForTwo ? 2 : 1;
    final perSecond = size.width / (cycle * breaths);
    final reach = math.min(size.height * 0.16, 10.0);
    final empty = size.height / 2 + reach;
    final full = size.height / 2 - reach;
    final path = Path()..moveTo(0, empty);
    var x = 0.0;

    // Eased at both ends, as a breath is.
    void move(int seconds, double from, double to) {
      if (seconds <= 0) return;
      const steps = 12;
      final width = seconds * perSecond;
      for (var i = 1; i <= steps; i++) {
        final f = i / steps;
        final eased = (1 - math.cos(math.pi * f)) / 2;
        path.lineTo(x + width * f, from + (to - from) * eased);
      }
      x += width;
    }

    void hold(int seconds, double at) {
      if (seconds <= 0) return;
      x += seconds * perSecond;
      path.lineTo(x, at);
    }

    for (var i = 0; i < breaths; i++) {
      move(pattern.inhale, empty, full);
      hold(pattern.holdIn, full);
      move(pattern.exhale, full, empty);
      hold(pattern.holdOut, empty);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(BreathLinePainter old) =>
      old.pattern != pattern ||
      old.color != color ||
      old.stroke != stroke ||
      old.minWidth != minWidth;
}
