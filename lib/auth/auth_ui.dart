import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../adaptive/icons.dart';
import '../adaptive/message.dart';
import '../adaptive/sheets.dart';
import '../adaptive/spinner.dart';
import '../brand.dart';
import '../design/pillars_mark.dart';
import '../brand_layout.dart';
import '../l10n/l10n.dart';
import '../support/crisis_screen.dart';

/// Layout shared by all auth screens: the pillars mark up top, a heading
/// underlined by the [PillarStripe], a muted subtitle, then the form.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
    this.footer,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  /// Pinned below the scrolling form, so it stays on screen however long
  /// the form runs — the link between logging in and signing up, which
  /// the Apple and Google buttons had pushed below the fold.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      bottomNavigationBar: footer == null
          ? null
          : SafeArea(
              top: false,
              // Lined up with the form above it on a tablet.
              child: ReadableWidth(
                maxWidth: 440,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 8),
                  child: footer,
                ),
              ),
            ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            // The form fades out above the pinned footer instead of the
            // last button being sliced in half against it.
            child: ScrollEdgeFade(
              bottom: footer == null ? 0 : 28,
              child: ListView(
              padding: const EdgeInsets.fromLTRB(28, 12, 28, 32),
              children: [
                SizedBox(
                  height: 44,
                  child: canPop
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: const BackChip(),
                        )
                      : null,
                ),
                const SizedBox(height: 4),
                Center(
                  child: const PillarsMark(height: 96),
                ),
                const SizedBox(height: 36),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                const PillarStripe(),
                const SizedBox(height: 16),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 14,
                    color: c.textMuted,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 30),
                ...children,
                // Crisis numbers need no account: someone signed out, or
                // who hasn't made one yet, can still reach them.
                const SizedBox(height: 20),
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

class BackChip extends StatelessWidget {
  const BackChip({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    if (context.isCupertino) {
      // In a sheet iOS closes with Cancel; on a page, the bare chevron.
      if (isEditorSheet(context)) {
        return CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          minimumSize: const Size(44, 44),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(
            context.l10n.commonCancel,
            style: const TextStyle(fontSize: 17),
          ),
        );
      }
      return Semantics(
        button: true,
        label: MaterialLocalizations.of(context).backButtonTooltip,
        excludeSemantics: true,
        child: CupertinoButton(
          padding: EdgeInsets.zero,
          minimumSize: const Size(44, 44),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Icon(CupertinoIcons.chevron_back, size: 26, color: c.ink),
        ),
      );
    }
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(color: c.border, width: 1.2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: () => Navigator.of(context).maybePop(),
        child: SizedBox(
          width: 42,
          height: 42,
          child: Icon(SysIcons.backIos,
              size: 17, color: c.ink),
        ),
      ),
    );
  }
}

/// Text field used across the auth forms; handles the password
/// show/hide toggle internally.
class AuthTextField extends StatefulWidget {
  const AuthTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    this.isPassword = false,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool isPassword;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final String? Function(String?)? validator;

  @override
  State<AuthTextField> createState() => _AuthTextFieldState();
}

class _AuthTextFieldState extends State<AuthTextField> {
  bool _obscured = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: widget.isPassword && _obscured,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      validator: widget.validator,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      style: TextStyle(
        fontSize: 15,
        color: context.brand.ink,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        labelText: widget.label,
        prefixIcon: Icon(widget.icon, size: 21),
        suffixIcon: widget.isPassword
            ? IconButton(
                onPressed: () => setState(() => _obscured = !_obscured),
                icon: Icon(
                  _obscured
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 21,
                ),
              )
            : null,
      ),
    );
  }
}

/// Full-width primary button that swaps its label for a spinner while a
/// request is in flight.
class AuthSubmitButton extends StatelessWidget {
  const AuthSubmitButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    return ElevatedButton(
      onPressed: loading ? null : onPressed,
      style: loading
          ? ElevatedButton.styleFrom(disabledBackgroundColor: c.ink)
          : null,
      child: loading
          ? SizedBox(
              width: 22,
              height: 22,
              child: AppSpinner(
                strokeWidth: 2.4,
                color: c.onInk,
              ),
            )
          : Text(label),
    );
  }
}

/// Hairline rule with a word set into it, separating the email form from the
/// Google button.
class AuthDivider extends StatelessWidget {
  const AuthDivider({super.key, this.label});

  /// Defaults to "or".
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final line = Expanded(child: Divider(color: c.border, height: 1));
    return Row(
      children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            label ?? context.l10n.authOr,
            style: TextStyle(
              fontSize: 13,
              color: c.textMuted,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        line,
      ],
    );
  }
}

/// Shows an auth failure as a snackbar, in plain words.
void showAuthError(BuildContext context, Object error) {
  showAppMessage(context, authErrorMessage(context.l10n, error), replace: true);
}

/// What to tell someone when signing in or up fails, in their language.
/// The server's own messages are English and sometimes technical ("Failed
/// host lookup: …" when offline), so the common ones are said in our words;
/// an unusual one is still shown as the server put it.
String authErrorMessage(AppLocalizations l10n, Object error) {
  if (error is AuthRetryableFetchException ||
      error is SocketException ||
      error is http.ClientException ||
      error is TimeoutException) {
    return l10n.authErrorOffline;
  }
  if (error is! AuthException) return l10n.authErrorGeneric;
  final code = error.code ?? '';
  final message = error.message.toLowerCase();
  if (code == 'invalid_credentials' ||
      message.contains('invalid login credentials')) {
    return l10n.authErrorInvalidCredentials;
  }
  if (isEmailNotConfirmed(error)) return l10n.authErrorEmailNotConfirmed;
  if (code == 'user_already_exists' ||
      code == 'email_exists' ||
      message.contains('already registered')) {
    return l10n.authErrorEmailTaken;
  }
  if (code.startsWith('over_') || error.statusCode == '429') {
    return l10n.authErrorTooManyTries;
  }
  if (error is AuthWeakPasswordException || code == 'weak_password') {
    return l10n.authErrorWeakPassword;
  }
  final status = int.tryParse(error.statusCode ?? '');
  if (status != null && status >= 500) return l10n.authErrorGeneric;
  return error.message;
}

/// Whether [error] is a sign-in refused because the address hasn't been
/// confirmed yet: then a fresh confirmation email is worth offering.
bool isEmailNotConfirmed(Object error) =>
    error is AuthException &&
    (error.code == 'email_not_confirmed' ||
        error.message.toLowerCase().contains('not confirmed'));

final _emailRe = RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]+$');

String? validateEmail(String? value) {
  final v = value?.trim() ?? '';
  if (v.isEmpty) return currentL10n().authEmailRequired;
  if (!_emailRe.hasMatch(v)) return currentL10n().authEmailInvalid;
  return null;
}

String? validatePassword(String? value) {
  final v = value ?? '';
  if (v.isEmpty) return currentL10n().authPasswordRequired;
  if (v.length < 8) return currentL10n().authPasswordTooShort(8);
  return null;
}
