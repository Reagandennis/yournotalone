import 'dart:async';

import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../adaptive/message.dart';
import '../l10n/l10n.dart';
import 'auth_redirect.dart';
import 'auth_ui.dart';

/// What the phone remembers about signing in that belongs to no one
/// account (so it isn't among LocalData's personal keys): whether anyone
/// has signed in here before, and the address still waiting for its
/// confirmation link.
SharedPreferences? _prefs;

const _signedInBeforeKey = 'auth.signed_in_before';
const _pendingEmailKey = 'auth.pending_confirmation_email';

/// Loads the flags once at startup so [signedInBeforeHere] can stay
/// synchronous: the auth gate decides with it while building.
Future<void> initAuthMemory() async {
  try {
    _prefs = await SharedPreferences.getInstance();
  } catch (_) {
    // Without it the app opens on the login screen, as it always did.
  }
}

/// Whether anyone has signed in on this phone before. "Welcome back" is
/// for them; someone opening the app for the first time is greeted, and
/// asked to make an account rather than log into one they don't have.
bool signedInBeforeHere() {
  final prefs = _prefs;
  if (prefs == null) return true;
  return prefs.getBool(_signedInBeforeKey) ??
      // From before this flag: someone finished onboarding on this phone.
      prefs.getKeys().any((k) => k.startsWith('onboarding_complete_'));
}

/// Someone is signed in: signed out, the app now opens on the login
/// screen, and no confirmation is waiting any more.
void markSignedInHere() {
  final prefs = _prefs;
  if (prefs == null) return;
  if (prefs.getBool(_signedInBeforeKey) != true) {
    unawaited(prefs.setBool(_signedInBeforeKey, true));
  }
  if (prefs.containsKey(_pendingEmailKey)) {
    unawaited(prefs.remove(_pendingEmailKey));
  }
}

/// Remembers [email] as waiting for its confirmation link, so a link that
/// fails later (expired, or replaced by a newer one) can offer to send a
/// fresh one without asking for the address again.
Future<void> rememberPendingConfirmation(String email) async {
  try {
    final prefs = _prefs ??= await SharedPreferences.getInstance();
    await prefs.setString(_pendingEmailKey, email);
  } catch (_) {
    // Only the shortcut is lost: the sign-up screen can still resend.
  }
}

/// The address waiting for its confirmation link on this phone, if any.
String? pendingConfirmationEmail() => _prefs?.getString(_pendingEmailKey);

/// Sends the sign-up confirmation email to [email] again, and says how it
/// went through [messenger] (by default the app's own). True when sent.
///
/// Before this there was no way to get a second email: a link that had
/// expired, or that went to spam, was the end of signing up.
Future<bool> resendConfirmationEmail(
  String email, {
  AppMessenger? messenger,
}) async {
  final l10n = currentL10n();
  final say = messenger ?? AppMessenger.root();
  try {
    await Supabase.instance.client.auth.resend(
      type: OtpType.signup,
      email: email,
      emailRedirectTo: authRedirectUrl,
    );
    Sentry.metrics.count('auth.confirmation_resent', 1);
    unawaited(rememberPendingConfirmation(email));
    say?.show(l10n.authConfirmResent(email), replace: true);
    return true;
  } catch (e) {
    say?.show(authErrorMessage(l10n, e), replace: true);
    return false;
  }
}
