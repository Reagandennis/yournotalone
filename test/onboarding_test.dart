import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:yournotalone/auth/intro_screen.dart';
import 'package:yournotalone/auth/login_screen.dart';
import 'package:yournotalone/auth/signup_screen.dart';
import 'package:yournotalone/billing/pricing_copy.dart';
import 'package:yournotalone/brand.dart';
import 'package:yournotalone/design/components.dart';
import 'package:yournotalone/design/pillar_figure.dart';
import 'package:yournotalone/design/tokens.dart';
import 'package:yournotalone/onboarding/checkin_screen.dart';
import 'package:yournotalone/onboarding/onboarding_ui.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test-publishable-key',
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
      ),
    );
  });

  Widget wrap(Widget screen) =>
      MaterialApp(theme: buildAppTheme(), home: screen);

  Future<Finder> scrollTo(WidgetTester tester, String text) async {
    final finder = find.text(text);
    await tester.scrollUntilVisible(
      finder,
      80,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    return finder;
  }

  Future<void> scrollToAndTap(WidgetTester tester, String text) async {
    await tester.tap(await scrollTo(tester, text));
    await tester.pump();
  }

  testWidgets('the welcome is one screen: the four pillars and two ways on', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 1400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(const IntroScreen()));
    await tester.pump();

    expect(find.text('MindPillars'), findsOneWidget);
    expect(find.text("You're not alone"), findsOneWidget);
    expect(
      tester.widgetList<PillarFigure>(find.byType(PillarFigure)).map(
        (figure) => figure.pillar,
      ),
      Pillar.values,
    );
    // Help needs no account.
    expect(find.textContaining('In crisis'), findsOneWidget);

    // Making an account is the next screen, not three screens away, and
    // every way to make one is on it.
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(find.byType(SignupScreen), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('I have an account'));
    await tester.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('three dots: how you are, your routine, your plan', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const CheckinScreen()));
    await tester.pumpAndSettle();
    expect(onboardingSteps, 3);
    expect(find.byType(OnboardingDots), findsOneWidget);
    expect(tester.widget<OnboardingDots>(find.byType(OnboardingDots)).step, 0);
  });

  /// Answers the routine step: 5 minutes, evenings, new to this, a mix.
  Future<void> answerRoutine(WidgetTester tester) async {
    expect(find.text('Your routine'), findsOneWidget);
    await scrollToAndTap(tester, '5 minutes');
    await scrollToAndTap(tester, 'Evening');
    await scrollToAndTap(tester, "I'm new to this");
    await scrollToAndTap(tester, 'A mix of both');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
  }

  testWidgets('someone struggling gets a gentle plan with a person in reach',
      (tester) async {
    await tester.pumpWidget(wrap(const CheckinScreen()));
    await tester.pumpAndSettle();

    await scrollToAndTap(tester, 'In a dark place');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await answerRoutine(tester);

    // Straight to the plan: kept gentle, and it says there are people
    // here too, without booking anything.
    expect(find.text('Your first week'), findsOneWidget);
    expect(find.textContaining('kept gentle'), findsOneWidget);
    expect(
      await scrollTo(tester, 'You don\'t have to do this alone'),
      findsOneWidget,
    );
    expect(find.textContaining('Nothing is booked now'), findsOneWidget);
    final yes = await scrollTo(tester, "I'd like that");
    expect(tester.widget<TagPill>(find.byType(TagPill)).selected, isFalse);
    await tester.tap(yes);
    await tester.pump();
    expect(tester.widget<TagPill>(find.byType(TagPill)).selected, isTrue);
    expect(find.textContaining('In crisis'), findsOneWidget);
  });

  testWidgets('the routine step needs all four answers', (tester) async {
    await tester.pumpWidget(wrap(const CheckinScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Doing okay'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    ElevatedButton button() => tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Continue'),
        );
    expect(button().onPressed, isNull);
    await scrollToAndTap(tester, '2 minutes');
    // The answer picked explains itself.
    expect(
      find.text('Something quick between everything else.'),
      findsOneWidget,
    );
    await scrollToAndTap(tester, 'Morning');
    expect(button().onPressed, isNull);
    await scrollToAndTap(tester, "I've done some before");
    expect(button().onPressed, isNull);
    await scrollToAndTap(tester, 'Doing');
    expect(button().onPressed, isNotNull);

    // The reminder is asked about on the plan, at the time picked.
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(await scrollTo(tester, 'Remind me at 8:00 AM'), findsOneWidget);
  });

  testWidgets('the first pick leads the plan', (tester) async {
    await tester.pumpWidget(wrap(const CheckinScreen()));
    await tester.pumpAndSettle();
    await scrollToAndTap(tester, 'Focus');
    await scrollToAndTap(tester, 'Angry');
    expect(
      await scrollTo(tester, 'Your plan starts with: Focus'),
      findsOneWidget,
    );
  });

  testWidgets('steady users see their plan, then a paywall selling it',
      (tester) async {
    await tester.pumpWidget(wrap(const CheckinScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Doing okay'));
    await tester.pump();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await answerRoutine(tester);

    expect(find.text('Your first week'), findsOneWidget);
    expect(find.text('5 min a day'), findsOneWidget);
    expect(find.text('Start here'), findsOneWidget);
    await tester.tap(find.text('Start my plan'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining(RegExp(r'^Your (plan|first week) is ready')),
      findsOneWidget,
    );
    expect(find.text('Keep the good days coming'), findsNothing);
    // The offer shows the plan, and that its first day costs nothing.
    await scrollTo(tester, 'YOUR PLAN');
    expect(find.text('YOUR PLAN'), findsOneWidget);
    expect(find.textContaining('Day 1 is free: '), findsOneWidget);
    expect(find.text('Start with Day 1, free'), findsOneWidget);
    expect(await scrollTo(tester, introOfferSentence), findsOneWidget);
  });
}
