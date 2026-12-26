import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'brand.dart';
import 'design/pillar_figure.dart';
import 'design/pillars_mark.dart';
import 'l10n/l10n.dart';

/// Animated splash screen: the four pillars rise into place one after
/// another, then the app's name and its promise fade in beneath them.
///
/// Drawn in code from the same mark as the app icon (see [PillarsMark]),
/// so the picture someone taps on their home screen is the one that greets
/// them.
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

  /// Most of a phone's width, as designed — but not most of an iPad's,
  /// where it would be a poster, and never taller than the screen allows
  /// in landscape.
  static double _markHeight(Size screen) => math.min(
    math.min(screen.width * 0.66, 330) / PillarsMark.aspect,
    screen.height * 0.34,
  );

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final height = _markHeight(MediaQuery.sizeOf(context));
    return Scaffold(
      backgroundColor: c.background,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => PillarsMark(
                  height: height,
                  finish: MarkFinish.glass,
                  // Red, blue, ink, yellow: each starts a beat after the
                  // one before.
                  rise: [
                    for (var i = 0; i < 4; i++)
                      _phase(i * 0.12, i * 0.12 + 0.38),
                  ],
                ),
              ),
              SizedBox(height: height * 0.13),
              _rising(
                begin: 0.62,
                end: 0.86,
                offset: 24,
                child: Text(
                  appName,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                    color: c.ink,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              _rising(
                begin: 0.76,
                end: 1.00,
                offset: 16,
                child: Text(
                  context.l10n.brandTagline,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w500,
                    color: c.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
