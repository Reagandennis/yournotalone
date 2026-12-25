import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../adaptive/sheets.dart';
import '../billing/pricing_copy.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../account/account_repository.dart';
import '../account/local_data.dart';
import '../adaptive/dialogs.dart';
import '../adaptive/icons.dart';
import '../adaptive/menus.dart';
import '../adaptive/message.dart';
import '../appearance.dart';
import '../auth/auth_redirect.dart';
import '../auth/auth_ui.dart';
import '../auth/google_auth.dart';
import '../backgrounds/background_strings.dart';
import '../backgrounds/calm_visuals.dart';
import '../auth/login_screen.dart';
import '../billing/purchases_service.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../care/care_dashboard_screen.dart';
import '../care/care_repository.dart';
import '../care/therapist_sessions_screen.dart';
import '../design/components.dart';
import '../design/gallery_screen.dart';
import '../engagement/engagement_service.dart';
import '../health/health_screen.dart';
import '../health/health_service.dart';
import '../l10n/l10n.dart';
import '../l10n/language_picker.dart';
import '../legal/legal_content.dart';
import '../notifications/session_notifications.dart';
import '../legal/legal_screen.dart';
import '../onboarding/paywall_screen.dart';
import '../profile/edit_profile_screen.dart';
import '../reminders/reminders_screen.dart';
import '../reminders/reminders_service.dart';
import '../sounds/sound_player.dart';
import 'home_ui.dart';
import '../privacy/app_lock.dart';
import '../privacy/lock_screens.dart';

/// Settings as the page behind the gear on the You tab.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const SettingsScreen());

  @override
  Widget build(BuildContext context) => Scaffold(
    // iPhone: the list runs to the foot of the screen under its own
    // padding, as it does everywhere else.
    body: SafeArea(
      bottom: !context.isCupertino,
      child: const SettingsTab(asPage: true),
    ),
  );
}

