import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:yournotalone/brand.dart';
import 'package:yournotalone/courses/course_catalog.dart';
import 'package:yournotalone/design/components.dart';
import 'package:yournotalone/design/tokens.dart';
import 'package:yournotalone/discover/content_index.dart';
import 'package:yournotalone/discover/content_widgets.dart';
import 'package:yournotalone/discover/usage_store.dart';
import 'package:yournotalone/explore/pillar_pages.dart';
import 'package:yournotalone/explore/pillar_screen.dart';
import 'package:yournotalone/home/explore_tab.dart';
import 'package:yournotalone/l10n/l10n.dart';
import 'package:yournotalone/journal/journal_hub_screen.dart';
import 'package:yournotalone/journal/journal_prompts.dart';
import 'package:yournotalone/meditation/breathing_screen.dart';
import 'package:yournotalone/meditation/meditation_catalog.dart';
import 'package:yournotalone/sleep/sleep_screen.dart';
import 'package:yournotalone/sounds/recent_sounds.dart';
import 'package:yournotalone/sounds/sound_player.dart';
import 'package:yournotalone/sounds/sound_widgets.dart';
import 'package:yournotalone/sounds/sounds_catalog.dart';
import 'package:yournotalone/sounds/sounds_screen.dart';
import 'package:yournotalone/content/content_catalog.dart';

