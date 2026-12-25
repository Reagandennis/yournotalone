import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../brand.dart';
import '../design/components.dart';
import '../design/tokens.dart';
import '../discover/content_index.dart';
import '../discover/goals.dart';
import '../l10n/l10n.dart';
import 'onboarding_ui.dart';
import 'plan_answers.dart';
import 'routine_screen.dart';

class _CheckinOption {
  const _CheckinOption(this.key, this.icon, this.label, this.detail);

  final String key;
  final IconData icon;
  final String Function(AppLocalizations l10n) label;
  final String Function(AppLocalizations l10n) detail;
}

final _options = [
  _CheckinOption(
    'steady',
    Icons.sentiment_satisfied_alt_rounded,
    (l10n) => l10n.onboardingCheckinSteady,
    (l10n) => l10n.onboardingCheckinSteadyDetail,
  ),
  _CheckinOption(
    'stressed',
    Icons.sentiment_neutral_rounded,
    (l10n) => l10n.onboardingCheckinStressed,
    (l10n) => l10n.onboardingCheckinStressedDetail,
  ),
  _CheckinOption(
    'struggling',
    Icons.sentiment_dissatisfied_rounded,
    (l10n) => l10n.onboardingCheckinStruggling,
    (l10n) => l10n.onboardingCheckinStrugglingDetail,
  ),
  _CheckinOption(
    'dark_place',
    Icons.sentiment_very_dissatisfied_rounded,
    (l10n) => l10n.onboardingCheckinDarkPlace,
    (l10n) => l10n.onboardingCheckinDarkPlaceDetail,
  ),
];

/// The first question after making an account: how they are, and what
/// they're here for. The answer decides how gentle the plan is and
/// whether it offers people as well; the goals (the first one above all)
/// are what the plan is built around.
class CheckinScreen extends StatefulWidget {
  const CheckinScreen({super.key});

  @override
  State<CheckinScreen> createState() => _CheckinScreenState();
}

class _CheckinScreenState extends State<CheckinScreen> {
  _CheckinOption? _selected;

  /// In the order picked: the first leads the plan.
  final _goals = <Need>[];

  /// "Welcome, Ada", or nothing when the account has no name yet.
  String? _greeting(AppLocalizations l10n) {
    final meta = Supabase.instance.client.auth.currentUser?.userMetadata;
    final fullName = (meta?['full_name'] as String?)?.trim();
    if (fullName == null || fullName.isEmpty) return null;
    return l10n.onboardingWelcomeTitle(fullName.split(RegExp(r'\s+')).first);
  }

  void _continue() {
    final choice = _selected;
    if (choice == null) return;
    // Saved now, not at the paywall: someone who leaves there still has
    // their answers shaping Today. Goals shape its suggestions and
    // Explore's order from the first visit.
    final previous = Supabase.instance.client.auth.currentUser?.userMetadata;
    saveOnboardingAnswers({
      ...checkinMetadata(choice.key, DateTime.now(), previous: previous),
      if (_goals.isNotEmpty) goalKey: [for (final g in _goals) g.name],
    });
    countOnboardingStep('checkin', {
      'checkin': choice.key,
      'goals': '${_goals.length}',
    });
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            RoutineScreen(checkin: choice.key, goals: List.of(_goals)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    return OnboardingScaffold(
      step: 0,
      bottom: ElevatedButton(
        onPressed: _selected == null ? null : _continue,
        child: Text(l10n.commonContinue),
      ),
      children: [
        OnboardingHeading(
          eyebrow: _greeting(l10n),
          title: l10n.onboardingCheckinTitle,
          intro: l10n.onboardingCheckinIntro,
        ),
        const SizedBox(height: Space.xl),
        for (final option in _options)
          OnboardingChoiceCard(
            title: option.label(l10n),
            detail: option.detail(l10n),
            icon: option.icon,
            selected: option == _selected,
            onTap: () => setState(() => _selected = option),
          ),
        const SizedBox(height: Space.l),
        Text(l10n.onboardingGoalsTitle, style: t.heading),
        const SizedBox(height: Space.xs),
        Text(
          l10n.onboardingGoalsHintTop,
          style: t.caption.copyWith(fontSize: 13),
        ),
        const SizedBox(height: Space.m),
        Wrap(
          spacing: Space.s,
          runSpacing: Space.s,
          children: [
            for (final need in offeredGoalChoices)
              TagPill(
                label: need.label(l10n),
                icon: need.icon,
                selected: _goals.contains(need),
                onTap: () => setState(() {
                  if (!_goals.remove(need)) _goals.add(need);
                }),
              ),
          ],
        ),
        if (_goals.isNotEmpty) ...[
          const SizedBox(height: Space.m),
          Row(
            children: [
              Icon(Icons.flag_rounded, size: 16, color: c.ink),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  l10n.onboardingGoalsTop(_goals.first.label(l10n)),
                  style: t.label.copyWith(
                    color: c.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
