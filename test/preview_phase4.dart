// Renders the Phase 4 screens (the six of the first run), light and dark,
// to PNGs for looking at without a device. Not a test: the name keeps it
// out of flutter test's default run. Run with:
//   flutter test test/preview_phase4.dart
// The pictures land in build/phase4/.
import 'package:flutter_test/flutter_test.dart';

import 'package:yournotalone/auth/intro_screen.dart';
import 'package:yournotalone/auth/signup_screen.dart';
import 'package:yournotalone/discover/content_index.dart';
import 'package:yournotalone/onboarding/checkin_screen.dart';
import 'package:yournotalone/onboarding/first_week_plan.dart';
import 'package:yournotalone/onboarding/paywall_screen.dart';
import 'package:yournotalone/onboarding/plan_answers.dart';
import 'package:yournotalone/onboarding/plan_screen.dart';
import 'package:yournotalone/onboarding/routine_screen.dart';

import 'fake_packages.dart';
import 'preview_kit.dart';

final _now = DateTime(2026, 12, 26, 10);

const _steady = PlanAnswers(
  checkin: 'stressed',
  goals: [Need.sleep, Need.anxious],
  time: TimeBudget.five,
  practiceTime: PracticeTime.evening,
  experience: Experience.newcomer,
  format: PracticeFormat.listen,
);

const _hard = PlanAnswers(
  checkin: 'struggling',
  goals: [Need.low],
  time: TimeBudget.two,
  practiceTime: PracticeTime.morning,
  experience: Experience.newcomer,
  format: PracticeFormat.mix,
);

Future<void> _tapAll(WidgetTester tester, List<String> labels) async {
  for (final label in labels) {
    await tester.ensureVisible(find.text(label));
    await tester.pump();
    await tester.tap(find.text(label));
    await tester.pump();
  }
}

void main() {
  renderShots('phase4', {
    '1_welcome': Shot(() => const IntroScreen(), height: 900),
    '1_welcome_small': Shot(() => const IntroScreen(), height: 667, width: 375),
    '2_create_account': Shot(() => const SignupScreen(), height: 900),
    '3_checkin': Shot(
      () => const CheckinScreen(),
      height: 1050,
      act: (tester) => _tapAll(tester, ['Stressed or low lately', 'Focus']),
    ),
    '4_routine': Shot(
      () => const RoutineScreen(checkin: 'stressed', goals: [Need.sleep]),
      height: 900,
      act: (tester) => _tapAll(tester, [
        '5 minutes',
        'Evening',
        "I'm new to this",
        'Listening',
      ]),
    ),
    '5_plan': Shot(
      () => PlanScreen(answers: _steady, fromOnboarding: true, now: _now),
      height: 1250,
    ),
    '5_plan_hard_week': Shot(
      () => PlanScreen(answers: _hard, fromOnboarding: true, now: _now),
      height: 1500,
    ),
    '6_premium': Shot(
      () => PaywallScreen(
        checkin: 'stressed',
        fromOnboarding: true,
        source: 'onboarding',
        packages: fakePackages(),
        plan: buildFirstWeekPlan(_steady, now: _now),
      ),
      height: 1500,
    ),
    '6_premium_from_app': Shot(
      () => PaywallScreen(checkin: 'steady', packages: fakePackages()),
      height: 1400,
    ),
  });
}
