import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../brand.dart';
import '../courses/course_progress.dart';
import '../discover/taste_store.dart';
import '../l10n/l10n.dart';
import '../support/crisis_screen.dart';
import '../therapy/therapy_screen.dart';
import 'first_week_plan.dart';
import 'onboarding_ui.dart';
import 'plan_answers.dart';

/// How long after the onboarding check-in the first "How are things now?"
/// comes, and how long between the ones after that.
const firstRecheckAfter = Duration(days: 7);
const recheckEvery = Duration(days: 30);

/// How long "Not now" puts it off.
const recheckSnooze = Duration(days: 3);

/// Whether Home should ask again: a week after the onboarding answer, then
/// monthly. For people who onboarded before answers were timed, the week
/// counts from when the account was made.
bool recheckDue(
  PlanAnswers answers, {
  required DateTime accountCreated,
  required DateTime now,
  DateTime? snoozedUntil,
}) {
  if (snoozedUntil != null && now.isBefore(snoozedUntil)) return false;
  final since = answers.checkinAt ?? accountCreated;
  final gap = answers.checkinCount <= 1 ? firstRecheckAfter : recheckEvery;
  return now.difference(since) >= gap;
}

String _snoozeKey(String userId) => 'recheck.snoozed_until_$userId';

/// [recheckDue] for the signed-in person. Never throws.
Future<bool> recheckDueNow({DateTime? now}) async {
  final user = Supabase.instance.client.auth.currentUser;
  if (user == null) return false;
  final at = now ?? DateTime.now();
  DateTime? snoozed;
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_snoozeKey(user.id));
    snoozed = raw == null ? null : DateTime.tryParse(raw);
  } catch (_) {
    // Asked again; no harm done.
  }
  return recheckDue(
    PlanAnswers.current(user),
    accountCreated: DateTime.tryParse(user.createdAt) ?? at,
    now: at,
    snoozedUntil: snoozed,
  );
}

/// Saves a new check-in answer, and brings the plan up to date with it:
/// a course for the new answers is started unless one is already under
/// way with days done. Returns the plan for the new answers.
Future<FirstWeekPlan> applyCheckin(String checkin, {DateTime? now}) async {
  final at = now ?? DateTime.now();
  final user = Supabase.instance.client.auth.currentUser;
  await saveOnboardingAnswers(
    checkinMetadata(checkin, at, previous: user?.userMetadata),
  );
  final answers = PlanAnswers.current().copyWith(checkin: checkin);
  final plan = buildFirstWeekPlan(
    answers,
    now: at,
    taste: TasteStore.instance.current,
  );
  await CourseStore.instance.load();
  final active = CourseStore.instance.active;
  final busy = active != null && CourseStore.instance.of(active).started;
  if (plan.course case final course? when !busy) {
    await CourseStore.instance.enroll(course, now: at);
  }
  await saveOnboardingAnswers(plan.toMetadata());
  return plan;
}

/// Home's "How are things now?": the onboarding check-in asked again, so
/// the plan follows how someone is now rather than how they were on day
/// one. A hard answer is met with people, not more practice.
class RecheckCard extends StatefulWidget {
  const RecheckCard({super.key, required this.onDone});

  /// Answered (or put off): Home hides the card and looks again.
  final VoidCallback onDone;

  @override
  State<RecheckCard> createState() => _RecheckCardState();
}

class _RecheckCardState extends State<RecheckCard> {
  bool _saving = false;

  /// Set once answered with a hard answer: the card then offers support.
  bool _hard = false;

  static IconData _icon(String answer) => switch (answer) {
    'steady' => Icons.sentiment_satisfied_alt_rounded,
    'stressed' => Icons.sentiment_neutral_rounded,
    'struggling' => Icons.sentiment_dissatisfied_rounded,
    _ => Icons.sentiment_very_dissatisfied_rounded,
  };

  static String _label(AppLocalizations l10n, String answer) =>
      switch (answer) {
        'steady' => l10n.onboardingCheckinSteady,
        'stressed' => l10n.onboardingCheckinStressed,
        'struggling' => l10n.onboardingCheckinStruggling,
        _ => l10n.onboardingCheckinDarkPlace,
      };

  Future<void> _answer(String answer) async {
    final before = PlanAnswers.current().checkin;
    setState(() => _saving = true);
    Sentry.metrics.count(
      'checkin.recheck',
      1,
      attributes: {
        'from': SentryAttribute.string(before ?? 'none'),
        'to': SentryAttribute.string(answer),
      },
    );
    await applyCheckin(answer);
    if (!mounted) return;
    if (isHardCheckin(answer)) {
      setState(() {
        _saving = false;
        _hard = true;
      });
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.recheckThanks)));
    widget.onDone();
  }

  Future<void> _snooze() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _snoozeKey(user.id),
          DateTime.now().add(recheckSnooze).toIso8601String(),
        );
      } catch (_) {
        // Shown again next time; that's all.
      }
    }
    widget.onDone();
  }

  Widget _support(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.recheckHardTitle,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: c.ink,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.recheckHardBody,
          style: TextStyle(fontSize: 13.5, color: c.textMuted, height: 1.5),
        ),
        const SizedBox(height: 14),
        ElevatedButton.icon(
          onPressed: () => Navigator.of(context).push(TherapyScreen.route()),
          icon: const Icon(Icons.favorite_rounded, size: 18),
          label: Text(l10n.recheckTalkToSomeone),
        ),
        const SizedBox(height: 4),
        TextButton.icon(
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const CrisisScreen())),
          icon: const Icon(Icons.health_and_safety_outlined, size: 18),
          label: Text(l10n.recheckHelpNow),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: widget.onDone,
            child: Text(l10n.commonClose),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    // A Material, not a decorated box, so the answers' ink shows.
    return Material(
      color: c.tint(Pillars.yellow, 0.10),
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
        child: _hard
            ? _support(context)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.recheckTitle,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.recheckIntro,
                    style: TextStyle(
                      fontSize: 13,
                      color: c.textMuted,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final answer in checkinAnswers)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      enabled: !_saving,
                      leading: Icon(_icon(answer), color: c.ink),
                      title: Text(
                        _label(l10n, answer),
                        style: TextStyle(fontSize: 14.5, color: c.ink),
                      ),
                      onTap: () => _answer(answer),
                    ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _saving ? null : _snooze,
                      child: Text(l10n.recheckNotNow),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
