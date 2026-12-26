import 'package:flutter/material.dart';

import '../adaptive/message.dart';
import '../auth/auth_ui.dart';
import '../brand.dart';
import '../courses/course_progress.dart';
import '../design/components.dart';
import '../design/content_look.dart';
import '../design/pillar_figure.dart';
import '../design/tokens.dart';
import '../discover/content_index.dart';
import '../discover/taste_store.dart';
import '../home/home_ui.dart';
import '../l10n/l10n.dart';
import '../notifications/notification_permission.dart';
import '../reminders/reminders_service.dart';
import '../support/crisis_screen.dart';
import 'first_week_plan.dart';
import 'onboarding_ui.dart';
import 'paywall_screen.dart';
import 'plan_answers.dart';

/// "Your first week": the plan built from everything they answered, shown
/// before the Premium offer so the offer can be about *this*, and started
/// for them so Today opens on day 1.
///
/// On the first run it also holds the two things that used to be screens
/// of their own: the daily reminder, with the phone's question about
/// notifications asked when the plan is started, and, for someone having
/// a hard time, the offer of a person.
///
/// Also opened from You → My plan, to see the plan for the answers as
/// they are now and start it again.
class PlanScreen extends StatefulWidget {
  const PlanScreen({
    super.key,
    required this.answers,
    this.fromOnboarding = false,
    this.extraData = const {},
    this.now,
    this.permission,
    this.reminders,
  });

  final PlanAnswers answers;

  /// The step before the Premium offer. From My plan, starting it goes
  /// back.
  final bool fromOnboarding;

  /// Answers from earlier steps, passed on to be saved with the rest.
  final Map<String, dynamic> extraData;

  /// For tests.
  final DateTime? now;
  final NotificationPermission? permission;
  final RemindersService? reminders;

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

  /// "Remind me at this time": on unless they turn it off, in plain sight.
  bool _remind = true;

  /// They'd like to hear about therapy; only asked of someone who said
  /// they're struggling.
  bool _wantsPeople = false;

  /// The reminder is offered on the first run, once a time was picked.
  bool get _offersReminder =>
      widget.fromOnboarding && widget.answers.practiceTime != null;

  bool get _offersPeople => widget.fromOnboarding && widget.answers.hardTime;

