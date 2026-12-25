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
