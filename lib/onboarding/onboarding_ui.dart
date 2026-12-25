import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../adaptive/icons.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../design/components.dart';
import '../design/tokens.dart';
import '../home/home_shell.dart';
import '../l10n/l10n.dart';
import '../notifications/notification_permission.dart';
import 'plan_answers.dart';

/// Shared layout for the first-run screens: the way back and the step dots
/// up top, scrollable content, and a pinned button area at the bottom.
class OnboardingScaffold extends StatelessWidget {
  const OnboardingScaffold({
    super.key,
    this.dismissible = false,
    this.back = false,
    this.step,
    required this.children,
    this.bottom,
  });

  /// 0-based step for the progress dots; null hides them.
  final int? step;
  final List<Widget> children;
  final Widget? bottom;

  /// Shows a close button. The first run has no way out by design, but
  /// the paywall is also reached from Settings and from upgrade sheets —
  /// and a screen you can only leave by picking "Free" is a trap.
  final bool dismissible;

  /// Shows a way back to the question before, to change an answer.
  final bool back;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final showBack = back && Navigator.of(context).canPop();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              children: [
                if (dismissible)
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8, right: 12),
                      child: IconButton(
                        icon: Icon(SysIcons.close),
                        color: c.textMuted,
                        tooltip: context.l10n.commonClose,
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                    ),
                  ),
                if (step != null || showBack)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      Space.page,
                      dismissible ? 0 : Space.m,
                      Space.page,
                      0,
                    ),
                    child: SizedBox(
                      height: 44,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (showBack)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: RoundIconButton(
                                icon: SysIcons.back,
                                tooltip: MaterialLocalizations.of(
                                  context,
                                ).backButtonTooltip,
                                onPressed: () => Navigator.of(context).maybePop(),
                              ),
                            ),
                          if (step != null) OnboardingDots(step: step!),
                        ],
                      ),
                    ),
                  ),
                // Text scrolled up fades out before it reaches the dots,
                // and down before the pinned button, rather than being
                // cut in half right against them.
                Expanded(
                  child: ScrollEdgeFade(
                    top: 20,
                    bottom: 16,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        Space.page,
                        Space.l,
                        Space.page,
                        Space.l,
                      ),
                      children: children,
                    ),
                  ),
                ),
                if (bottom != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Space.page,
                      Space.xs,
                      Space.page,
                      Space.xl,
                    ),
                    child: bottom,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The title and the line under it at the top of a first-run screen.
class OnboardingHeading extends StatelessWidget {
  const OnboardingHeading({
    super.key,
    required this.title,
    this.eyebrow,
    this.intro,
  });

  final String title;

  /// A small line above the title: the greeting on the first question.
  final String? eyebrow;
  final String? intro;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final t = context.type;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eyebrow != null) ...[
          Text(eyebrow!, style: t.label.copyWith(color: c.textMuted)),
          const SizedBox(height: Space.xs),
        ],
        Semantics(
          header: true,
          child: Text(title, style: t.display),
        ),
        if (intro != null) ...[
          const SizedBox(height: Space.s),
          Text(intro!, style: t.body.copyWith(color: c.textMuted)),
        ],
      ],
    );
  }
}

/// A tappable answer with a line of detail: one of a few, one picked.
class OnboardingChoiceCard extends StatelessWidget {
  const OnboardingChoiceCard({
    super.key,
    required this.title,
    required this.detail,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String detail;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final t = context.type;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? c.chip : c.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.card),
            side: BorderSide(
              color: selected ? c.ink : c.border,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.card),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.l,
                vertical: 14,
              ),
              child: Row(
                children: [
                  Icon(icon, size: 24, color: selected ? c.ink : c.textMuted),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: t.heading.copyWith(fontSize: 15)),
                        const SizedBox(height: 2),
                        Text(
                          detail,
                          style: t.caption.copyWith(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  if (selected) ...[
                    const SizedBox(width: Space.s),
                    Icon(SysIcons.check, size: 20, color: c.ink),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How many steps the dots show: how you are, your routine, your plan.
const onboardingSteps = 3;

/// Step progress: the step reached stretches into a pill, and the ones
/// behind it stay filled.
class OnboardingDots extends StatelessWidget {
  const OnboardingDots({super.key, required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    return Semantics(
      label: '${step + 1} / $onboardingSteps',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < onboardingSteps; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: i == step ? 26 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: i <= step ? c.ink : c.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// SharedPreferences mirror of `onboarding_complete`.
///
/// The authoritative copy lives in the user's auth metadata, but that write
/// can fail — and when it did, the user was sent back through onboarding
/// *and the paywall* on next launch, which is a terrible thing to do to
/// someone who just paid. This local flag is the safety net.
///
/// Keyed per user id, because two people can share a phone and the second
/// one still deserves their own first run.
SharedPreferences? _prefs;

String _onboardingKey(String userId) => 'onboarding_complete_$userId';

/// Loads the local flags once at startup so the check can stay synchronous
/// (every caller of [postAuthDestination] builds a widget).
Future<void> initOnboardingFlags() async {
  try {
    _prefs = await SharedPreferences.getInstance();
  } catch (_) {
    // Without it we simply fall back to the auth metadata.
  }
}

bool onboardingDoneLocally(String userId) =>
    _prefs?.getBool(_onboardingKey(userId)) ?? false;

/// Counts a step of onboarding reached, so the funnel shows where people
/// leave and whether the extra questions cost more than they bring.
void countOnboardingStep(String step, [Map<String, String> extra = const {}]) {
  Sentry.metrics.count('onboarding.step', 1, attributes: {
    'step': SentryAttribute.string(step),
    for (final e in extra.entries) e.key: SentryAttribute.string(e.value),
  });
}

/// Saves onboarding answers without navigating anywhere.
Future<void> saveOnboardingAnswers(Map<String, dynamic> data) async {
  try {
    await Supabase.instance.client.auth.updateUser(UserAttributes(data: data));
  } catch (_) {
    // Answers are a nice-to-have; never block on them.
  }
}

/// Marks onboarding finished (plus any answers worth keeping) on the
/// user's profile, then hands over to the home screen.
Future<void> completeOnboarding(
  BuildContext context,
  Map<String, dynamic> data,
) async {
  // Local first, so the flag survives even if the network write doesn't.
  final userId = Supabase.instance.client.auth.currentUser?.id;
  if (userId != null) {
    try {
      await (_prefs ??= await SharedPreferences.getInstance())
          .setBool(_onboardingKey(userId), true);
    } catch (_) {
      // Best effort.
    }
  }
  try {
    await Supabase.instance.client.auth.updateUser(
      UserAttributes(data: {'onboarding_complete': true, ...data}),
    );
  } catch (_) {
    // Covered by the local flag above.
  }
  // Straight into Today. The plan asked about the reminder, and with it
  // the phone asked about notifications; where the phone already allows
  // them, the reminder for the time they practise goes on now. Someone who
  // turned the reminder down is asked once by Home, for their sessions.
  if (await NotificationPermission.instance.isEnabled()) {
    await applyPracticeReminder(PlanAnswers.current());
  }
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const HomeShell()),
    (route) => false,
  );
}
