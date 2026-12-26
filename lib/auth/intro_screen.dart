import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../brand.dart';
import '../brand_layout.dart';
import '../design/components.dart';
import '../design/pillar_figure.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import '../support/crisis_screen.dart';
import 'login_screen.dart';
import 'signup_screen.dart';

/// The first screen on a phone where nobody has signed in yet: the four
/// pillars in front of the sun, one line about what this is, and two ways
/// on. Apple, Google and email are all on the page each of them opens.
class IntroScreen extends StatelessWidget {
  const IntroScreen({super.key});

  Future<void> _signUp(BuildContext context) async {
    final email = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => const SignupScreen()));
    // Null when they just went back; otherwise they asked for the login
    // screen ("Back to log in", "Log in"), with the email they used.
    if (email != null && context.mounted) _logIn(context, email);
  }

  void _logIn(BuildContext context, [String? email]) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LoginScreen(
          initialEmail: email == null || email.isEmpty ? null : email,
        ),
      ),
    );
  }

  /// All four, in logo order, shoulder to shoulder.
  Widget _pillars(double width) {
    const gap = 6.0;
    final each = (width - 3 * gap) / 4;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final pillar in Pillar.values) ...[
          if (pillar.index > 0) const SizedBox(width: gap),
          PillarFigure(pillar, width: each),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    final sky = Sky.welcome(c);
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final tablet = size.shortestSide >= 600;
    // Four across a phone; on a tablet, or a short window, no taller than
    // leaves room for the words.
    final row = [
      size.width - 2 * Space.page,
      tablet ? 560.0 : 480.0,
      size.height * 0.62,
    ].reduce((a, b) => a < b ? a : b);
    final figures = (row - 18) / 4 * PillarFigure.aspect;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: c.systemOverlayStyle.copyWith(
        statusBarBrightness: sky.isDark ? Brightness.dark : Brightness.light,
        statusBarIconBrightness: sky.isDark
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarColor: c.background,
      ),
      child: Scaffold(
        body: FlexibleColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: sky.ground,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  Space.page,
                  padding.top + (tablet ? size.height * 0.10 : Space.xl),
                  Space.page,
                  Space.m,
                ),
                child: Column(
                  children: [
                    Text(appName, style: t.heading.copyWith(color: sky.on)),
                    const SizedBox(height: Space.m),
                    ReadableWidth(
                      maxWidth: tablet ? 640 : 440,
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.brandTagline,
                          textAlign: TextAlign.center,
                          style: t.display.copyWith(
                            fontSize: tablet ? 64 : 40,
                            height: 1.05,
                            color: sky.on,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.m),
                    ReadableWidth(
                      maxWidth: tablet ? 480 : 320,
                      child: Text(
                        l10n.introPromiseDailyBody,
                        textAlign: TextAlign.center,
                        style: t.body.copyWith(
                          fontSize: tablet ? 22 : 15,
                          color: sky.on,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: CustomPaint(
                painter: SkyPainter(
                  sky,
                  // The sun comes up behind the pillars, wider than the
                  // screen on a phone.
                  radius: (size.width * 0.78).clamp(220.0, figures * 1.75),
                  drop: figures * 0.28,
                  within: true,
                  hill: c.background,
                ),
                child: Padding(
                  padding: const EdgeInsets.only(top: Space.xxl, bottom: 26),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: _pillars(row),
                  ),
                ),
              ),
            ),
            ColoredBox(
              color: c.background,
              child: ReadableWidth(
                maxWidth: 440,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    Space.page,
                    Space.s,
                    Space.page,
                    Space.s + padding.bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PillButton(
                        label: l10n.introGetStarted,
                        expand: true,
                        onPressed: () => _signUp(context),
                      ),
                      const SizedBox(height: Space.xs),
                      PillButton(
                        label: l10n.introHaveAccount,
                        kind: PillButtonKind.quiet,
                        expand: true,
                        onPressed: () => _logIn(context),
                      ),
                      // Crisis numbers need no account.
                      const CrisisFooter(offerBooking: false),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
