import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:yournotalone/brand.dart';
import 'package:yournotalone/courses/course_catalog.dart';
import 'package:yournotalone/courses/course_progress.dart';
import 'package:yournotalone/discover/content_index.dart';
import 'package:yournotalone/discover/content_tags.dart';
import 'package:yournotalone/discover/content_widgets.dart';
import 'package:yournotalone/discover/recommendations.dart';
import 'package:yournotalone/home/home_tab.dart';
import 'package:yournotalone/home/mood_repository.dart';
import 'package:yournotalone/l10n/app_localizations.dart';

/// Items the Worker suggests, with a reason code each.
const _picks = [
  {
    'id': 'tool:Grounding: 5-4-3-2-1',
    'reason': "Because you're working on anxiety",
    'reasonKey': 'goal',
    'reasonArgs': {'need': 'anxious'},
  },
  {
    'id': 'sound:Rainfall',
    'reason': 'For tonight',
    'reasonKey': 'dayPart',
    'reasonArgs': {'part': 'night'},
  },
  {
    'id': 'breathing:Box breathing',
    'reason': 'Because you felt better after Rainfall',
    'reasonKey': 'feltBetter',
    'reasonArgs': {'title': 'sound:Rainfall'},
  },
];

RecommendationsClient _worker([
  List<Map<String, Object>> first = const [],
]) => RecommendationsClient.forTest(
  client: MockClient(
    (_) async => http.Response(
      jsonEncode({
        'items': [...first, ..._picks],
        'rules': 'v1',
      }),
      200,
      headers: {'content-type': 'application/json'},
    ),
  ),
  baseUrl: 'https://api.test',
  token: () async => 'jwt',
);

/// Check-ins that save, with nothing saved before.
class _SavingMoods extends MoodRepository {
  @override
  Future<int?> fetchTodayMoodIndex() async => null;

  @override
  Future<List<MoodEntry>> fetchHistory({int days = 90}) async => const [];

  @override
  Future<void> saveMood(int index) async {}
}

/// Today's practice card and the two alternatives under it.
TodayPractice _practice(WidgetTester tester) =>
    tester.widget<TodayPractice>(find.byType(TodayPractice));

/// What Today offers, the practice first.
List<String> _shown(WidgetTester tester) {
  final practice = _practice(tester);
  return [
    practice.hero.id,
    for (final (item, _) in practice.alternatives) item.id,
  ];
}

/// Midday today: in the small hours one quiet card stands in for the
/// practice.
Future<void> _atMidday(Future<void> Function() body) {
  final now = DateTime.now();
  return withClock(
    Clock.fixed(DateTime(now.year, now.month, now.day, 12)),
    body,
  );
}

