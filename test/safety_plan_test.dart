import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:yournotalone/account/local_data.dart';
import 'package:yournotalone/brand.dart';
import 'package:yournotalone/safety_plan/safety_plan.dart';
import 'package:yournotalone/safety_plan/safety_plan_screen.dart';
import 'package:yournotalone/support/crisis_resources.dart';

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

  const plan = SafetyPlan(
    warningSigns: ['Not sleeping'],
    coping: ['Slow breathing', 'A walk outside'],
    people: [
      PlanContact(name: 'Wanjiru', phone: '+254 712 345 678'),
      PlanContact(name: 'Sam', phone: '0712 000 111'),
    ],
    professionals: [PlanContact(name: 'Dr Otieno', phone: '+254 20 123 4567')],
    reasons: ['My children'],
    message: 'Can you call me?',
  );

  group('SafetyPlan', () {
    test('survives being saved and read back', () {
      final back = SafetyPlan.fromJson(plan.toJson());
      expect(back.warningSigns, plan.warningSigns);
      expect(back.coping, plan.coping);
      expect(back.people, plan.people);
      expect(back.professionals, plan.professionals);
      expect(back.reasons, plan.reasons);
      expect(back.message, plan.message);
    });

    test('blank lines and blank people are dropped', () {
      final back = SafetyPlan.fromJson({
        'coping': ['  ', 'Tea'],
        'people': [
          {'name': ' ', 'phone': ''},
          {'name': 'Ana', 'phone': '123'},
        ],
      });
      expect(back.coping, ['Tea']);
      expect(back.people, [const PlanContact(name: 'Ana', phone: '123')]);
    });

    test('an empty plan is empty, a plan with anything in it is not', () {
      expect(const SafetyPlan().isEmpty, isTrue);
      expect(const SafetyPlan(reasons: ['Me']).isEmpty, isFalse);
    });

    test('only people with a number can be reached in one tap', () {
      const p = SafetyPlan(
        people: [
          PlanContact(name: 'No number', phone: ''),
          PlanContact(name: 'Ana', phone: '0712 000 111'),
        ],
      );
      expect(p.reachablePeople.map((c) => c.name), ['Ana']);
    });
  });

  group('links', () {
    test('a call dials the digits', () {
      expect(callUri('+254 712 345 678').toString(), 'tel:+254712345678');
    });

    test('a text keeps its spaces as spaces', () {
      final uri = smsUri('0712 000 111', 'Call me, please');
      expect(uri.toString(), 'sms:0712000111?body=Call%20me%2C%20please');
    });

    test('WhatsApp needs the international number', () {
      expect(
        const PlanContact(name: 'A', phone: '+254 712 345 678').onWhatsApp,
        isTrue,
      );
      expect(
        const PlanContact(name: 'B', phone: '0712 345 678').onWhatsApp,
        isFalse,
      );
      expect(
        whatsAppUri('+254 712 345 678', 'Hi there').toString(),
        'https://wa.me/254712345678?text=Hi%20there',
      );
    });
  });

  group('SafetyPlanStore', () {
    test('keeps the plan on the phone until it is deleted', () async {
      final store = SafetyPlanStore.instance;
      expect((await store.load()).isEmpty, isTrue);
      final saved = await store.save(plan, now: DateTime(2026, 12, 11));
      expect(saved.updatedAt, DateTime(2026, 12, 11));
      expect((await store.load()).people, plan.people);
      await store.clear();
      expect((await store.load()).isEmpty, isTrue);
    });

    test('saving an emptied plan removes it', () async {
      final store = SafetyPlanStore.instance;
      await store.save(plan);
      await store.save(const SafetyPlan());
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(SafetyPlanStore.key), isFalse);
    });

    test('is one person\'s, kept apart per account and deleted with it', () {
      expect(LocalData.isPersonal(SafetyPlanStore.key), isTrue);
    });
  });

  group('screens', () {
    Widget wrap(Widget screen) =>
        MaterialApp(theme: buildAppTheme(), home: screen);

    void tall(WidgetTester tester) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 3200);
      addTearDown(tester.view.reset);
    }

    testWidgets('before there is a plan: what it is, and a way to make one',
        (tester) async {
      tall(tester);
      await tester.pumpWidget(wrap(const SafetyPlanScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Make a plan while things feel calmer'), findsOneWidget);
      expect(find.text('Make my plan'), findsOneWidget);
      // The emergency number is there either way.
      expect(
        find.text('Call ${defaultCrisisRegion().emergency}'),
        findsOneWidget,
      );
    });

    testWidgets('making a plan from the ideas, then reaching someone on it',
        (tester) async {
      tall(tester);
      await tester.pumpWidget(wrap(const SafetyPlanScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Make my plan'));
      await tester.pumpAndSettle();

      // An idea tapped becomes a line of the plan.
      await tester.tap(find.widgetWithText(ActionChip, 'Not sleeping'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ActionChip, 'Not sleeping'), findsNothing);
      expect(find.widgetWithText(TextField, 'Not sleeping'), findsOneWidget);

      // Someone to reach.
      await tester.tap(find.text('Add a person'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Wanjiru');
      await tester.enterText(
        find.widgetWithText(TextField, 'Phone number'),
        '+254 712 345 678',
      );
      await tester.scrollUntilVisible(
        find.text('Save'),
        400,
        // The page's own list, not a text field's.
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      // Back on the plan, in order, with the person one tap away.
      expect(find.text('My warning signs'), findsOneWidget);
      expect(find.text('Not sleeping'), findsOneWidget);
      expect(find.text('Reach my people'), findsOneWidget);
      final saved = await SafetyPlanStore.instance.load();
      expect(saved.warningSigns, ['Not sleeping']);
      expect(saved.people.single.name, 'Wanjiru');
      // The app's own words aren't stored: they follow the language.
      expect(saved.message, isEmpty);

      await tester.tap(find.text('Reach my people'));
      await tester.pumpAndSettle();
      expect(find.text('Who would you like to reach?'), findsOneWidget);
      expect(find.text('WhatsApp'), findsWidgets);
    });

    testWidgets('leaving with unsaved changes asks first', (tester) async {
      tall(tester);
      await tester.pumpWidget(wrap(const SafetyPlanScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Make my plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ActionChip, 'Feeling hopeless'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });
}
