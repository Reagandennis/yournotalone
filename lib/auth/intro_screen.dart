import 'package:flutter/material.dart';

import '../brand.dart';
import '../brand_layout.dart';
import '../design/illustration.dart';
import '../design/pillars_mark.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import '../support/crisis_screen.dart';
import 'apple_auth.dart';
import 'apple_button.dart';
import 'google_button.dart';
import 'login_screen.dart';
import 'signup_screen.dart';

/// The first screen on a phone where nobody has signed in yet: what this
/// is, in three drawings, and every way in. It stands where three screens
/// used to: the old intro, a welcome and a list of features.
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

  Widget _promise(BuildContext context, Scene scene, String title, String body) {
    final t = context.type;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.l),
      child: Row(
        children: [
          ExcludeSemantics(child: SceneArt(scene, size: 60)),
          const SizedBox(width: Space.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.heading.copyWith(fontSize: 17)),
                const SizedBox(height: 2),
                Text(body, style: t.caption.copyWith(fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    return Scaffold(
      bottomNavigationBar: SafeArea(
        top: false,
        child: ReadableWidth(
          maxWidth: 440,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.s),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  l10n.authHaveAccount,
                  style: t.label.copyWith(fontSize: 15, color: c.textMuted),
                ),
                TextButton(
                  onPressed: () => _logIn(context),
                  child: Text(l10n.authLogIn),
                ),
              ],
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ScrollEdgeFade(
              bottom: 28,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  Space.page,
                  Space.xl,
                  Space.page,
                  Space.xl,
                ),
                children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: PillarsMark(height: 64),
                  ),
                  const SizedBox(height: Space.l),
                  Semantics(
                    header: true,
                    child: Text(l10n.authIntroTitle, style: t.display),
                  ),
                  const SizedBox(height: Space.xs),
                  Text(
                    l10n.brandTagline,
                    style: t.heading.copyWith(color: c.textMuted),
                  ),
                  const SizedBox(height: Space.m),
                  const PillarStripe(),
                  const SizedBox(height: Space.xl),
                  _promise(
                    context,
                    Scene.today,
                    l10n.introPromiseDailyTitle,
                    l10n.introPromiseDailyBody,
                  ),
                  _promise(
                    context,
                    Scene.meditate,
                    l10n.introPromiseToolsTitle,
                    l10n.introPromiseToolsBody,
                  ),
                  _promise(
                    context,
                    Scene.therapy,
                    l10n.introPromisePeopleTitle,
                    l10n.introPromisePeopleBody,
                  ),
                  const SizedBox(height: Space.s),
                  ElevatedButton(
                    onPressed: () => _signUp(context),
                    child: Text(l10n.authCreateAnAccount),
                  ),
                  const SizedBox(height: Space.m),
                  if (AppleAuth.isSupported) ...[
                    const AppleAuthButton(),
                    const SizedBox(height: Space.m),
                  ],
                  const GoogleAuthButton(),
                  const SizedBox(height: Space.m),
                  Text(
                    l10n.introFree,
                    textAlign: TextAlign.center,
                    style: t.caption.copyWith(color: c.textMuted),
                  ),
                  const SizedBox(height: Space.xs),
                  const SignupAgreement(),
                  // Crisis numbers need no account.
                  const SizedBox(height: Space.l),
                  const CrisisFooter(offerBooking: false),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