/// Settings: profile, plan, account, support, legal, and log out.
class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key, this.asPage = false});

  /// Opened as a page of its own, so it shows a way back, and leaves the
  /// care team's tools to the You tab it was opened from.
  final bool asPage;

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  Map<String, dynamic>? get _meta =>
      Supabase.instance.client.auth.currentUser?.userMetadata;

  Future<void> _openEditProfile(BuildContext context) async {
    await pushEditor<bool>(context, (_) => const EditProfileScreen());
    // Name or photo may have changed — re-read the auth metadata.
    if (mounted) setState(() {});
  }

  bool get _isPremium => isPremiumUser();

  final _careRoles = CareRepository().fetchRoles();

  Future<void> _manageSubscription(BuildContext context) async {
    if (!PurchasesService.instance.isConfigured) {
      showComingSoon(context, context.l10n.settingsSubscriptionManagement);
      return;
    }
    await PurchasesService.instance.presentCustomerCenter();
  }

  Future<void> _restorePurchases(BuildContext context) async {
    if (!PurchasesService.instance.isConfigured) {
      showComingSoon(context, context.l10n.settingsRestoringPurchases);
      return;
    }
    try {
      final pro = await PurchasesService.instance.restore();
      if (context.mounted) {
        showAppMessage(context, pro
                  ? context.l10n.settingsPremiumRestored
                  : context.l10n.settingsNoPurchasesFound);
      }
    } catch (e) {
      final message = purchaseErrorMessage(e);
      if (message != null && context.mounted) {
        showAppMessage(context, message);
      }
    }
  }

  Future<void> _sendPasswordReset(BuildContext context) async {
    final email = Supabase.instance.client.auth.currentUser?.email;
    if (email == null) return;
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email,
        redirectTo: authRedirectUrl,
      );
      if (context.mounted) {
        showAppMessage(context, context.l10n.settingsPasswordResetSent(email));
      }
    } catch (e) {
      if (context.mounted) showAuthError(context, e);
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await confirmAction(
      context,
      title: context.l10n.settingsLogOutTitle,
      body: context.l10n.settingsLogOutBody,
      cancelLabel: context.l10n.commonCancel,
      confirmLabel: context.l10n.settingsLogOut,
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    // A sleep sound or meditation left playing would carry on, on the lock
    // screen, for whoever signs in next on a shared phone.
    await stopAudioForSignOut();
    // While still signed in, so the server forgets this phone too.
    await SessionNotifications.instance.stop();
    // Drop the remembered Google account too, so the next sign-in offers the
    // picker instead of jumping straight back into the account just left.
    await GoogleAuth.signOut();
    await Supabase.instance.client.auth.signOut();
    if (!context.mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  /// Deleting the account: name what goes, make the user type DELETE, then
  /// carry it out and drop them back at the login screen. The privacy
  /// policy, the terms and the FAQ all promise this works — so it has to
  /// either finish or say plainly that it didn't.
  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = context.isCupertino
        ? await showCupertinoDialog<bool>(
            context: context,
            builder: (_) => const _DeleteAccountDialog(),
          )
        : await showDialog<bool>(
            context: context,
            builder: (_) => const _DeleteAccountDialog(),
          );
    if (confirmed != true || !context.mounted) return;

    showAppProgress(context, context.l10n.settingsDeleting);

    final userId = Supabase.instance.client.auth.currentUser?.id;
    try {
      await AccountRepository().deleteAccount();
    } on Object catch (e) {
      if (!context.mounted) return;
      Navigator.of(context).pop(); // the progress dialog
      showAppMessage(context, e is DeletionNotRecorded
                ? context.l10n.settingsDeleteNotRecorded
                : context.l10n.settingsDeleteFailed);
      return;
    }

    // Nothing of theirs stays on the phone either: what they wrote in the
    // tools, their reminders, their trial reminder.
    if (userId != null) LocalData.instance.forget(userId);
    unawaited(RemindersService.instance.cancelScheduled());
    // Their audio stops, and their session reminders and background checks
    // go (the server has already dropped this phone with the account).
    await stopAudioForSignOut();
    await SessionNotifications.instance.stop();
    unawaited(EngagementService.instance.signedOut());

    // The account is gone. Signing out now talks to a user that no longer
    // exists, so a failure here is expected and must not be reported as a
    // failed deletion.
    try {
      await GoogleAuth.signOut();
      await Supabase.instance.client.auth.signOut();
    } catch (_) {
      // Nothing to do — the session is dead either way.
    }

    if (!context.mounted) return;
    Navigator.of(context).pop(); // the progress dialog
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Widget _profileCard(BuildContext context) {
    final c = context.brand;
    final user = Supabase.instance.client.auth.currentUser;
    final name = (_meta?['full_name'] as String?)?.trim();
    final displayName = (name == null || name.isEmpty) ? context.l10n.settingsYourAccount : name;
    final initial = displayName.characters.first.toUpperCase();
    final avatarUrl = (_meta?['avatar_url'] as String?) ?? '';
    final initialAvatar = Center(
      child: Text(
        initial,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: c.blue,
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border, width: 1.2),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: c.tint(Pillars.blue, 0.08),
              shape: BoxShape.circle,
            ),
            child: avatarUrl.isEmpty
                ? initialAvatar
                : Image.network(
                    avatarUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => initialAvatar,
                  ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
                if (user?.email != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    user!.email!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: c.textMuted),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            onPressed: () => _openEditProfile(context),
            icon: Icon(SysIcons.edit, size: 20, color: c.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _planCard(BuildContext context) {
    final c = context.brand;
    final premium = _isPremium;
    final checkin = (_meta?['wellbeing_checkin'] as String?) ?? 'steady';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.tint(Pillars.yellow, 0.12),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: c.chip, shape: BoxShape.circle),
            child: Icon(
              Icons.workspace_premium_rounded,
              size: 22,
              color: c.yellow,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  premium ? context.l10n.settingsPremiumPlan : context.l10n.settingsFreePlan,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  premium
                      ? context.l10n.settingsPremiumTagline
                      : introOfferSentence,
                  style: TextStyle(fontSize: 12.5, color: c.textMuted),
                ),
              ],
            ),
          ),
          if (premium)
            TextButton(
              onPressed: () => _manageSubscription(context),
              child: Text(context.l10n.settingsManage),
            )
          else
            TextButton(
              onPressed: () => pushEditor<void>(
                context,
                (_) => PaywallScreen(checkin: checkin, source: 'settings'),
              ),
              child: Text(context.l10n.settingsUpgrade),
            ),
        ],
      ),
    );
  }

  /// For the care team and therapists only. Roles come from the server, so
  /// for everyone else this section never appears.
  Widget _careSection(BuildContext context) {
    return FutureBuilder<CareRoles>(
      future: _careRoles,
      builder: (context, snapshot) {
        final roles = snapshot.data ?? CareRoles.none;
        if (!roles.isAdmin && !roles.isTherapist) {
          return const SizedBox.shrink();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _group(context, context.l10n.settingsCareTeam, gap: 28, [
            if (roles.isAdmin)
              _row(
                context,
                Icons.space_dashboard_outlined,
                context.l10n.settingsCareDashboard,
                badge: Pillars.blue,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const CareDashboardScreen(),
                  ),
                ),
              ),
            if (roles.isTherapist)
              _row(
                context,
                Icons.video_call_outlined,
                context.l10n.settingsMyTherapySessions,
                badge: context.brand.green,
                onTap: () =>
                    Navigator.of(context).push(TherapistSessionsScreen.route()),
              ),
          ]),
        );
      },
    );
  }

  /// A settings row. [color] tints a warning row (log out, delete);
  /// [value] shows the current choice, as for Appearance. On iPhone it's
  /// an iOS list row, its icon white on a [badge] of that colour.
  Widget _row(
    BuildContext context,
    IconData icon,
    String label, {
    VoidCallback? onTap,
    Color? color,
    String? value,
    Color? badge,
  }) {
    final c = context.brand;
    if (context.isCupertino) {
      // Log out and delete: red words alone, as iOS shows them.
      final warning = color != null;
      return CupertinoListTile(
        leading: warning ? null : _badge(icon, badge),
        title: Text(label, style: TextStyle(color: color ?? c.ink)),
        additionalInfo: value == null
            ? null
            : ConstrainedBox(
                // Shortened rather than squeezing the label, with large
                // text or a long choice.
                constraints: BoxConstraints(
                  maxWidth: min(MediaQuery.sizeOf(context).width * 0.38, 180),
                ),
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.textMuted),
                ),
              ),
        trailing: warning ? null : const CupertinoListTileChevron(),
        onTap: onTap ?? () => showComingSoon(context, label),
      );
    }
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap ?? () => showComingSoon(context, label),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 21, color: color ?? c.textMuted),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontSize: 14.5, color: color ?? c.ink),
              ),
            ),
            if (value != null) ...[
              const SizedBox(width: 12),
              // Not flexible: as a Flexible a short value ("Bedtime") took
              // only its own width and left the rest of its half empty
              // after the chevron, so chevrons wandered from row to row.
              // Capped instead, and shortened rather than pushed off the
              // edge on a small phone with large text; the label takes
              // whatever is left.
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: min(MediaQuery.sizeOf(context).width * 0.42, 220),
                ),
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: TextStyle(fontSize: 13, color: c.textMuted),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Icon(SysIcons.forward, size: 14, color: c.border),
          ],
        ),
      ),
    );
  }

  /// iPhone: a row's icon, white on a rounded square of [color], as in
  /// the iPhone's own Settings.
  Widget _badge(IconData icon, Color? color) => Container(
    width: 28,
    height: 28,
    decoration: BoxDecoration(
      color: color ?? CupertinoColors.systemGrey,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Icon(icon, size: 18, color: Colors.white),
  );

  /// A titled group of [rows]: a label over them, [gap] below what came
  /// before, or on iPhone an iOS inset-grouped section.
  /// [hasLeading] is false for a group whose rows have no badge.
  List<Widget> _group(
    BuildContext context,
    String label,
    List<Widget> rows, {
    double gap = 22,
    bool hasLeading = true,
  }) {
    if (!context.isCupertino) {
      return [SizedBox(height: gap), _sectionLabel(label), ...rows];
    }
    final c = context.brand;
    return [
      CupertinoListSection.insetGrouped(
        header: Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w400,
            color: c.textMuted,
          ),
        ),
        margin: const EdgeInsets.only(bottom: 10),
        backgroundColor: Colors.transparent,
        decoration: BoxDecoration(color: c.card),
        separatorColor: c.border,
        hasLeading: hasLeading,
        children: rows,
      ),
    ];
  }

  /// Calm visuals on or off: a switch, since there's nothing to choose
  /// between. Off holds the backgrounds behind sounds and sessions still.
  Widget _calmVisualsRow(BuildContext context) {
    final c = context.brand;
    final setting = CalmVisualsSetting.instance;
    if (context.isCupertino) {
      return ListenableBuilder(
        listenable: setting,
        builder: (context, _) => MergeSemantics(
          child: CupertinoListTile(
            leading: _badge(Icons.blur_on_rounded, c.green),
            title: Text(
              BackgroundStrings.calmVisuals,
              style: TextStyle(color: c.ink),
            ),
            trailing: Switch.adaptive(
              value: setting.enabled,
              onChanged: setting.setEnabled,
            ),
            onTap: () => setting.setEnabled(!setting.enabled),
          ),
        ),
      );
    }
    return ListenableBuilder(
      listenable: setting,
      builder: (context, _) => MergeSemantics(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setting.setEnabled(!setting.enabled),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              children: [
                Icon(Icons.blur_on_rounded, size: 21, color: c.textMuted),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    BackgroundStrings.calmVisuals,
                    style: TextStyle(fontSize: 14.5, color: c.ink),
                  ),
                ),
                Switch.adaptive(
                  value: setting.enabled,
                  onChanged: setting.setEnabled,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Match my phone, Light or Dark. The app changes as soon as one is
  /// picked, so the sheet stays open long enough to see it.
  Future<void> _chooseAppearance(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => ValueListenableBuilder<ThemeMode>(
        valueListenable: AppearanceSetting.instance,
        builder: (sheetContext, current, _) {
          final c = sheetContext.brand;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Text(
                      sheetContext.l10n.settingsAppearance,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                  ),
                  for (final (mode, icon) in const [
                    (ThemeMode.system, Icons.brightness_auto_outlined),
                    (ThemeMode.light, Icons.light_mode_outlined),
                    (ThemeMode.dark, Icons.dark_mode_outlined),
                  ])
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      leading: Icon(icon, color: c.textMuted),
                      title: Text(
                        appearanceLabel(sheetContext.l10n, mode),
                        style: TextStyle(fontSize: 14.5, color: c.ink),
                      ),
                      subtitle: mode == ThemeMode.system
                          ? Text(
                              sheetContext.l10n.settingsAppearanceSystemHint,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: c.textMuted,
                              ),
                            )
                          : null,
                      trailing: mode == current
                          ? Icon(SysIcons.check, color: c.blue)
                          : null,
                      selected: mode == current,
                      onTap: () => AppearanceSetting.instance.choose(mode),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// The store page, where a review can be written: the store's own
  /// pop-up only comes at a good moment (lib/engagement/review_prompt.dart).
  Widget _sectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 4),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.8,
          color: context.brand.textMuted,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      PremiumBuilder(builder: (context, _) => _buildContent(context));

  /// Wrapped by [PremiumBuilder] above, so this repaints the moment the
  /// entitlement changes — buying from inside the app used to leave the
  /// screen you bought from still locked.
  Widget _buildContent(BuildContext context) {
    final c = context.brand;
    // Side by side where there's room: you and your settings on the
    // left, help and the small print on the right.
    final columns = TwoColumns(
      first: [
        _profileCard(context),
        const SizedBox(height: 14),
        _planCard(context),
        if (!widget.asPage) _careSection(context),
        ..._group(context, context.l10n.settingsAccount, gap: 28, [
          _row(
            context,
            Icons.person_outline_rounded,
            context.l10n.settingsEditProfile,
            badge: Pillars.blue,
            onTap: () => _openEditProfile(context),
          ),
          _row(
            context,
            Icons.lock_outline_rounded,
            context.l10n.settingsChangePassword,
            onTap: () => _sendPasswordReset(context),
          ),
          _row(
            context,
            Icons.restore_rounded,
            context.l10n.settingsRestorePurchases,
            badge: context.brand.green,
            onTap: () => _restorePurchases(context),
          ),
        ]),
        ..._group(context, context.l10n.settingsPreferences, [
          _row(
            context,
            Icons.notifications_none_rounded,
            context.l10n.settingsReminders,
            badge: Pillars.red,
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const RemindersScreen())),
          ),
          ListenableBuilder(
            listenable: AppLock.instance,
            builder: (context, _) => _row(
              context,
              Icons.fingerprint_rounded,
              context.l10n.lockSettingsRow,
              badge: context.brand.green,
              value: lockStatusLabel(context.l10n),
              onTap: () => Navigator.of(context).push(AppLockScreen.route()),
            ),
          ),
          ListenableBuilder(
            listenable: HealthService.instance,
            builder: (context, _) => _row(
              context,
              Icons.favorite_border_rounded,
              HealthService.platformName,
              badge: Pillars.red,
              value: HealthService.instance.connected
                  ? context.l10n.healthStatusConnected
                  : context.l10n.healthStatusNotConnected,
              onTap: () => Navigator.of(context).push(HealthScreen.route()),
            ),
          ),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: AppearanceSetting.instance,
            builder: (context, mode, _) => context.isCupertino
                // iPhone: a pull-down menu; the app changes as one's
                // picked.
                ? ChoiceMenu<ThemeMode>(
                    choices: [
                      for (final m in ThemeMode.values)
                        ListChoice(
                          m,
                          appearanceLabel(context.l10n, m),
                          subtitle: m == ThemeMode.system
                              ? context.l10n.settingsAppearanceSystemHint
                              : null,
                        ),
                    ],
                    selected: mode,
                    onSelected: AppearanceSetting.instance.choose,
                    builder: (context, open) => _row(
                      context,
                      Icons.contrast_rounded,
                      context.l10n.settingsAppearance,
                      badge: Pillars.blue,
                      value: appearanceLabel(context.l10n, mode),
                      onTap: open,
                    ),
                  )
                : _row(
                    context,
                    Icons.contrast_rounded,
                    context.l10n.settingsAppearance,
                    value: appearanceLabel(context.l10n, mode),
                    onTap: () => _chooseAppearance(context),
                  ),
          ),
          ValueListenableBuilder<String?>(
            valueListenable: LocaleSetting.instance,
            builder: (context, tag, _) => _row(
              context,
              Icons.translate_rounded,
              context.l10n.languageTitle,
              value: languageSummary(context, tag),
              onTap: () => showLanguagePicker(context),
            ),
          ),
          _calmVisualsRow(context),
        ]),
      ],
      // Help, the plan and downloads are on You; what is left here is the
      // small print and the way out.
      second: [
        ..._group(context, context.l10n.settingsLegal, [
          _row(
            context,
            Icons.privacy_tip_outlined,
            context.l10n.settingsPrivacyPolicy,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => LegalScreen(doc: privacyPolicy)),
            ),
          ),
          _row(
            context,
            Icons.description_outlined,
            context.l10n.settingsTerms,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => LegalScreen(doc: termsOfService)),
            ),
          ),
        ]),
        ..._group(
          context,
          context.l10n.settingsAccountActions,
          hasLeading: false,
          [
            _row(
              context,
              SysIcons.logout,
              context.l10n.settingsLogOut,
              color: c.red,
              onTap: () => _confirmLogout(context),
            ),
            _row(
              context,
              SysIcons.delete,
              context.l10n.settingsDeleteAccount,
              color: c.red,
              onTap: () => _confirmDelete(context),
            ),
          ],
        ),
      ],
    );
    final footer = [
      const SizedBox(height: 30),
      const Center(child: PillarStripe(width: 90, height: 4)),
      const SizedBox(height: 10),
      Center(
        child: FutureBuilder<PackageInfo>(
          future: PackageInfo.fromPlatform(),
          builder: (context, snapshot) {
            final info = snapshot.data;
            final version = info == null
                ? ''
                : ' · v${info.version} (${info.buildNumber})';
            return Text(
              '$appName$version',
              style: TextStyle(fontSize: 12, color: c.textMuted),
            );
          },
        ),
      ),
      // For the people building the app: every shared piece on one screen.
      if (kDebugMode)
        Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const GalleryScreen()),
            ),
            child: const Text('Design gallery'),
          ),
        ),
    ];

    // iPhone: an iOS large title that shrinks into the bar on scroll, the
    // list running on under the tab bar.
    if (context.isCupertino) {
      return CustomScrollView(
        slivers: [
          CupertinoSliverNavigationBar(
            largeTitle: Text(context.l10n.settingsTitle),
            automaticallyImplyLeading: widget.asPage,
            previousPageTitle: widget.asPage ? context.l10n.shellTabYou : null,
            // Its own bar, not one shared with the page it came from.
            transitionBetweenRoutes: false,
            backgroundColor: c.background.withValues(alpha: 0.86),
            border: null,
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16,
              4,
              16,
              28 + MediaQuery.paddingOf(context).bottom,
            ),
            sliver: SliverList.list(children: [columns, ...footer]),
          ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
      children: [
        if (widget.asPage)
          PageHeader(title: context.l10n.settingsTitle, back: true)
        else ...[
          Text(
            context.l10n.settingsTitle,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w600,
              color: c.ink,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 12),
          const PillarStripe(),
        ],
        const SizedBox(height: 24),
        columns,
        ...footer,
      ],
    );
  }
}



