import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../adaptive/message.dart';
import '../brand.dart';
import '../l10n/l10n.dart';
import '../legal/legal_content.dart';
import '../legal/legal_screen.dart';
import 'apple_auth.dart';
import 'apple_button.dart';
import 'auth_gate.dart';
import 'auth_memory.dart';
import 'auth_redirect.dart';
import 'auth_ui.dart';
import 'google_button.dart';

/// Making an account. Leaving it for the login screen ("Back to log in",
/// "Log in") pops with the email typed here, possibly empty, so it needn't
/// be typed twice; going back any other way pops with null.
class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  bool _awaitingConfirm = false;
  bool _resending = false;

  /// Seconds until another confirmation email may be asked for.
  int _cooldown = 0;
  Timer? _cooldownTimer;
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    // When the confirmation link reopens the app on this device, the deep
    // link signs the user in — skip the "come back and log in" step.
    _authSub =
        Supabase.instance.client.auth.onAuthStateChange.listen((state) {
      if (!mounted || !_awaitingConfirm) return;
      if (state.event == AuthChangeEvent.signedIn && state.session != null) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => postAuthDestination()),
          (route) => false,
        );
      }
    }, onError: (Object e) => debugPrint('Auth stream error: $e'));
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _cooldownTimer?.cancel();
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  /// Supabase sends another email only once a minute: a countdown on the
  /// button says so, rather than an error for asking too soon.
  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _cooldown = 60);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _cooldown <= 1) {
        timer.cancel();
        if (mounted) setState(() => _cooldown = 0);
        return;
      }
      setState(() => _cooldown--);
    });
  }

  Future<void> _resend() async {
    setState(() => _resending = true);
    final sent = await resendConfirmationEmail(
      _email.text.trim(),
      messenger: AppMessenger.of(context),
    );
    if (!mounted) return;
    setState(() => _resending = false);
    if (sent) _startCooldown();
  }

  /// Back to the login screen, taking the email along.
  void _toLogin() => Navigator.of(context).maybePop(_email.text.trim());

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final res = await Supabase.instance.client.auth.signUp(
        email: _email.text.trim(),
        password: _password.text,
        data: {'full_name': _name.text.trim()},
        emailRedirectTo: authRedirectUrl,
      );
      Sentry.metrics.count('auth.sign_up.email', 1);
      if (!mounted) return;
      if (res.session != null) {
        // The login screen this was opened from goes too: back from Home
        // mustn't lead to "Welcome back" while signed in.
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => postAuthDestination()),
          (route) => false,
        );
      } else if (res.user?.identities?.isEmpty ?? false) {
        // An account with this email already exists (made with Google,
        // Apple or a password). Supabase doesn't say so, to not reveal who
        // has an account, and sends no email — so waiting for one would be
        // waiting forever.
        showAuthError(
          context,
          const AuthException('User already registered', code: 'user_already_exists'),
        );
      } else {
        // Email confirmation is on: the account exists but needs verifying.
        // Remembered, so a link that fails later can offer a fresh one.
        unawaited(rememberPendingConfirmation(_email.text.trim()));
        setState(() => _awaitingConfirm = true);
        _startCooldown();
      }
    } catch (e) {
      if (mounted) showAuthError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    if (_awaitingConfirm) {
      return AuthScaffold(
        title: l10n.authConfirmEmailTitle,
        subtitle: l10n.authConfirmEmailSubtitle,
        children: [
          Center(
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: c.tint(Pillars.blue, 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.mark_email_unread_outlined,
                size: 40,
                color: c.blue,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Center(
            child: Text(
              _email.text.trim(),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: c.ink,
              ),
            ),
          ),
          const SizedBox(height: 30),
          ElevatedButton(
            onPressed: _toLogin,
            child: Text(l10n.authBackToLogIn),
          ),
          const SizedBox(height: 8),
          // Nothing arrived, it went to spam, or the link ran out: before
          // this, there was no way to get another one.
          TextButton(
            onPressed: _cooldown > 0 || _resending ? null : _resend,
            child: Text(
              _cooldown > 0
                  ? l10n.authResendEmailIn(_cooldown)
                  : l10n.authResendEmail,
            ),
          ),
        ],
      );
    }

    return AuthScaffold(
      footer: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            l10n.authHaveAccount,
            style: TextStyle(fontSize: 15, color: c.textMuted),
          ),
          TextButton(
            onPressed: _toLogin,
            child: Text(l10n.authLogIn),
          ),
        ],
      ),
      title: l10n.authSignupTitle,
      subtitle: l10n.authSignupSubtitle,
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthTextField(
                controller: _name,
                label: l10n.authFullName,
                icon: Icons.person_outline_rounded,
                keyboardType: TextInputType.name,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? l10n.authNameRequired
                    : null,
              ),
              const SizedBox(height: 16),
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
                validator: validatePassword,
              ),
              const SizedBox(height: 16),
              AuthTextField(
                controller: _confirm,
                label: l10n.authConfirmPassword,
                icon: Icons.lock_outline_rounded,
                isPassword: true,
                textInputAction: TextInputAction.done,
                validator: (v) =>
                    v != _password.text ? l10n.authPasswordsDontMatch : null,
              ),
              const SizedBox(height: 26),
              AuthSubmitButton(
                label: l10n.authCreateAccount,
                loading: _loading,
                onPressed: _submit,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const AuthDivider(),
        const SizedBox(height: 24),
        // Placed above the legal notice on purpose: signing up through
        // Apple or Google is still creating an account, so the same terms
        // apply.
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

/// "By creating an account you agree to our Terms of Service and Privacy
/// Policy.", with the two documents as links wherever the language puts
/// them in the sentence. Under every way of making an account, Apple and
/// Google included: signing up through them is still making one.
class SignupAgreement extends StatefulWidget {
  const SignupAgreement({super.key});

  @override
  State<SignupAgreement> createState() => _SignupAgreementState();
}

class _SignupAgreementState extends State<SignupAgreement> {
  late final _termsTap = TapGestureRecognizer()
    ..onTap = () => _open(termsOfService);
  late final _privacyTap = TapGestureRecognizer()
    ..onTap = () => _open(privacyPolicy);

  void _open(LegalDoc doc) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => LegalScreen(doc: doc)),
    );
  }

  @override
  void dispose() {
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    const termsMark = '\u0001', privacyMark = '\u0002';
    final sentence = l10n.authSignupAgreement(termsMark, privacyMark);
    final link = TextStyle(fontWeight: FontWeight.w600, color: c.blue);
    final spans = <InlineSpan>[];
    final parts = sentence.split(RegExp('(?=[$termsMark$privacyMark])|'
        '(?<=[$termsMark$privacyMark])'));
    for (final part in parts) {
      if (part == termsMark) {
        spans.add(TextSpan(
          text: l10n.authTermsOfService,
          recognizer: _termsTap,
          style: link,
        ));
      } else if (part == privacyMark) {
        spans.add(TextSpan(
          text: l10n.authPrivacyPolicy,
          recognizer: _privacyTap,
          style: link,
        ));
      } else if (part.isNotEmpty) {
        spans.add(TextSpan(text: part));
      }
    }
    return Text.rich(
      TextSpan(children: spans),
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 12, color: c.textMuted, height: 1.5),
    );
  }
}