  Future<void> _start() async {
    setState(() => _starting = true);
    final plan = _plan;
    if (plan.course case final course?) {
      // Loaded first, so what's on the phone isn't read over the top of it.
      await CourseStore.instance.load();
      await CourseStore.instance.enroll(course);
    }
    await saveOnboardingAnswers({
      ...plan.toMetadata(),
      if (_offersReminder) practiceReminderKey: _remind,
    });
    countOnboardingStep('plan', {
      'plan': plan.course?.id ?? 'sessions',
      'focus': plan.focus?.name ?? 'none',
      'locked': '${plan.lockedCount}',
      'source': widget.fromOnboarding ? 'onboarding' : 'settings',
      if (_offersReminder) 'remind': '$_remind',
      if (_offersPeople) 'therapy': '$_wantsPeople',
    });
    if (!mounted) return;
    if (!widget.fromOnboarding) {
      showAppMessage(context, context.l10n.planStarted);
      Navigator.of(context).pop(true);
      return;
    }
    if (_offersReminder && _remind) await _turnOnReminder();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PaywallScreen(
          checkin: widget.answers.checkin ?? 'steady',
          fromOnboarding: true,
          source: 'onboarding',
          extraData: {
            ...widget.extraData,
            if (_offersPeople) 'therapy_interested': _wantsPeople,
          },
          plan: plan,
        ),
      ),
    );
    if (mounted) setState(() => _starting = false);
  }

  /// The phone asks about notifications here, once, with the reason on
  /// screen; a yes switches the reminder on. A no changes nothing else.
  Future<void> _turnOnReminder() async {
    final permission = widget.permission ?? NotificationPermission.instance;
    try {
      if (await permission.isEnabled() || await permission.request()) {
        await applyPracticeReminder(
          widget.answers.copyWith(practiceReminder: true),
          service: widget.reminders,
        );
      }
    } catch (e) {
      // Asking failed (the plugin didn't start): carry on, rather than
      // leave the plan spinning. Settings can ask again.
      debugPrint('Notification permission request failed: $e');
    }
  }

  /// The pillar the plan leans on. In a hard time never the laughing one.
  Pillar get _friend {
    final pillar = switch ((_plan.course, _plan.first)) {
      (final course?, _) => pillarOfNeed(course.need),
      (_, final first?) => pillarOf(first),
      _ => Pillar.meditate,
    };
    return widget.answers.hardTime && pillar == Pillar.wellbeing
        ? Pillar.meditate
        : pillar;
  }

  Widget _tag(IconData icon, String label) {
    final c = context.brand;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: c.chip,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: c.ink),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: context.type.caption.copyWith(
                color: c.ink,
                fontWeight: FontWeight.w600,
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
    final t = context.type;
    final l10n = context.l10n;
    final locked = item.premium && !isPremiumUser();
    final first = identical(item, _plan.first);
    return Container(
      margin: const EdgeInsets.only(bottom: Space.s),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(
          color: first ? c.ink : c.border,
          width: first ? 1.6 : 1,
        ),
        borderRadius: BorderRadius.circular(Radii.card),
      ),
      child: Row(
        children: [
          IconHolder(icon: item.icon, pillar: pillarOf(item), size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title, style: t.heading.copyWith(fontSize: 15)),
                const SizedBox(height: 2),
                Text(
                  note ?? item.meta(l10n),
                  style: t.caption.copyWith(color: c.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.s),
          if (first)
            Text(
              l10n.planStartHere,
              style: t.caption.copyWith(
                color: c.ink,
                fontWeight: FontWeight.w700,
              ),
            )
          else if (locked)
            LockMark(size: 22, label: l10n.homeUiPremiumChip),
        ],
      ),
    );
  }

  Widget _courseCard() {
    final t = context.type;
    final l10n = context.l10n;
    final course = _plan.course!;
    final tone = context.tone(pillarOfNeed(course.need));
    final day1 = _plan.courseItems.first;
    return Container(
      padding: const EdgeInsets.all(Space.l),
      decoration: BoxDecoration(
        color: tone.soft,
        borderRadius: BorderRadius.circular(Radii.hero),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(course.icon, size: 18, color: tone.onSoft),
              const SizedBox(width: Space.s),
              Text(
                l10n.planYourCourse,
                style: t.caption.copyWith(
                  color: tone.onSoft,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s),
          Text(course.title, style: t.title.copyWith(color: tone.onSoft)),
          const SizedBox(height: Space.xs),
          Text(
            course.blurb,
            style: t.caption.copyWith(fontSize: 13, color: tone.onSoft),
          ),
          const SizedBox(height: 14),
          _row(day1, note: l10n.planCourseDayOne(course.days.first.note)),
          Text(
            l10n.planCourseThen(course.days.length),
            style: t.caption.copyWith(color: tone.onSoft),
          ),
        ],
      ),
    );
  }

  /// The one reminder, at the time they picked, with its switch.
  Widget _reminderCard() {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    final at = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(widget.answers.practiceTime!.reminderTime);
    return PlainCard(
      padding: const EdgeInsets.fromLTRB(Space.l, 14, Space.m, 14),
      child: MergeSemantics(
        child: Row(
          children: [
            const IconHolder(icon: Icons.notifications_none_rounded),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.planReminderTitle(at),
                    style: t.heading.copyWith(fontSize: 15),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l10n.planReminderBody,
                    style: t.caption.copyWith(color: c.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.s),
            Switch.adaptive(
              value: _remind,
              onChanged: (v) => setState(() => _remind = v),
            ),
          ],
        ),
      ),
    );
  }

  /// For someone who said they're struggling: that there are people here
  /// too. Nothing is booked; the answer is only remembered.
  Widget _peopleCard() {
    final t = context.type;
    final l10n = context.l10n;
    return PlainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const PillarBadge(Pillar.journal, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  l10n.onboardingTherapyTitle,
                  style: t.heading.copyWith(fontSize: 17),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s),
          Text(l10n.planPeopleBody, style: t.caption.copyWith(fontSize: 13)),
          const SizedBox(height: Space.m),
          TagPill(
            label: l10n.onboardingTherapyYes,
            icon: _wantsPeople ? Icons.check_rounded : null,
            selected: _wantsPeople,
            onTap: () => setState(() => _wantsPeople = !_wantsPeople),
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
    final answers = widget.answers;
    final plan = _plan;
    final focus = plan.focus;
    return OnboardingScaffold(
      step: widget.fromOnboarding ? 2 : null,
      back: widget.fromOnboarding,
      dismissible: !widget.fromOnboarding,
      title: l10n.planTitle,
      intro: answers.hardTime ? l10n.planIntroGentle : l10n.planIntro,
      friend: _friend,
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
        Wrap(
          spacing: Space.s,
          runSpacing: Space.s,
          children: [
            if (focus != null) _tag(focus.icon, focus.label(l10n)),
            if (answers.time case final time?)
              _tag(Icons.timer_outlined, l10n.planTagMinutes(time.minutes)),
            if (answers.practiceTime case final p?) _tag(p.icon, p.label(l10n)),
            if (answers.experience case final e?)
              _tag(Icons.eco_outlined, e.label(l10n)),
            if (answers.format case final f? when f != PracticeFormat.mix)
              _tag(f.icon, f.label(l10n)),
          ],
        ),
        const SizedBox(height: Space.xl),
        if (plan.course != null && plan.courseItems.isNotEmpty) ...[
          _courseCard(),
          const SizedBox(height: Space.xl),
        ],
        if (plan.sessions.isNotEmpty) ...[
          Text(
            plan.course == null ? l10n.planSessionsTitle : l10n.planAlsoTitle,
            style: t.heading,
          ),
          const SizedBox(height: 10),
          for (final item in plan.sessions) _row(item),
        ],
        if (_offersReminder) ...[
          const SizedBox(height: Space.m),
          _reminderCard(),
        ],
        if (_offersPeople) ...[
          const SizedBox(height: Space.m),
          _peopleCard(),
        ] else if (answers.hardTime) ...[
          const SizedBox(height: Space.m),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.chip,
              borderRadius: BorderRadius.circular(Radii.card),
            ),
            child: Text(
              l10n.planGentleNote,
              style: t.caption.copyWith(fontSize: 13, color: c.ink),
            ),
          ),
        ],
        const SizedBox(height: Space.m),
        Text(
          l10n.planChangeLater,
          style: t.caption.copyWith(color: c.textMuted),
        ),
      ],
    );
  }
}
