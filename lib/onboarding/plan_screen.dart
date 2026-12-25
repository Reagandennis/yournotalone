import 'package:flutter/material.dart';

import '../adaptive/message.dart';
import '../auth/auth_ui.dart';
import '../brand.dart';
import '../courses/course_progress.dart';
import '../discover/content_index.dart';
import '../discover/taste_store.dart';
import '../home/home_ui.dart';
import '../l10n/l10n.dart';
import '../support/crisis_screen.dart';
import 'first_week_plan.dart';
import 'onboarding_ui.dart';
import 'paywall_screen.dart';
import 'plan_answers.dart';

/// "Your first week": the plan built from everything they answered, shown
/// before the paywall so the paywall can sell *this*, and started for them
/// so Home opens on day 1.
///
/// Also opened from Settings → Your plan, to see the plan for the answers
/// as they are now and start it again.
class PlanScreen extends StatefulWidget {
  const PlanScreen({
    super.key,
    required this.answers,
    this.fromOnboarding = false,
    this.extraData = const {},
    this.now,
  });

  final PlanAnswers answers;

  /// The step before the paywall. From Settings, starting it goes back.
  final bool fromOnboarding;

  /// Answers from earlier steps, passed on to be saved with the rest.
  final Map<String, dynamic> extraData;

  /// For tests.
  final DateTime? now;

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen> {
  late final FirstWeekPlan _plan = buildFirstWeekPlan(
    widget.answers,
    now: widget.now ?? DateTime.now(),
    taste: TasteStore.instance.current,
  );
  bool _starting = false;

  Future<void> _start() async {
    setState(() => _starting = true);
    final plan = _plan;
    if (plan.course case final course?) {
      // Loaded first, so what's on the phone isn't read over the top of it.
      await CourseStore.instance.load();
      await CourseStore.instance.enroll(course);
    }
    await saveOnboardingAnswers(plan.toMetadata());
    countOnboardingStep('plan', {
      'plan': plan.course?.id ?? 'sessions',
      'focus': plan.focus?.name ?? 'none',
      'locked': '${plan.lockedCount}',
      'source': widget.fromOnboarding ? 'onboarding' : 'settings',
    });
    if (!mounted) return;
    if (!widget.fromOnboarding) {
      showAppMessage(context, context.l10n.planStarted);
      Navigator.of(context).pop(true);
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PaywallScreen(
          checkin: widget.answers.checkin ?? 'steady',
          fromOnboarding: true,
          source: 'onboarding',
          extraData: widget.extraData,
          plan: plan,
        ),
      ),
    );
    if (mounted) setState(() => _starting = false);
  }

  Widget _tag(IconData icon, String label, Color colour) {
    final c = context.brand;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: c.tint(colour, 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: c.accent(colour)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: c.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// One session in the plan: what it is and how long, a lock when it
  /// needs Premium, and "Start here" on the first.
  Widget _row(ContentItem item, {String? note}) {
    final c = context.brand;
    final l10n = context.l10n;
    final locked = item.premium && !isPremiumUser();
    final first = identical(item, _plan.first);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(
          color: first ? c.accent(item.accent) : c.border,
          width: first ? 1.6 : 1.2,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.tint(item.accent, 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(item.icon, size: 18, color: c.accent(item.accent)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  note ?? item.meta(l10n),
                  style: TextStyle(fontSize: 12.5, color: c.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (first)
            Text(
              l10n.planStartHere,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: c.accent(item.accent),
              ),
            )
          else if (locked)
            Icon(Icons.lock_outline_rounded, size: 18, color: c.textMuted),
        ],
      ),
    );
  }

  Widget _courseCard() {
    final c = context.brand;
    final l10n = context.l10n;
    final course = _plan.course!;
    final day1 = _plan.courseItems.first;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.tint(course.accent, 0.08),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(course.icon, size: 20, color: c.accent(course.accent)),
              const SizedBox(width: 8),
              Text(
                l10n.planYourCourse,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: c.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            course.title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            course.blurb,
            style: TextStyle(fontSize: 13.5, color: c.textMuted, height: 1.45),
          ),
          const SizedBox(height: 14),
          _row(day1, note: l10n.planCourseDayOne(course.days.first.note)),
          Text(
            l10n.planCourseThen(course.days.length),
            style: TextStyle(fontSize: 12.5, color: c.textMuted),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    final answers = widget.answers;
    final plan = _plan;
    final focus = plan.focus;
    return OnboardingScaffold(
      step: widget.fromOnboarding ? 4 : null,
      dismissible: !widget.fromOnboarding,
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Starting saves the plan to the account, which can take a few
          // seconds: the button spins rather than sitting grey.
          AuthSubmitButton(
            label: widget.fromOnboarding ? l10n.planStart : l10n.planUseThis,
            loading: _starting,
            onPressed: _start,
          ),
          if (answers.hardTime) ...[
            const SizedBox(height: 10),
            const CrisisFooter(),
          ],
        ],
      ),
      children: [
        Text(
          l10n.planTitle,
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
          answers.hardTime ? l10n.planIntroGentle : l10n.planIntro,
          style: TextStyle(fontSize: 14, color: c.textMuted, height: 1.55),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (focus != null) _tag(focus.icon, focus.label(l10n), focus.color),
            if (answers.time case final t?)
              _tag(
                Icons.timer_outlined,
                l10n.planTagMinutes(t.minutes),
                Pillars.blue,
              ),
            if (answers.practiceTime case final p?)
              _tag(p.icon, p.label(l10n), Pillars.yellow),
            if (answers.experience case final e?)
              _tag(Icons.eco_outlined, e.label(l10n), Pillars.red),
            if (answers.format case final f? when f != PracticeFormat.mix)
              _tag(f.icon, f.label(l10n), Pillars.blue),
          ],
        ),
        const SizedBox(height: 22),
        if (plan.course != null && plan.courseItems.isNotEmpty) ...[
          _courseCard(),
          const SizedBox(height: 22),
        ],
        if (plan.sessions.isNotEmpty) ...[
          Text(
            plan.course == null ? l10n.planSessionsTitle : l10n.planAlsoTitle,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
          const SizedBox(height: 10),
          for (final item in plan.sessions) _row(item),
        ],
        if (answers.hardTime) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.tint(Pillars.blue, 0.06),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              l10n.planGentleNote,
              style: TextStyle(fontSize: 13, color: c.ink, height: 1.5),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          l10n.planChangeLater,
          style: TextStyle(fontSize: 12.5, color: c.textMuted, height: 1.5),
        ),
      ],
    );
  }
}
