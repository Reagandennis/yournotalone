import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:yournotalone/brand.dart';
import 'package:yournotalone/design/components.dart';
import 'package:yournotalone/health/health_card.dart';
import 'package:yournotalone/health/health_service.dart';
import 'package:yournotalone/home/my_plan_screen.dart';
import 'package:yournotalone/home/settings_tab.dart';
import 'package:yournotalone/home/you_tab.dart';
import 'package:yournotalone/onboarding/plan_screen.dart';
import 'package:yournotalone/practice/practice_repository.dart';

class _NoPractice extends PracticeRepository {
  @override
  Future<List<PracticeSession>> fetchRecent({int days = 120}) async => const [];
}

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

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> show(WidgetTester tester, Widget screen) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(500, 3600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: buildAppTheme(), home: screen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  group('My plan', () {
    testWidgets('holds the plan and every answer it is built from', (
      tester,
    ) async {
      await show(tester, const MyPlanScreen());
      expect(find.text('My plan'), findsOneWidget);
      expect(find.text('See my plan'), findsOneWidget);
      for (final row in [
        "How you're doing",
        'What would help most',
      ]) {
        expect(find.widgetWithText(PlainTile, row), findsOneWidget);
      }
      // The plan and six answers: what Settings used to list.
      expect(find.byType(PlainTile), findsNWidgets(7));
      // Nothing answered yet in a test, and it says so plainly.
      expect(find.text('Not answered yet'), findsNWidgets(6));
    });

    testWidgets('an answer opens its question with the choices', (
      tester,
    ) async {
      await show(tester, const MyPlanScreen());
      await tester.tap(find.text("How you're doing"));
      await tester.pumpAndSettle();
      expect(find.text('Doing okay'), findsOneWidget);
      // Closing without picking changes nothing.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Not answered yet'), findsNWidgets(6));
    });

    testWidgets('"See my plan" opens the plan', (tester) async {
      await show(tester, const MyPlanScreen());
      await tester.tap(find.text('See my plan'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(PlanScreen), findsOneWidget);
    });
  });

  group('You', () {
    testWidgets('My plan is one row, and support has a way to reach us', (
      tester,
    ) async {
      await show(tester, Scaffold(body: YouTab(practice: _NoPractice())));
      expect(find.widgetWithText(PlainTile, 'My plan'), findsOneWidget);
      for (final row in [
        'Crisis resources',
        'My safety plan',
        'Contact us',
      ]) {
        expect(find.widgetWithText(PlainTile, row), findsOneWidget, reason: row);
      }

      await tester.tap(find.widgetWithText(PlainTile, 'My plan'));
      await tester.pumpAndSettle();
      expect(find.byType(MyPlanScreen), findsOneWidget);
    });
  });

  group('Settings', () {
    testWidgets('keeps the account, preferences, legal and the way out; the '
        'plan and help have moved to You', (tester) async {
      await show(tester, const SettingsScreen());
      for (final row in [
        'Edit profile',
        'Restore purchases',
        'Reminders & notifications',
        'Appearance',
        'Language',
        'Privacy policy',
        'Log out',
        'Delete account',
      ]) {
        expect(find.text(row), findsOneWidget, reason: row);
      }
      for (final gone in [
        'See my plan',
        "How you're doing",
        'Crisis resources',
        'My safety plan',
        'Contact us',
        'FAQ',
      ]) {
        expect(find.text(gone), findsNothing, reason: gone);
      }
    });
  });

  group('the offer to link health data', () {
    bool offer({
      HealthStatus status = HealthStatus.notConnected,
      Duration? age = const Duration(days: 8),
      bool turnedDown = false,
    }) => HealthCard.shouldOffer(
      status: status,
      accountAge: age,
      turnedDown: turnedDown,
    );

    test('waits for the first week to pass', () {
      expect(offer(age: const Duration(days: 6)), isFalse);
      expect(offer(age: const Duration(days: 7)), isTrue);
      // An account whose age isn't known isn't asked.
      expect(offer(age: null), isFalse);
    });

    test('is made once: turned down, it stays away', () {
      expect(offer(turnedDown: true), isFalse);
    });

    test('is only made where health data can be linked and isn\'t', () {
      expect(offer(status: HealthStatus.needsInstall), isTrue);
      expect(offer(status: HealthStatus.connected), isFalse);
      expect(offer(status: HealthStatus.unavailable), isFalse);
      expect(offer(status: HealthStatus.unknown), isFalse);
    });
  });
}
