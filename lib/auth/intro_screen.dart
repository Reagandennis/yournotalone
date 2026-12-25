import 'package:flutter/material.dart';

import '../brand.dart';
import '../l10n/l10n.dart';
import 'apple_auth.dart';
import 'apple_button.dart';
import 'auth_ui.dart';
import 'google_button.dart';
import 'login_screen.dart';
import 'signup_screen.dart';

/// The first screen on a phone where nobody has signed in yet: what this
/// is, and a way in. It used to open on "Welcome back" and a login form,
/// greeting people who had never been here and hiding "Create an account"
/// in the footer.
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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AuthScaffold(
      footer: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            l10n.authHaveAccount,
            style: TextStyle(fontSize: 14, color: context.brand.textMuted),
          ),
          TextButton(
            onPressed: () => _logIn(context),
            child: Text(l10n.authLogIn),
          ),
        ],
      ),
      title: l10n.authIntroTitle,
      subtitle: l10n.authIntroSubtitle,
      children: [
        ElevatedButton(
          onPressed: () => _signUp(context),
          child: Text(l10n.authCreateAnAccount),
        ),
        const SizedBox(height: 24),
        const AuthDivider(),
        const SizedBox(height: 24),
        if (AppleAuth.isSupported) ...[
          const AppleAuthButton(),
          const SizedBox(height: 12),
        ],
        const GoogleAuthButton(),
        const SizedBox(height: 18),
        const SignupAgreement(),
      ],
    );
  }
}
