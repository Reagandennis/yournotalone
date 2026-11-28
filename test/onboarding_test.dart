import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:yournotalone/billing/pricing_copy.dart';
import 'package:yournotalone/brand.dart';
import 'package:yournotalone/onboarding/checkin_screen.dart';
import 'package:yournotalone/onboarding/welcome_screen.dart';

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
            of: find.byType(ListView),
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

  testWidgets('welcome screen greets and explains the name', (tester) async {
    await tester.pumpWidget(wrap(const WelcomeScreen()));
    await tester.pump(const Duration(seconds: 3)); // reveal animation

    // No signed-in user in tests, so the fallback greeting shows.
    expect(find.text('Welcome, friend'), findsOneWidget);
    expect(find.text('yournotalone'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Here to hold you up'), findsOneWidget);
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

  testWidgets('check-in routes struggling users to the therapy offer',
      (tester) async {
    await tester.pumpWidget(wrap(const CheckinScreen()));
    await tester.pumpAndSettle();

    await scrollToAndTap(tester, 'In a dark place');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await answerRoutine(tester);

    expect(find.text('You don\'t have to do this alone'), findsOneWidget);
    expect(
      await scrollTo(tester, 'A real therapist, \$20 a session'),
      findsOneWidget,
    );

    // The plan comes after the therapy offer, never before it, and is
    // kept gentle with help in reach.
    await tester.tap(find.text('Not right now'));
    await tester.pumpAndSettle();
    expect(find.text('Your first week'), findsOneWidget);
    expect(find.textContaining('kept gentle'), findsOneWidget);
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
    await scrollToAndTap(tester, 'Morning');
    expect(button().onPressed, isNull);
    // The reminder switch shows once a time is picked.
    expect(await scrollTo(tester, 'Remind me at this time'), findsOneWidget);
    await scrollToAndTap(tester, "I've done some before");
    expect(button().onPressed, isNull);
    await scrollToAndTap(tester, 'Doing');
    expect(button().onPressed, isNotNull);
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
    expect(await scrollTo(tester, introOfferSentence), findsOneWidget);
  });
}
