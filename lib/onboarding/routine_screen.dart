import 'package:flutter/material.dart';

import '../design/components.dart';
import '../design/tokens.dart';
import '../discover/content_index.dart';
import '../l10n/l10n.dart';
import 'onboarding_ui.dart';
import 'plan_answers.dart';
import 'plan_screen.dart';

/// How much time they have, when they'd practise, whether they've done
/// this before, and whether they'd rather listen or do: four taps on one
/// screen, and the plan fits all four.
class RoutineScreen extends StatefulWidget {
  const RoutineScreen({super.key, required this.checkin, this.goals = const []});

  final String checkin;
  final List<Need> goals;

  @override
  State<RoutineScreen> createState() => _RoutineScreenState();
}

class _RoutineScreenState extends State<RoutineScreen> {
  TimeBudget? _time;
  PracticeTime? _practice;
  Experience? _experience;
  PracticeFormat? _format;

  bool get _answered =>
      _time != null &&
      _practice != null &&
      _experience != null &&
      _format != null;

  void _continue() {
    if (!_answered) return;
    // The reminder is asked about on the plan, where its time is shown;
    // nothing is switched on from here.
    final answers = PlanAnswers(
      checkin: widget.checkin,
      goals: widget.goals,
      time: _time,
      practiceTime: _practice,
      experience: _experience,
      format: _format,
    );
    saveOnboardingAnswers(answers.routineMetadata());
    countOnboardingStep('routine', {
      'time': '${_time!.minutes}',
      'practice': _practice!.name,
      'experience': _experience!.key,
      'format': _format!.key,
    });
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlanScreen(answers: answers, fromOnboarding: true),
      ),
    );
  }

  /// A question, its answers as pills, and a line about the one picked.
  Widget _question<T>({
    required String title,
    required List<T> options,
    required T? picked,
    required String Function(T) label,
    required ValueChanged<T> onPicked,
    IconData Function(T)? icon,
    String Function(T)? detail,
  }) {
    final t = context.type;
    return Padding(
      padding: const EdgeInsets.only(top: Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.heading),
          const SizedBox(height: Space.m),
          Wrap(
            spacing: Space.s,
            runSpacing: Space.s,
            children: [
              for (final option in options)
                TagPill(
                  label: label(option),
                  icon: icon?.call(option),
                  selected: option == picked,
                  onTap: () => onPicked(option),
                ),
            ],
          ),
          if (detail != null && picked != null) ...[
            const SizedBox(height: Space.s),
            Text(detail(picked), style: t.caption.copyWith(fontSize: 13)),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return OnboardingScaffold(
      step: 1,
      back: true,
      title: l10n.routineTitle,
      intro: l10n.routineIntro,
      friend: Pillar.recovery,
      bottom: ElevatedButton(
        onPressed: _answered ? _continue : null,
        child: Text(l10n.commonContinue),
      ),
      children: [
        _question<TimeBudget>(
          title: l10n.routineTimeQuestion,
          options: TimeBudget.values,
          picked: _time,
          label: (t) => t.label(l10n),
          detail: (t) => t.detail(l10n),
          onPicked: (t) => setState(() => _time = t),
        ),
        _question<PracticeTime>(
          title: l10n.routinePracticeQuestion,
          options: PracticeTime.values,
          picked: _practice,
          label: (p) => p.label(l10n),
          icon: (p) => p.icon,
          onPicked: (p) => setState(() => _practice = p),
        ),
        _question<Experience>(
          title: l10n.routineExperienceQuestion,
          options: Experience.values,
          picked: _experience,
          label: (e) => e.label(l10n),
          detail: (e) => e.detail(l10n),
          onPicked: (e) => setState(() => _experience = e),
        ),
        _question<PracticeFormat>(
          title: l10n.routineFormatQuestion,
          options: PracticeFormat.values,
          picked: _format,
          label: (f) => f.label(l10n),
          icon: (f) => f.icon,
          detail: (f) => f.detail(l10n),
          onPicked: (f) => setState(() => _format = f),
        ),
      ],
    );
  }
}
