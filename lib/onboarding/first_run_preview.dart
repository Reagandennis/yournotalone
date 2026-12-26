import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../auth/intro_screen.dart';
import '../discover/content_index.dart';
import 'checkin_screen.dart';
import 'first_week_plan.dart';
import 'paywall_screen.dart';
import 'plan_answers.dart';
import 'plan_screen.dart';
import 'routine_screen.dart';

/// Debug builds only: a build made with --dart-define=FIRST_RUN=welcome
/// (or checkin, routine, plan, premium) opens that first-run screen after
/// the splash instead of the app, for looking at it on a device that is
/// already signed in. Nothing is saved unless a button is tapped.
const _asked = String.fromEnvironment('FIRST_RUN');

const _answers = PlanAnswers(
  checkin: 'stressed',
  goals: [Need.sleep, Need.anxious],
  time: TimeBudget.five,
  practiceTime: PracticeTime.evening,
  experience: Experience.newcomer,
  format: PracticeFormat.listen,
);

/// The screen asked for, or null in a release build or when none was.
Widget? firstRunPreview() {
  if (!kDebugMode) return null;
  return switch (_asked) {
    'welcome' => const IntroScreen(),
    'checkin' => const CheckinScreen(),
    'routine' => const RoutineScreen(checkin: 'stressed', goals: [Need.sleep]),
    'plan' => const PlanScreen(answers: _answers, fromOnboarding: true),
    'premium' => PaywallScreen(
      checkin: 'stressed',
      fromOnboarding: true,
      source: 'preview',
      plan: buildFirstWeekPlan(_answers, now: DateTime.now()),
    ),
    _ => null,
  };
}