Future<void> _pumpHome(
  WidgetTester tester,
  RecommendationsClient? client,
) async {
  // Tall enough that the list builds everything on the page.
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(420, 4000);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: HomeTab(
          recommendations: client,
          mood: _SavingMoods(),
          therapyRequests: () async => const [],
        ),
      ),
    ),
  );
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

  testWidgets('the Worker\'s reasons show with its suggestions, in the '
      'app\'s words', (tester) async {
    await _atMidday(() async {
      await _pumpHome(tester, _worker());
      await tester.pumpAndSettle();

      final practice = _practice(tester);
      final ids = _picks.map((p) => p['id']).toList();
      // With no check-in and no course, the Worker's first pick leads.
      expect(practice.hero.id, isIn(ids));
      expect(practice.reasons, isNotEmpty);
      expect(
        practice.reasons['tool:Grounding: 5-4-3-2-1'],
        "Because you're working on anxiety",
      );
      expect(
        practice.reasons['breathing:Box breathing'],
        'Because you felt better after Rainfall',
      );
      // "For tonight" would only repeat what the time of day says.
      expect(practice.reasons.containsKey('sound:Rainfall'), isFalse);
      // The practice says why above its title, an alternative under its.
      final reason = practice.reasons[practice.hero.id];
      if (reason != null) {
        expect(practice.eyebrow, reason);
        expect(find.text(reason), findsOneWidget);
      }
      for (final (item, _) in practice.alternatives) {
        if (practice.reasons[item.id] case final why?) {
          expect(find.text(why), findsOneWidget);
        }
      }
      // The rest are the Worker's too, but for the day's prompt or read.
      expect(
        practice.alternatives.where((a) => ids.contains(a.$1.id)),
        isNotEmpty,
      );
    });
  });

  testWidgets('after a low check-in Today holds no deep work', (
    tester,
  ) async {
    final deep = [
      for (final id in deepContent)
        if (contentIndex.any((i) => i.id == id)) id,
    ];
    expect(deep, isNotEmpty);
    final client = RecommendationsClient.forTest(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'items': [
              for (final id in [...deep, 'sound:Rainfall'])
                {'id': id, 'reason': '', 'reasonKey': 'lead'},
            ],
            'rules': 'v1',
          }),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
      baseUrl: 'https://api.test',
      token: () async => 'jwt',
    );
    await _atMidday(() async {
      await _pumpHome(tester, client);
      await tester.pumpAndSettle();
      expect(_shown(tester).where(deep.contains), isNotEmpty);

      await tester.tap(find.text('Low'));
      await tester.pump();
      // At once, before any answer: nothing deep, and a practice still.
      expect(_shown(tester).where(deep.contains), isEmpty);
      await tester.pumpAndSettle();
      expect(_shown(tester).where(deep.contains), isEmpty);
      expect(_practice(tester).eyebrow, 'Something that might help');
    });
  });

  testWidgets('the on-device order has no reasons', (tester) async {
    await _atMidday(() async {
      // A client with no Worker URL: Today orders its suggestions itself.
      await _pumpHome(
        tester,
        RecommendationsClient.forTest(
          client: MockClient((_) async => http.Response('', 500)),
          baseUrl: '',
          token: () async => 'jwt',
        ),
      );
      await tester.pumpAndSettle();

      final practice = _practice(tester);
      expect(practice.alternatives, isNotEmpty);
      expect(practice.reasons, isEmpty);
      // The time of day stands in for a reason.
      expect(practice.eyebrow, startsWith('For '));
    });
  });

  testWidgets('a card with a reason fits a narrow phone at large text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    final items = contentIndex.take(3).toList();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.6),
          ),
          child: Scaffold(
            body: ListView(
              children: [
                ContentStrip(
                  items: items,
                  source: 'test',
                  reasons: {
                    for (final i in items)
                      i.id:
                          'Because you felt better after Progressive muscle '
                          'relaxation before bed',
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      find.text(
        'Because you felt better after Progressive muscle relaxation '
        'before bed',
      ),
      findsWidgets,
    );
  });

  group('a course day the Worker suggests', () {
    // A course whose second day anyone can open, and isn't deep work.
    final course = courses.firstWhere(
      (c) =>
          !c.days[1].item.premium && !deepContent.contains(c.days[1].itemId),
    );
    final next = course.days[1].itemId;
    final pick = {
      'id': next,
      'reason': 'Day 2 of your course',
      'reasonKey': 'course',
      'reasonArgs': {'course': course.id, 'day': 2},
    };
    final today = DateTime.now();
    final noon = DateTime(today.year, today.month, today.day, 12);

    setUp(() {
      CourseStore.instance.reset();
      addTearDown(CourseStore.instance.reset);
    });

    testWidgets('waits for tomorrow when the day before was done today', (
      tester,
    ) async {
      await CourseStore.instance.completeDay(course, 0, now: noon);
      await _atMidday(() async {
        await _pumpHome(tester, _worker([pick]));
        await tester.pumpAndSettle();
        expect(_shown(tester), isNot(contains(next)));
        expect(_practice(tester).opens, isEmpty);
      });
    });

    testWidgets('is ticked off when started from under a gentler practice', (
      tester,
    ) async {
      await CourseStore.instance.completeDay(
        course,
        0,
        now: noon.subtract(const Duration(days: 1)),
      );
      await _atMidday(() async {
        await _pumpHome(tester, _worker([pick]));
        await tester.pumpAndSettle();
        // With no check-in the open day is the practice itself.
        expect(_practice(tester).hero.id, next);

        // A low day: something gentle leads, and the course day is still
        // there to pick, counted as done when it is.
        await tester.tap(find.text('Low'));
        await tester.pumpAndSettle();
        final practice = _practice(tester);
        expect(practice.eyebrow, 'Something that might help');
        expect(practice.hero.id, isNot(next));
        expect(practice.alternatives.map((a) => a.$1.id), contains(next));
        expect(practice.opens.keys, [next]);
      });
    });
  });

  testWidgets('a practice whose description only repeats its name says what '
      'it is instead', (tester) async {
    final sound = ContentItem(
      kind: ContentKind.sound,
      title: 'Deep rest',
      blurb: 'Deep rest',
      icon: Icons.nightlight_round,
      accent: Pillars.yellow,
      premium: false,
      open: (_) {},
      area: 'Sleep',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: TodayPractice(
              hero: sound,
              eyebrow: 'For this evening',
              heroSource: 'home:evening',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Deep rest'), findsOneWidget);
    expect(find.text(sound.meta(lookupAppLocalizations(const Locale('en')))), findsOneWidget);
  });
}
