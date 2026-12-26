import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'brand.dart';
import 'design/pillar_figure.dart';
import 'design/tokens.dart';
import 'l10n/l10n.dart';

/// Animated splash screen: the sun comes up, the four pillars rise in front
/// of it one after another, then the app's name and its promise fade in
/// above them. The welcome screen's picture, so that one leads into the
/// other.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.next});

  /// The screen to show once the intro finishes.
  final Widget next;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    _controller.forward();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        Future.delayed(const Duration(milliseconds: 600), _goToNext);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The first page after this one stands on these pictures.
    PillarFigure.precache(context);
  }

  void _goToNext() {
    if (!mounted) return;
    final navigator = Navigator.of(context);
    final own = ModalRoute.of(context)!;
    // Already taken off the stack (an expired session sent the app to
    // login while the intro played): nothing left to hand over to.
    if (!own.isActive) return;
    final next = PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 450),
      pageBuilder: (_, _, _) => widget.next,
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    );
    if (own.isCurrent) {
      navigator.pushReplacement(next);
    } else {
      // Something was pushed over the splash while it played — a
      // password-reset link opening the app does this. pushReplacement
      // would replace *that* screen, dropping the person into Home with
      // their old password. Swap out the splash underneath instead.
      navigator.replace(oldRoute: own, newRoute: next);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// How far the intro is through [begin]..[end] of its timeline, eased.
  double _phase(double begin, double end) => Curves.easeOutCubic.transform(
    ((_controller.value - begin) / (end - begin)).clamp(0.0, 1.0),
  );

  /// [child] rising from [offset] pixels below while fading in, during
  /// [begin]..[end] of the timeline.
  Widget _rising({
    required double begin,
    required double end,
    required double offset,
    required Widget child,
  }) {
    return AnimatedBuilder(
      animation: _controller,
      child: child,
      builder: (context, child) {
        final t = _phase(begin, end);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, offset * (1 - t)),
            child: child,
          ),
        );
      },
    );
  }

  /// Most of a phone's width — but not most of an iPad's, where it would
  /// be a poster, and never taller than the screen allows in landscape.
  static double _rowWidth(Size screen) {
    final width = math.min(screen.width * 0.8, 440.0);
    final height = PillarRow.heightOf(width);
    return width * math.min(1, screen.height * 0.38 / height);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final t = context.type;
    final sky = Sky.welcome(c);
    final screen = MediaQuery.sizeOf(context);
    final row = _rowWidth(screen);
    final figures = PillarRow.heightOf(row);
    // How much of the page shows below the pillars.
    final ground = screen.height * 0.12;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: c.systemOverlayStyle.copyWith(
        statusBarBrightness: Brightness.dark,
        statusBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: sky.ground,
        body: AnimatedBuilder(
          animation: _controller,
          builder: (context, words) => CustomPaint(
            painter: _SunrisePainter(
              sky,
              // Up behind them, a little ahead of the last one.
              radius: figures * 1.35 * _phase(0, 0.6),
              ground: ground + figures * 0.28,
              hill: ground + 14,
              page: c.background,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: Center(child: words)),
                Center(
                  child: PillarRow(
                    width: row,
                    // Red, blue, ink, yellow: each starts a beat after the
                    // one before.
                    rise: [
                      for (var i = 0; i < 4; i++)
                        _phase(i * 0.12, i * 0.12 + 0.38),
                    ],
                  ),
                ),
                SizedBox(height: ground),
              ],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _rising(
                      begin: 0.56,
                      end: 0.80,
                      offset: 24,
                      child: Text(
                        appName,
                        textAlign: TextAlign.center,
                        style: t.display.copyWith(fontSize: 40, color: sky.on),
                      ),
                    ),
                    const SizedBox(height: 6),
                    _rising(
                      begin: 0.70,
                      end: 0.96,
                      offset: 16,
                      child: Text(
                        context.l10n.brandTagline,
                        textAlign: TextAlign.center,
                        style: t.body.copyWith(fontSize: 17, color: sky.on),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The welcome screen's sky, with the sun [radius] big so far.
class _SunrisePainter extends CustomPainter {
  const _SunrisePainter(
    this.sky, {
    required this.radius,
    required this.ground,
    required this.hill,
    required this.page,
  });

  final Sky sky;
  final double radius;

  /// Heights over the foot of the screen: the middle of the sun, and the
  /// top of the hill.
  final double ground;
  final double hill;
  final Color page;

  @override
  void paint(Canvas canvas, Size size) {
    SkyPainter(sky, radius: radius, drop: ground).paint(canvas, size);
    canvas.save();
    canvas.translate(0, size.height - hill);
    HillPainter(page, 44).paint(canvas, Size(size.width, 44));
    canvas.restore();
    canvas.drawRect(
      Rect.fromLTRB(0, size.height - hill + 44, size.width, size.height),
      Paint()..color = page,
    );
  }

  @override
  bool shouldRepaint(_SunrisePainter oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.sky != sky ||
      oldDelegate.ground != ground ||
      oldDelegate.hill != hill ||
      oldDelegate.page != page;
}