/// Confirmation for deleting an account. It's a widget rather than an
/// inline builder so the text controller is disposed with the route — a
/// controller disposed while the dismiss animation is still running throws.
class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final armed = _controller.text.trim().toUpperCase() == 'DELETE';
    if (context.isCupertino) {
      return CupertinoAlertDialog(
        title: Text(context.l10n.settingsDeleteTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.l10n.settingsDeleteBody),
            const SizedBox(height: 12),
            CupertinoTextField(
              controller: _controller,
              autocorrect: false,
              placeholder: context.l10n.settingsTypeToConfirm('DELETE'),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.settingsKeepAccount),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: armed ? () => Navigator.of(context).pop(true) : null,
            child: Text(context.l10n.settingsDeleteForGood),
          ),
        ],
      );
    }
    return AlertDialog(
      title: Text(context.l10n.settingsDeleteTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.settingsDeleteBody),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: context.l10n.settingsTypeToConfirm('DELETE'),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(context.l10n.settingsKeepAccount),
        ),
        TextButton(
          onPressed: armed ? () => Navigator.of(context).pop(true) : null,
          style: TextButton.styleFrom(foregroundColor: context.brand.red),
          child: Text(context.l10n.settingsDeleteForGood),
        ),
      ],
    );
  }
}

/// Stops whatever is playing before someone signs out or deletes their
/// account. Never fails: signing out mustn't hang on the audio.
Future<void> stopAudioForSignOut() async {
  // The loop and the meditation voice guide play on separate engines.
  try {
    await Future.wait([
      SoundPlayer.instance.stop(),
      SoundPlayer.instance.stopNarration(),
    ]).timeout(const Duration(seconds: 3));
  } catch (e) {
    debugPrint('Couldn\'t stop audio: $e');
  }
}
