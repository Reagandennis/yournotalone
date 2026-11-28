import 'package:flutter/material.dart';

import '../brand.dart';
import '../discover/content_index.dart';
import '../discover/content_widgets.dart';
import '../l10n/l10n.dart';
import 'onboarding_ui.dart';
import 'plan_answers.dart';
import 'plan_screen.dart';
import 'therapy_offer_screen.dart';

/// Fourth onboarding step: how much time they have, when they'd practise,
/// whether they've done this before, and whether they'd rather listen or
/// do. The plan fits all four.
class RoutineScreen extends StatefulWidget {
  const RoutineScreen({
    super.key,
    required this.checkin,
    this.goals = const [],
    this.needsSupport = false,
  });

  final String checkin;
  final List<Need> goals;

  /// The check-in asked for people: the therapy offer comes before the
  /// plan.
  final bool needsSupport;

  @override
  State<RoutineScreen> createState() => _RoutineScreenState();
}

class _RoutineScreenState extends State<RoutineScreen> {
  TimeBudget? _time;
  PracticeTime? _practice;

  /// "Remind me at this time": on unless they turn it off, and only ever
  /// acted on once they've allowed notifications.
  bool _remind = true;
  Experience? _experience;
  PracticeFormat? _format;

  bool get _answered =>
      _time != null &&
      _practice != null &&
      _experience != null &&
      _format != null;

  void _continue() {
    if (!_answered) return;
    final answers = PlanAnswers(
      checkin: widget.checkin,
      goals: widget.goals,
      time: _time,
      practiceTime: _practice,
      practiceReminder: _remind,
      experience: _experience,
      format: _format,
    );
    saveOnboardingAnswers(answers.routineMetadata());
    countOnboardingStep('routine', {
      'time': '${_time!.minutes}',
      'practice': _practice!.name,
      'remind': '$_remind',
      'experience': _experience!.key,
      'format': _format!.key,
    });
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => widget.needsSupport
            ? TherapyOfferScreen(checkin: widget.checkin, answers: answers)
            : PlanScreen(answers: answers, fromOnboarding: true),
      ),
    );
  }

  Widget _question(String title) {
    final c = context.brand;
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: c.ink,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    return OnboardingScaffold(
      step: 3,
      bottom: ElevatedButton(
        onPressed: _answered ? _continue : null,
        child: Text(l10n.commonContinue),
      ),
      children: [
        Text(
          l10n.routineTitle,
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
          l10n.routineIntro,
          style: TextStyle(fontSize: 14, color: c.textMuted, height: 1.55),
        ),
        _question(l10n.routineTimeQuestion),
        for (final t in TimeBudget.values)
          OnboardingChoiceCard(
            title: t.label(l10n),
            detail: t.detail(l10n),
            icon: Icons.timer_outlined,
            selected: _time == t,
            onTap: () => setState(() => _time = t),
          ),
        _question(l10n.routinePracticeQuestion),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in PracticeTime.values)
              FilterPill(
                label: p.label(l10n),
                icon: p.icon,
                color: Pillars.yellow,
                selected: _practice == p,
                onTap: () => setState(() => _practice = p),
              ),
          ],
        ),
        if (_practice != null)
          SwitchListTile.adaptive(
            contentPadding: const EdgeInsets.only(left: 4),
            value: _remind,
            onChanged: (v) => setState(() => _remind = v),
            title: Text(
              l10n.routinePracticeRemind,
              style: TextStyle(fontSize: 14, color: c.ink),
            ),
          ),
        _question(l10n.routineExperienceQuestion),
        for (final e in Experience.values)
          OnboardingChoiceCard(
            title: e.label(l10n),
            detail: e.detail(l10n),
            icon: e == Experience.newcomer
                ? Icons.eco_outlined
                : Icons.self_improvement_rounded,
            selected: _experience == e,
            onTap: () => setState(() => _experience = e),
          ),
        _question(l10n.routineFormatQuestion),
        for (final f in PracticeFormat.values)
          OnboardingChoiceCard(
            title: f.label(l10n),
            detail: f.detail(l10n),
            icon: f.icon,
            selected: _format == f,
            onTap: () => setState(() => _format = f),
          ),
      ],
    );
  }
}

/// A tappable answer with a line of detail, as the check-in's are.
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected ? c.tint(Pillars.black, 0.04) : c.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? c.ink : c.border,
            width: selected ? 1.6 : 1.2,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            child: Row(
              children: [
                Icon(icon, size: 22, color: selected ? c.ink : c.textMuted),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detail,
                        style: TextStyle(
                          fontSize: 13,
                          color: c.textMuted,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
