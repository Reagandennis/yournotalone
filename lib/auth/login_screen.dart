import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../adaptive/message.dart';
import '../brand.dart';
import '../l10n/l10n.dart';
import 'apple_auth.dart';
import 'apple_button.dart';
import 'auth_gate.dart';
import 'auth_memory.dart';
import 'auth_ui.dart';
import 'google_button.dart';
import 'reset_password_screen.dart';
import 'signup_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.initialEmail});

  /// Filled in on the way back from signing up, so the address isn't
  /// typed twice.
  final String? initialEmail;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  final _password = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      Sentry.metrics.count('auth.sign_in.email', 1);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => postAuthDestination()),
      );
    } catch (e) {
      if (!mounted) return;
      if (isEmailNotConfirmed(e)) {
        // The link may have expired or never arrived: a fresh one is a tap
        // away, not a dead end.
        final email = _email.text.trim();
        final messenger = AppMessenger.of(context);
        showAppMessage(
          context,
          authErrorMessage(context.l10n, e),
          actionLabel: context.l10n.authResendEmail,
          onAction: () =>
              resendConfirmationEmail(email, messenger: messenger),
          duration: const Duration(seconds: 10),
          replace: true,
        );
      } else {
        showAuthError(context, e);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Signing up, and back with the email they used there.
  Future<void> _signUp() async {
    final email = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const SignupScreen()),
    );
    if (email != null && email.isNotEmpty && mounted) _email.text = email;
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
            l10n.authNewHere,
            style: TextStyle(fontSize: 14, color: context.brand.textMuted),
          ),
          TextButton(
            onPressed: _signUp,
            child: Text(l10n.authCreateAnAccount),
          ),
        ],
      ),
      title: l10n.authLoginTitle,
      subtitle: l10n.authLoginSubtitle,
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthTextField(
                controller: _email,
                label: l10n.authEmail,
                icon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                validator: validateEmail,
              ),
              const SizedBox(height: 16),
              AuthTextField(
                controller: _password,
                label: l10n.authPassword,
                icon: Icons.lock_outline_rounded,
                isPassword: true,
                textInputAction: TextInputAction.done,
                validator: (v) =>
                    (v == null || v.isEmpty) ? l10n.authPasswordRequired : null,
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const ResetPasswordScreen(),
                    ),
                  ),
                  child: Text(l10n.authForgotPassword),
                ),
              ),
              const SizedBox(height: 18),
              AuthSubmitButton(
                label: l10n.authLogIn,
                loading: _loading,
                onPressed: _submit,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const AuthDivider(),
        const SizedBox(height: 24),
        if (AppleAuth.isSupported) ...[
          const AppleAuthButton(),
          const SizedBox(height: 12),
        ],
        const GoogleAuthButton(),
      ],
    );
  }
}
