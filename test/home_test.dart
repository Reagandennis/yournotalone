import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:yournotalone/app_navigation.dart';
import 'package:yournotalone/brand.dart';
import 'package:yournotalone/design/pillar_figure.dart';
import 'package:yournotalone/design/tokens.dart';
import 'package:yournotalone/home/home_shell.dart';
import 'package:yournotalone/home/home_tab.dart';
import 'package:yournotalone/home/mood_face.dart';
import 'package:yournotalone/home/mood_repository.dart';
import 'package:yournotalone/home/settings_tab.dart';
import 'package:yournotalone/l10n/app_localizations.dart';
import 'package:yournotalone/practice/practice_repository.dart';
import 'package:yournotalone/therapy/therapy_repository.dart';
import 'package:yournotalone/therapy/therapy_screen.dart';

class _NoPractice extends PracticeRepository {
  @override
  Future<List<PracticeSession>> fetchRecent({int days = 120}) async =>
      const [];
}

/// Today's saved check-in, as the server would answer.
class _Moods extends MoodRepository {
  int? today;
  bool offline = false;

  @override
  Future<int?> fetchTodayMoodIndex() async {
    if (offline) throw Exception('offline');
    return today;
  }

  @override
  Future<List<MoodEntry>> fetchHistory({int days = 90}) async => const [];

  /// Saves fail while this is set.
  bool saveFails = false;
  final saved = <int>[];

  /// While set, each save waits until its completer is completed (with an
  /// error to fail it).
  bool hold = false;
  final held = <Completer<void>>[];

  @override
  Future<void> saveMood(int index) async {
    if (hold) {
      final wait = Completer<void>();
      held.add(wait);
      await wait.future;
    }
    if (saveFails) throw Exception('offline');
    saved.add(index);
    today = index;
  }
}

