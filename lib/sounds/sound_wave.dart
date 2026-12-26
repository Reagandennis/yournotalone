import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'sounds_catalog.dart';

/// Layered travelling sine waves in one colour. Each sound has its own
/// frequency, speed, and height; crickets pulse. [energy] scales
/// everything down to a near-flat line when paused.
///
/// Held still it is the sound's picture on a tile: no two sounds draw the
/// same line.
class SoundWavePainter extends CustomPainter {
  const SoundWavePainter({
    required this.sound,
    required this.color,
    this.t = 0,
    this.energy = 1,
    this.stroke = 2.6,
    this.minWidth = 0,
  });

  /// Where in its travel the wave is, 0 to 1.
  final double t;
  final Sound sound;
  final double energy;

  /// The line's colour, resolved for the mode.
  final Color color;

  /// The thickest of the three lines.
  final double stroke;

  /// Narrower than this and nothing is drawn: a wave squeezed into a few
  /// points is a scribble.
  final double minWidth;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < minWidth) return;
    final mid = size.height / 2;
    final phase = t * 2 * math.pi;
    var amp = size.height * 0.42 * sound.waveHeight * energy;
    if (sound.pulse) {
      final throb = math.sin(phase * 6);
      amp *= 0.55 + 0.45 * throb * throb;
    }

    for (var layer = 0; layer < 3; layer++) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke * (1 - layer * 0.23)
        ..color = color.withValues(alpha: color.a * (0.55 - layer * 0.17));
      final freq = sound.waveFreq * (1 + layer * 0.35);
      final speed = sound.waveSpeed * (layer.isEven ? 1 : -1);
      final layerAmp = amp * (1 - layer * 0.28);
      final path = Path();
      for (double x = 0; x <= size.width; x += 3) {
        final u = x / size.width;
        final taper = math.sin(u * math.pi); // fade out at the edges
        final y =
            mid +
            layerAmp *
                taper *
                math.sin(u * freq * 2 * math.pi + phase * speed + layer);
        if (x == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(SoundWavePainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.energy != energy ||
      oldDelegate.sound != sound ||
      oldDelegate.color != color ||
      oldDelegate.stroke != stroke ||
      oldDelegate.minWidth != minWidth;
}
