import 'dart:async';

import 'package:flutter/material.dart';

import '../adaptive/icons.dart';
import '../adaptive/menus.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../design/components.dart';
import '../design/tokens.dart';
import '../discover/content_widgets.dart';
import '../discover/goals.dart';
import '../l10n/l10n.dart';
import '../onboarding/onboarding_ui.dart';
import '../onboarding/plan_answers.dart';
import '../onboarding/plan_screen.dart';
import '../onboarding/recheck_card.dart';

/// My plan, behind You: the plan itself, and every answer it is built
/// from, each one changeable. These were seven rows in Settings.
class MyPlanScreen extends StatefulWidget {
  const MyPlanScreen({super.key});

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const MyPlanScreen());

  @override
  State<MyPlanScreen> createState() => _MyPlanScreenState();
}

class _MyPlanScreenState extends State<MyPlanScreen> {
  /// An answer with a few choices: a sheet titled [question], or on
  /// iPhone a pull-down menu from the row. [onPicked] saves the answer.
  Widget _choice<T>({
    required IconData icon,
    required String label,
    required String? value,
    required String question,
    required List<T> options,
    required String Function(T) labelOf,
    required T? current,
    required FutureOr<void> Function(T) onPicked,
  }) {
    Future<void> pick(T picked) async {
      await onPicked(picked);
      if (mounted) setState(() {});
    }

    Widget tile(VoidCallback onTap) => PlainTile(
      icon: icon,
      title: label,
      subtitle: value ?? context.l10n.myPlanNotSet,
      onTap: onTap,
    );

    if (context.isCupertino) {
      return ChoiceMenu<T>(
        choices: [for (final o in options) ListChoice(o, labelOf(o))],
        selected: current,
        onSelected: pick,
        builder: (context, open) => tile(open),
      );
    }
    return tile(() async {
      final picked = await _chooseOne<T>(
        title: question,
        options: options,
        label: labelOf,
        current: current,
      );
      if (picked != null) await pick(picked);
    });
  }

  /// A sheet with one answer to pick; null when closed without one.
  Future<T?> _chooseOne<T>({
    required String title,
    required List<T> options,
    required String Function(T) label,
    T? current,
  }) => showModalBottomSheet<T>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final c = sheetContext.brand;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(title, style: sheetContext.type.heading),
              ),
              for (final option in options)
                ListTile(
                  title: Text(label(option)),
                  trailing: option == current
                      ? Icon(SysIcons.check, color: c.ink)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(option),
                ),
            ],
          ),
        ),
      );
    },
  );

  /// "Sleep, Anxious", or "+3" past two.
  String? _goalsSummary() {
    final goals = userGoals();
    if (goals.isEmpty) return null;
    final names = [for (final g in goals) g.label(context.l10n)];
    return names.length <= 2
        ? names.join(', ')
        : context.l10n.settingsGoalsMore(
            names.take(2).join(', '),
            names.length - 2,
          );
  }

  /// The reasons asked at onboarding, editable: they put matching
  /// suggestions, needs and courses first.
  Future<void> _chooseGoals() async {
    final picked = {...userGoals()};
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) {
          final c = sheetContext.brand;
          final t = sheetContext.type;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(sheetContext.l10n.settingsGoalsTitle, style: t.heading),
                  const SizedBox(height: 4),
                  Text(
                    sheetContext.l10n.settingsGoalsSub,
                    style: t.caption.copyWith(fontSize: 13, color: c.textMuted),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final need in offeredGoalChoices)
                        FilterPill(
                          label: need.label(sheetContext.l10n),
                          icon: need.icon,
                          color: need.color,
                          selected: picked.contains(need),
                          onTap: () => setSheet(() {
                            if (!picked.remove(need)) picked.add(need);
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () async {
                        Navigator.of(sheetContext).pop();
                        await saveGoals(picked);
                        if (mounted) setState(() {});
                      },
                      child: Text(sheetContext.l10n.commonSave),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final answers = PlanAnswers.current();
    String checkinLabel(String answer) => switch (answer) {
      'steady' => l10n.onboardingCheckinSteady,
      'stressed' => l10n.onboardingCheckinStressed,
      'struggling' => l10n.onboardingCheckinStruggling,
      _ => l10n.onboardingCheckinDarkPlace,
    };
    final rows = <Widget>[
      _choice<String>(
        icon: Icons.sentiment_satisfied_alt_rounded,
        label: l10n.settingsHowYouAre,
        value: answers.checkin == null ? null : checkinLabel(answers.checkin!),
        question: l10n.recheckTitle,
        options: checkinAnswers,
        labelOf: checkinLabel,
        current: answers.checkin,
        onPicked: applyCheckin,
      ),
      PlainTile(
        icon: Icons.flag_outlined,
        title: l10n.settingsGoals,
        subtitle: _goalsSummary() ?? l10n.myPlanNotSet,
        onTap: _chooseGoals,
      ),
      _choice<TimeBudget>(
        icon: Icons.timer_outlined,
        label: l10n.settingsTimePerDay,
        value: answers.time?.label(l10n),
        question: l10n.routineTimeQuestion,
        options: TimeBudget.values,
        labelOf: (t) => t.label(l10n),
        current: answers.time,
        onPicked: (t) => saveOnboardingAnswers({timeBudgetKey: t.minutes}),
      ),
      _choice<PracticeTime>(
        icon: Icons.schedule_rounded,
        label: l10n.settingsPracticeTime,
        value: answers.practiceTime?.label(l10n),
        question: l10n.routinePracticeQuestion,
        options: PracticeTime.values,
        labelOf: (p) => p.label(l10n),
        current: answers.practiceTime,
        onPicked: (p) => saveOnboardingAnswers({practiceTimeKey: p.name}),
      ),
      _choice<Experience>(
        icon: Icons.eco_outlined,
        label: l10n.settingsExperience,
        value: answers.experience?.label(l10n),
        question: l10n.routineExperienceQuestion,
        options: Experience.values,
        labelOf: (e) => e.label(l10n),
        current: answers.experience,
        onPicked: (e) => saveOnboardingAnswers({experienceKey: e.key}),
      ),
      _choice<PracticeFormat>(
        icon: Icons.headphones_rounded,
        label: l10n.settingsFormat,
        value: answers.format?.label(l10n),
        question: l10n.routineFormatQuestion,
        options: PracticeFormat.values,
        labelOf: (f) => f.label(l10n),
        current: answers.format,
        onPicked: (f) => saveOnboardingAnswers({formatKey: f.key}),
      ),
    ];
    return Scaffold(
      body: SafeArea(
        child: ReadableWidth(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              Space.page,
              Space.m,
              Space.page,
              Space.xxl,
            ),
            children: [
              PageHeader(
                title: l10n.youMyPlan,
                subtitle: l10n.myPlanIntro,
                back: true,
              ),
              const SizedBox(height: Space.xl),
              PlainTile(
                icon: Icons.event_note_rounded,
                title: l10n.settingsSeePlan,
                subtitle: l10n.youMyPlanSub,
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PlanScreen(answers: answers),
                    ),
                  );
                  if (mounted) setState(() {});
                },
              ),
              const SizedBox(height: Space.xl),
              SectionTitle(l10n.myPlanAnswers),
              const SizedBox(height: Space.m),
              for (final (i, row) in rows.indexed) ...[
                if (i > 0) const SizedBox(height: 10),
                row,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