final _en = lookupAppLocalizations(const Locale('en'));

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

  Widget wrap(Widget screen) => MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: SafeArea(child: screen)),
      );

  /// Brings [finder] into the small test viewport before asserting on it.
  Future<Finder> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      120,
      scrollable: find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    return finder;
  }

  testWidgets('a need chip opens everything tagged for it', (tester) async {
    await tester.pumpWidget(wrap(const ExploreTab()));
    await tester.pumpAndSettle();

    expect(find.text('What do you need right now?'), findsOneWidget);
    await tester.tap(find.text(Need.sleep.label(_en)));
    await tester.pumpAndSettle();

    expect(find.byType(ContentListScreen), findsOneWidget);
    final sleep = [
      for (final item in contentIndex)
        if (item.needs.contains(Need.sleep)) item,
    ];
    expect(find.text(countLine(sleep)), findsOneWidget);
    // Free items lead, so the first thing a free user sees opens.
    expect(find.text('Wind-down plan'), findsOneWidget);
  });

  testWidgets('length filters narrow a list', (tester) async {
    await tester.pumpWidget(wrap(
      ContentListScreen.forNeed(Need.sleep),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text(LengthFilter.long.label(_en)));
    await tester.pumpAndSettle();
    // Deep rest is 15 minutes; the 3-minute habits check is gone.
    expect(find.text('Deep rest'), findsOneWidget);
    expect(find.text('Sleep habits check'), findsNothing);
  });

  testWidgets('the four pillars are four doors, and each opens its page',
      (tester) async {
    await tester.pumpWidget(wrap(const ExploreTab()));
    await tester.pumpAndSettle();

    expect(find.byType(PillarDoor), findsNWidgets(4));
    for (final page in pillarPages) {
      final door = find.widgetWithText(PillarDoor, page.title(_en));
      await tester.ensureVisible(door);
      await tester.pumpAndSettle();
      await tester.tap(door);
      await tester.pumpAndSettle();

      final screen = tester.widget<PillarScreen>(find.byType(PillarScreen));
      expect(screen.page.pillar, page.pillar);
      expect(find.text(page.intro(_en)), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a pillar page starts with something free, then its shelves',
      (tester) async {
    final page = pageOf(Pillar.meditate);
    await tester.pumpWidget(wrap(PillarScreen(page: page)));
    await tester.pumpAndSettle();

    // "Start here" is free, so the first thing a free user taps opens.
    final start = page.startHere(const [])!;
    expect(start.premium, isFalse);
    expect(find.text('Start here'), findsOneWidget);
    expect(find.text(start.title), findsOneWidget);

    // A shelf shows a few, free ones first, without repeating the start.
    final sessions = page.itemsOf(page.shelves.first);
    expect(sessions.first.premium, isFalse);
    expect(
      sessions.skipWhile((i) => !i.premium).every((i) => i.premium),
      isTrue,
      reason: 'free first, then the rest',
    );
    expect(find.text('Guided meditations'), findsOneWidget);
    expect(await scrollTo(tester, find.text('Breathing exercises')),
        findsOneWidget);

    // "See all" opens the whole shelf, counted from the index.
    final rhythms = [
      for (final item in contentIndex)
        if (item.kind == ContentKind.breathing) item,
    ];
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(SectionTitle, 'Breathing exercises'),
        matching: find.text('See all'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ContentListScreen), findsOneWidget);
    expect(find.text(countLine(rhythms)), findsOneWidget);
    expect(find.text(breathPatterns.first.title), findsOneWidget);

    // Items open directly; a locked one shows the upgrade sheet.
    await tester.tap(find.text('4-7-8 calm'));
    await tester.pumpAndSettle();
    expect(find.text('This is part of Premium'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Box breathing'));
    // Not pumpAndSettle: the session screen animates its backdrop forever.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(BreathingScreen), findsOneWidget);
  });

  group('the sounds on the Wellbeing page', () {
    Future<void> open(WidgetTester tester, DateTime at) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 3000);
      addTearDown(tester.view.reset);
      await withClock(Clock.fixed(at), () async {
        await tester.pumpWidget(
          wrap(PillarScreen(page: pageOf(Pillar.wellbeing))),
        );
        await tester.pumpAndSettle();
      });
    }

    List<SoundTile> row(WidgetTester tester) =>
        tester.widgetList<SoundTile>(find.byType(SoundTile)).toList();

    int count(SoundCategory category) =>
        soundLibrary.where((s) => s.category == category).length;

    testWidgets('three doors by mood, and a few that suit the hour',
        (tester) async {
      await open(tester, DateTime(2026, 12, 26, 23));

      // Every sound is behind one of the three doors.
      expect(
        SoundCategory.values.map(count).reduce((a, b) => a + b),
        soundLibrary.length,
      );
      expect(find.text('Good for tonight'), findsOneWidget);
      expect(find.text('Recently played'), findsNothing);
      final tiles = row(tester);
      expect(tiles, isNotEmpty);
      expect(tiles.length, lessThanOrEqualTo(SoundsShelf.rowLength));
      expect(
        tiles.every((t) => t.sound.category == SoundCategory.sleep),
        isTrue,
      );
      expect(tiles.first.source, 'pillar:wellbeing:loops');
      // Sleep holds a piece tagged for the morning: not at this hour.
      final morningOnly = contentIndex.firstWhere(
        (i) =>
            i.kind == ContentKind.sound &&
            i.needs.isNotEmpty &&
            i.dayParts.length == 1 &&
            i.dayParts.contains(DayPart.morning) &&
            soundLibrary.any(
              (s) => s.id == i.id && s.category == SoundCategory.sleep,
            ),
      );
      expect(tiles.map((t) => t.sound.id), isNot(contains(morningOnly.id)));
      // Not the one already under "Start here".
      final start = pageOf(Pillar.wellbeing).startHere(const [])!;
      expect(tiles.map((t) => t.sound.id), isNot(contains(start.id)));

      // A door opens the library on its mood.
      final door = find.ancestor(
        of: find.text('${count(SoundCategory.sleep)} sounds'),
        matching: find.byType(InkWell),
      );
      await tester.tap(door.first);
      await tester.pumpAndSettle();
      expect(
        tester.widget<SoundsScreen>(find.byType(SoundsScreen)).category,
        SoundCategory.sleep,
      );
    });

    testWidgets('by day the row is for working to', (tester) async {
      await open(tester, DateTime(2026, 12, 26, 10));
      expect(find.text('Good for this morning'), findsOneWidget);
      expect(
        row(tester).every((t) => t.sound.category == SoundCategory.focus),
        isTrue,
      );
      // On a free plan, what can be played comes first.
      expect(row(tester).first.sound.premium, isFalse);
    });

    testWidgets('what was played last has a row of its own, above',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        RecentSounds.storageKey: ['sound:Rainfall', 'sound-clean-code'],
      });
      await open(tester, DateTime(2026, 12, 26, 10));
      expect(find.text('Recently played'), findsOneWidget);
      expect(find.text('Good for this morning'), findsOneWidget);
      final titles = row(tester).map((t) => t.sound.title).toList();
      expect(titles.take(2), ['Rainfall', 'Clean code']);
      // The hour's row doesn't repeat them.
      expect(titles.where((t) => t == 'Clean code'), hasLength(1));
      expect(titles.length, greaterThan(2));
    });

    testWidgets('starting a sound leaves the rows as they were',
        (tester) async {
      await open(tester, DateTime(2026, 12, 26, 10));
      final before = row(tester).map((t) => t.sound.id).toList();

      await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(SoundPlayer.instance.nowPlaying.value, isNotNull);
      expect(RecentSounds.instance.value, hasLength(1));
      expect(row(tester).map((t) => t.sound.id), before);
      expect(find.text('Recently played'), findsNothing);
      await SoundPlayer.instance.stop();
    });

    testWidgets('See all still opens the whole library', (tester) async {
      await open(tester, DateTime(2026, 12, 26, 10));
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(SectionTitle, 'Sounds'),
          matching: find.text('See all'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<SoundsScreen>(find.byType(SoundsScreen)).category,
        isNull,
      );
    });
  });

  testWidgets('a locked row shows a lock, and not the word Premium',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(wrap(
      ContentListScreen.forNeed(Need.sleep),
    ));
    await tester.pumpAndSettle();

    final sleep = [
      for (final item in contentIndex)
        if (item.needs.contains(Need.sleep)) item,
    ];
    expect(sleep.any((i) => i.premium), isTrue);
    expect(find.text('Premium'), findsNothing);
    // Said to a screen reader, though: the lock isn't only a picture.
    expect(find.bySemanticsLabel(RegExp('Premium')), findsWidgets);
    semantics.dispose();
  });

  testWidgets('every pillar has something free to start with', (tester) async {
    for (final page in pillarPages) {
      expect(
        page.startHere(const []),
        isNotNull,
        reason: '${page.pillar.name} has nothing free',
      );
      for (final shelf in page.shelves) {
        expect(
          page.itemsOf(shelf),
          isNotEmpty,
          reason: '${page.pillar.name}/${shelf.id} is empty',
        );
      }
    }
    // What they came for leads, when the pillar has something for it.
    final forSleep = pageOf(Pillar.wellbeing).startHere(const [Need.sleep])!;
    expect(forSleep.needs, contains(Need.sleep));
    expect(forSleep.premium, isFalse);
  });

  testWidgets('nothing in the index is left without a shelf', (tester) async {
    final shelved = {
      for (final page in pillarPages)
        for (final shelf in page.shelves)
          for (final item in page.itemsOf(shelf)) item.id,
    };
    expect(
      [
        for (final item in contentIndex)
          if (!shelved.contains(item.id)) '${item.kind.name}: ${item.title}',
      ],
      isEmpty,
    );
  });

  testWidgets('journal & mood leads to the journal, a blank page and the hub',
      (tester) async {
    await tester.pumpWidget(wrap(const ExploreTab()));
    await tester.pumpAndSettle();

    await tester.tap(
      await scrollTo(tester, find.widgetWithText(PillarDoor, 'Journal & mood')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PillarScreen), findsOneWidget);
    expect(find.text('My journal'), findsOneWidget);
    expect(find.text('Free write'), findsOneWidget);
    expect(await scrollTo(tester, find.text('Mood history')), findsOneWidget);

    // The prompts keep their own screen, in their groups.
    await scrollTo(tester, find.text('Journal prompts'));
    await tester.tap(
      find.descendant(
        of: find.widgetWithText(SectionTitle, 'Journal prompts'),
        matching: find.text('See all'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(JournalHubScreen), findsOneWidget);
    expect(promptGroups, isNotEmpty);
  });

  testWidgets('one shelf holds the courses and the toolkits, each labelled',
      (tester) async {
    await tester.pumpWidget(wrap(const ExploreTab()));
    await tester.pumpAndSettle();

    await scrollTo(tester, find.text('Programs'));
    for (final course in courses) {
      expect(await scrollTo(tester, find.text(course.title)), findsOneWidget);
    }
    expect(find.text('7-day course'), findsNWidgets(courses.length));
    for (final kit in ['Sleep better', 'Manage stress', 'CBT thought tools']) {
      expect(await scrollTo(tester, find.text(kit)), findsOneWidget);
    }
    expect(find.text('Toolkit'), findsNWidgets(3));

    await tester.tap(find.text('Sleep better'));
    await tester.pumpAndSettle();
    expect(find.byType(SleepScreen), findsOneWidget);
  });

  testWidgets('search opens the item itself and remembers the query',
      (tester) async {
    await tester.pumpWidget(wrap(const ExploreTab()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    // Before typing: a way in by need.
    expect(find.text('Try searching for'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'box');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Box breathing'));
    // Not pumpAndSettle: the session screen animates its backdrop forever.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(BreathingScreen), findsOneWidget);

    expect(await UsageStore.instance.recentSearches(), ['box']);
  });

  testWidgets('search finds things by need, too', (tester) async {
    await tester.pumpWidget(wrap(const ExploreTab()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'panick');
    await tester.pumpAndSettle();
    expect(find.text('Panic reset'), findsOneWidget);
    expect(find.text('Grounding: 5-4-3-2-1'), findsOneWidget);
  });

  test('search puts matching titles first, and sounds after the rest', () {
    ContentItem item(String title, ContentKind kind, [Set<Need>? needs]) =>
        ContentItem(
          kind: kind,
          title: title,
          blurb: '',
          icon: Icons.circle,
          accent: Colors.black,
          premium: false,
          open: (_) {},
          needs: needs ?? const {},
        );
    final items = [
      item('Rain at night', ContentKind.sound, {Need.panic}),
      item('Box breathing', ContentKind.breathing, {Need.panic}),
      item('Panic sound', ContentKind.sound),
      item('Panic reset', ContentKind.breathing),
      item('Grounding', ContentKind.tool, {Need.panic}),
      item('Notebook', ContentKind.prompt),
    ];
    expect(searchContent(items, 'panic').map((i) => i.title), [
      'Panic reset',
      'Panic sound',
      'Box breathing',
      'Grounding',
      'Rain at night',
    ]);
  });
}