/// The app sent to the background and brought back.
void _awayAndBack(WidgetTester tester) {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  // Supabase starts its sign-in refresh timer on the way back; nothing
  // here is signed in, and the test can't end with it running.
  Supabase.instance.client.auth.stopAutoRefresh();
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

  testWidgets('nobody is laughing on Today after a low check-in', (
    tester,
  ) async {
    Future<Set<Pillar>> shownAfter(int mood) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: HomeTab(
              key: ValueKey(mood),
              practice: _NoPractice(),
              mood: _Moods()..today = mood,
              therapyRequests: () async => const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return {
        for (final figure in tester.widgetList<PillarFigure>(
          find.byType(PillarFigure, skipOffstage: false),
        ))
          ?figure.pillar,
      };
    }

    for (final mood in [0, 1]) {
      final shown = await shownAfter(mood);
      expect(shown, isNotEmpty);
      expect(shown, isNot(contains(Pillar.wellbeing)), reason: 'mood $mood');
    }
  });

  testWidgets('home shell switches between the four tabs', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const HomeShell()),
    );
    await tester.pumpAndSettle();

    // Today is up first, with the check-in.
    expect(find.byType(HomeTab), findsOneWidget);
    expect(find.text('How are you feeling today?'), findsOneWidget);

    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.text('What do you need right now?'), findsOneWidget);
    expect(find.text('Search'), findsOneWidget);

    // Therapy is a tab of its own, built when it's first opened.
    expect(find.byType(TherapyScreen), findsNothing);
    await tester.tap(find.text('Therapy'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(TherapyScreen), findsOneWidget);

    await tester.tap(find.text('You'));
    await tester.pumpAndSettle();
    expect(find.text('Free plan'), findsOneWidget);
    expect(find.text('My things'), findsOneWidget);

    // Settings is behind the gear.
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final logoutFinder = find.text('Log out');
    await tester.scrollUntilVisible(
      logoutFinder,
      80,
      scrollable: find
          .descendant(
            of: find.byType(SettingsTab),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(logoutFinder, findsOneWidget);
  });

  testWidgets('Today leads with one practice, and two more to try', (
    tester,
  ) async {
    final now = DateTime.now();
    final noon = DateTime(now.year, now.month, now.day, 12);
    await withClock(Clock.fixed(noon), () async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: HomeTab(practice: _NoPractice(), mood: _Moods()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your practice for today'), findsOneWidget);
      final practice = tester.widget<TodayPractice>(
        find.byType(TodayPractice),
      );
      expect(find.text(practice.hero.title), findsOneWidget);
      expect(practice.alternatives, hasLength(2));
      // Three different things.
      expect(
        {practice.hero.id, for (final (item, _) in practice.alternatives) item.id},
        hasLength(3),
      );
      // What used to crowd Home has moved to Explore and You.
      expect(find.text('Quick access'), findsNothing);
      expect(find.text('Saved'), findsNothing);
    });
  });

  testWidgets('Today names the day in the app\'s language, Simplified '
      'Chinese included', (tester) async {
    // A phone in Simplified Chinese runs the app as zh_Hans, which has no
    // date names of its own: the day was shown in English.
    const locales = [
      (Locale('de'), 'Dezember'),
      (Locale('fr'), 'décembre'),
      (Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'), '12月26日'),
    ];
    for (final (locale, expected) in locales) {
      await withClock(Clock.fixed(DateTime(2026, 12, 26, 12)), () async {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(locale),
            theme: buildAppTheme(),
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: HomeTab(
                practice: _NoPractice(),
                therapyRequests: () async => const [],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining(expected),
          findsOneWidget,
          reason: '$locale',
        );
        expect(find.textContaining('December'), findsNothing);
      });
    }
  });

  testWidgets('the check-in folds to one line once answered, and can be '
      'changed', (tester) async {
    final moods = _Moods();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: HomeTab(practice: _NoPractice(), mood: moods)),
      ),
    );
    await tester.pumpAndSettle();
    MoodFace face(String label) => tester.widget<MoodFace>(
          find
              .descendant(
                of: find.byType(HomeTab),
                matching: find.byWidgetPredicate(
                  (w) => w is MoodFace && w.level.label == label,
                ),
              )
              .first,
        );
    // The card folding or unfolding: a frame to start, then its length.
    Future<void> fold() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    // Nothing picked yet: every face is in full colour.
    expect(face('Great').dimmed, isFalse);
    expect(face('Awful').dimmed, isFalse);

    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();
    // Answered: one line, with the face that was picked and no others.
    expect(find.text('Feeling great'), findsOneWidget);
    expect(find.text('How are you feeling today?'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(HomeTab),
        matching: find.byType(MoodFace),
      ),
      findsOneWidget,
    );

    // "Change" brings the five back: the pick lit, the rest stepped back.
    await tester.tap(find.text('Change'));
    await fold();
    expect(face('Great').dimmed, isFalse);
    expect(face('Awful').dimmed, isTrue);

    // Picking a different mood moves it.
    await tester.tap(find.text('Low'));
    await tester.pumpAndSettle();
    expect(find.text('Feeling low'), findsOneWidget);
    expect(moods.saved, [4, 1]);
  });

  testWidgets('a check-in that fails to save does not stay lit as saved', (
    tester,
  ) async {
    final moods = _Moods()..saveFails = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: HomeTab(practice: _NoPractice(), mood: moods)),
      ),
    );
    await tester.pumpAndSettle();
    MoodFace face(String label) => tester.widget<MoodFace>(
          find
              .descendant(
                of: find.byType(HomeTab),
                matching: find.byWidgetPredicate(
                  (w) => w is MoodFace && w.level.label == label,
                ),
              )
              .first,
        );

    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn\'t save your mood — check your connection.'),
        findsOneWidget);
    // Back to nothing picked: the five faces, every one in full colour.
    expect(find.text('Feeling great'), findsNothing);
    expect(face('Great').dimmed, isFalse);
    expect(face('Awful').dimmed, isFalse);

    moods.saveFails = false;
    await tester.tap(find.text('Great'));
    await tester.pumpAndSettle();
    expect(moods.saved, [4]);
    expect(find.text('Feeling great'), findsOneWidget);
  });

  testWidgets('two picks whose saves fail in turn leave nothing lit', (
    tester,
  ) async {
    final moods = _Moods()..hold = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: HomeTab(practice: _NoPractice(), mood: moods)),
      ),
    );
    await tester.pumpAndSettle();
    MoodFace face(String label) => tester.widget<MoodFace>(
          find
              .descendant(
                of: find.byType(HomeTab),
                matching: find.byWidgetPredicate(
                  (w) => w is MoodFace && w.level.label == label,
                ),
              )
              .first,
        );
    // The card folding or unfolding: a frame to start, then its length.
    Future<void> fold() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tester.tap(find.text('Great'));
    await fold();
    await tester.tap(find.text('Change'));
    await fold();
    await tester.tap(find.text('Good'));
    await fold();
    expect(moods.held, hasLength(2));
    moods.held[0].completeError(Exception('offline'));
    await tester.pump();
    moods.held[1].completeError(Exception('offline'));
    await tester.pumpAndSettle();
    // Neither was saved, so neither stays lit.
    expect(find.textContaining('Feeling '), findsNothing);
    expect(face('Great').dimmed, isFalse);
    expect(face('Good').dimmed, isFalse);
    expect(face('Awful').dimmed, isFalse);
  });

  testWidgets('an older failed save does not undo a newer one that went '
      'through', (tester) async {
    final moods = _Moods()..hold = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: HomeTab(practice: _NoPractice(), mood: moods)),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> fold() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    await tester.tap(find.text('Low'));
    await fold();
    await tester.tap(find.text('Change'));
    await fold();
    await tester.tap(find.text('Low'));
    await fold();
    moods.held[1].complete();
    await tester.pump();
    moods.held[0].completeError(Exception('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Feeling low'), findsOneWidget);
  });

  group('Home catches up', () {
    late int fetches;
    late _Moods moods;
    late ValueNotifier<int> shown;

    setUp(() {
      fetches = 0;
      moods = _Moods();
      shown = ValueNotifier(0);
    });

    Widget home() => MaterialApp(
          theme: buildAppTheme(),
          navigatorObservers: [appRouteObserver],
          home: Scaffold(
            body: HomeTab(
              practice: _NoPractice(),
              mood: moods,
              therapyRequests: () async {
                fetches++;
                return const <TherapyRequest>[];
              },
              reselected: shown,
            ),
          ),
        );

    MoodFace face(WidgetTester tester, String label) =>
        tester.widget<MoodFace>(
          find
              .descendant(
                of: find.byType(HomeTab),
                matching: find.byWidgetPredicate(
                  (w) => w is MoodFace && w.level.label == label,
                ),
              )
              .first,
        );

    testWidgets('when a page opened on it is closed', (tester) async {
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      expect(fetches, 1);

      final navigator = Navigator.of(tester.element(find.byType(HomeTab)));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('A practice')),
        ),
      );
      await tester.pumpAndSettle();
      expect(fetches, 1);
      navigator.pop();
      await tester.pumpAndSettle();
      expect(fetches, 2);

      // Every time, however soon.
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('A course')),
        ),
      );
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();
      expect(fetches, 3);

      // A sheet isn't a page.
      showModalBottomSheet<void>(
        context: tester.element(find.byType(HomeTab)),
        builder: (_) => const Text('A sheet'),
      );
      await tester.pumpAndSettle();
      navigator.pop();
      await tester.pumpAndSettle();
      expect(fetches, 3);
    });

    testWidgets('back in the app or on the tab, unless that was moments ago',
        (tester) async {
      final pumped = clock;
      var later = Duration.zero;
      await withClock(Clock(() => pumped.now().add(later)), () async {
        await tester.pumpWidget(home());
        await tester.pumpAndSettle();
        expect(fetches, 1);

        later += const Duration(seconds: 10);
        _awayAndBack(tester);
        await tester.pumpAndSettle();
        expect(fetches, 1);

        later += const Duration(minutes: 5);
        _awayAndBack(tester);
        await tester.pumpAndSettle();
        expect(fetches, 2);

        shown.value++;
        await tester.pumpAndSettle();
        expect(fetches, 2);

        later += const Duration(minutes: 1);
        shown.value++;
        await tester.pumpAndSettle();
        expect(fetches, 3);
      });
    });

    testWidgets('and yesterday\'s check-in isn\'t lit today', (tester) async {
      var now = DateTime(2026, 11, 19, 21);
      moods.today = 3;
      await withClock(Clock(() => now), () async {
        await tester.pumpWidget(home());
        await tester.pumpAndSettle();
        expect(find.text('Feeling good'), findsOneWidget);

        // The next morning, and the server can't be reached: the check-in
        // goes dark anyway.
        now = DateTime(2026, 11, 20, 7);
        moods.offline = true;
        _awayAndBack(tester);
        await tester.pumpAndSettle();
        expect(find.textContaining('Feeling '), findsNothing);
        expect(face(tester, 'Good').dimmed, isFalse);
        expect(face(tester, 'Great').dimmed, isFalse);

        // Today's own, once it's there.
        moods
          ..offline = false
          ..today = 1;
        now = now.add(const Duration(minutes: 1));
        _awayAndBack(tester);
        await tester.pumpAndSettle();
        expect(find.text('Feeling low'), findsOneWidget);
      });
    });
  });
}
