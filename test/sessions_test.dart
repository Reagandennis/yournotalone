import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:yournotalone/account/local_data.dart';
import 'package:yournotalone/billing/purchases_service.dart';
import 'package:yournotalone/brand.dart';
import 'package:yournotalone/design/components.dart';
import 'package:yournotalone/discover/content_index.dart';
import 'package:yournotalone/discover/content_widgets.dart';
import 'package:yournotalone/discover/saved_store.dart';
import 'package:yournotalone/discover/usage_store.dart';
import 'package:yournotalone/l10n/l10n.dart';
import 'package:yournotalone/meditation/breath_line.dart';
import 'package:yournotalone/meditation/meditations_screen.dart';
import 'package:yournotalone/meditation/session_widgets.dart';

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

  setUp(() {
    // A free plan, nothing opened or saved by the test before.
    SharedPreferences.setMockInitialValues({});
    SavedStore.instance.reset();
    PurchasesService.instance.isPro.value = false;
  });
  tearDown(() => PurchasesService.instance.isPro.value = false);

  Widget wrap(Widget screen) =>
      MaterialApp(theme: buildAppTheme(), home: screen);

  /// Tall enough to lay the whole library out, so nothing is left unbuilt
  /// below the fold.
  Future<void> open(WidgetTester tester, Widget screen) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 3600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(screen));
    await tester.pumpAndSettle();
  }

  List<SessionTile> tiles(WidgetTester tester) =>
      tester.widgetList<SessionTile>(find.byType(SessionTile)).toList();

  Finder chip(String label) => find.widgetWithText(TagPill, label);

  ContentItem session(String id) =>
      sessionItems().firstWhere((item) => item.id == id);

  testWidgets('the library runs from the shortest to the longest, with what '
      'is free gathered first', (tester) async {
    await open(tester, const MeditationsScreen());

    final all = sessionItems();
    expect(all.map((i) => i.kind).toSet(), sessionKinds);
    final free = [
      for (final item in all)
        if (!item.premium) item,
    ];
    expect(free, isNotEmpty);

    List<ContentItem> under(String source) => [
      for (final tile in tiles(tester))
        if (tile.source == source) tile.item,
    ];
    expect(find.text('Free to try'), findsOneWidget);
    expect(under('sessions:free').map((i) => i.id), free.map((i) => i.id));

    // Every session is under exactly one length, shortest group first.
    final short = under('sessions:short');
    final medium = under('sessions:medium');
    final long = under('sessions:long');
    expect(short.every((i) => i.minutes! < 5), isTrue);
    expect(medium.every((i) => i.minutes! >= 5 && i.minutes! <= 10), isTrue);
    expect(long.every((i) => i.minutes! > 10), isTrue);
    expect(short.length + medium.length + long.length, all.length);
    expect(
      tester.getTopLeft(find.text('Under 5 min')).dy,
      lessThan(tester.getTopLeft(find.text('5–10 min')).dy),
    );
    expect(
      tester.getTopLeft(find.text('5–10 min')).dy,
      lessThan(tester.getTopLeft(find.text('Over 10 min')).dy),
    );
    // Within a length, what a free plan opens comes first.
    expect(short.first.premium, isFalse);
    expect(short.skipWhile((i) => !i.premium).every((i) => i.premium), isTrue);
    // Nothing opened yet.
    expect(find.text('Your recent sessions'), findsNothing);
  });

  testWidgets('with a plan there is no "free" group and nothing is locked', (
    tester,
  ) async {
    PurchasesService.instance.isPro.value = true;
    await open(tester, const MeditationsScreen());
    expect(find.text('Free to try'), findsNothing);
    expect(find.byType(ThumbLock), findsNothing);
    expect(tiles(tester).length, sessionItems().length);
  });

  testWidgets('opened on a need, it shows only what answers it, and the '
      'tiles say so', (tester) async {
    await open(tester, const MeditationsScreen(need: Need.sleep));

    final shown = tiles(tester);
    expect(shown, isNotEmpty);
    expect(shown.every((t) => t.item.needs.contains(Need.sleep)), isTrue);
    expect(
      shown.map((t) => t.item.id).toSet(),
      sessionsFor(Need.sleep, sessionItems()).map((i) => i.id).toSet(),
    );
    expect(shown.every((t) => t.source == 'sessions:need:sleep'), isTrue);
    expect(tester.widget<TagPill>(chip("Can't sleep")).selected, isTrue);
    expect(find.text('Free to try'), findsNothing);
    expect(find.textContaining("· Can't sleep"), findsNWidgets(shown.length));

    // Another chip, then back to everything.
    await tester.tap(chip('Anxious'));
    await tester.pumpAndSettle();
    expect(
      tiles(tester).every((t) => t.item.needs.contains(Need.anxious)),
      isTrue,
    );
    await tester.tap(chip('All'));
    await tester.pumpAndSettle();
    expect(find.text('Free to try'), findsOneWidget);
  });

  testWidgets('search finds a session by its name and by what it is for', (
    tester,
  ) async {
    await open(tester, const MeditationsScreen());

    await tester.enterText(find.byType(TextField), 'scan');
    await tester.pumpAndSettle();
    expect(tiles(tester).map((t) => t.item.title), ['Body scan']);
    expect(tiles(tester).single.source, 'sessions:search');
    // Typing searches everything: the chips step aside.
    expect(chip('All'), findsNothing);

    await tester.enterText(find.byType(TextField), 'angry');
    await tester.pumpAndSettle();
    final angry = tiles(tester);
    expect(
      angry.map((t) => t.item.id).toSet(),
      sessionsFor(Need.angry, sessionItems()).map((i) => i.id).toSet(),
    );
    // The tiles say the need that was typed, not each one's first.
    expect(find.textContaining('· Angry'), findsNWidgets(angry.length));

    await tester.enterText(find.byType(TextField), 'whale');
    await tester.pumpAndSettle();
    expect(tiles(tester), isEmpty);
    expect(find.text('No sessions match “whale”.'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(chip('All'), findsOneWidget);
    expect(find.text('Free to try'), findsOneWidget);
  });

  testWidgets('the heart on a tile keeps it under Saved', (tester) async {
    await open(tester, const MeditationsScreen());

    await tester.ensureVisible(chip('Saved'));
    await tester.tap(chip('Saved'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Nothing saved yet. Tap the heart on a session to keep it here.',
      ),
      findsOneWidget,
    );

    await tester.ensureVisible(chip('All'));
    await tester.tap(chip('All'));
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(SessionTile, 'Body scan');
    await tester.tap(
      find.descendant(
        of: tile,
        matching: find.byTooltip(_en.contentSaveTooltip),
      ),
    );
    await tester.pumpAndSettle();
    expect(SavedStore.instance.value, contains('meditation:Body scan'));

    await tester.ensureVisible(chip('Saved'));
    await tester.tap(chip('Saved'));
    await tester.pumpAndSettle();
    expect(tiles(tester).map((t) => t.item.title), ['Body scan']);
    expect(tiles(tester).single.source, 'sessions:saved');
  });

  testWidgets('what was opened last leads the library', (tester) async {
    SharedPreferences.setMockInitialValues({
      'discover.starts': jsonEncode([
        {'id': 'meditation:Gratitude', 's': '2026-12-25T21:40:00.000'},
        {'id': 'breathing:Box breathing', 's': '2026-12-25T08:00:00.000'},
      ]),
    });
    await open(tester, const MeditationsScreen());
    expect(find.text('Your recent sessions'), findsOneWidget);
    expect(
      [
        for (final tile in tiles(tester))
          if (tile.source == 'sessions:recent') tile.item.title,
      ],
      ['Gratitude', 'Box breathing'],
    );
    expect(
      tester.getTopLeft(find.text('Your recent sessions')).dy,
      lessThan(tester.getTopLeft(find.text('Free to try')).dy),
    );
  });

  testWidgets('a breathing tile draws its rhythm; a locked tile shows a lock', (
    tester,
  ) async {
    await open(tester, const MeditationsScreen());

    BreathLinePainter? lineOn(String title) {
      final paints = tester.widgetList<CustomPaint>(
        find.descendant(
          of: find.widgetWithText(SessionTile, title).first,
          matching: find.byType(CustomPaint),
        ),
      );
      for (final paint in paints) {
        if (paint.painter case final BreathLinePainter line) return line;
      }
      return null;
    }

    final box = lineOn('Box breathing')!;
    expect(
      [
        box.pattern.inhale,
        box.pattern.holdIn,
        box.pattern.exhale,
        box.pattern.holdOut,
      ],
      [4, 4, 4, 4],
    );
    expect(lineOn('Body scan'), isNull);

    Finder lockOn(String title) => find.descendant(
      of: find.widgetWithText(SessionTile, title).first,
      matching: find.byType(ThumbLock),
    );
    expect(lockOn('Body scan'), findsOneWidget);
    expect(lockOn('Box breathing'), findsNothing);
  });

  // The last widget test here on purpose: it loads the app's real font,
  // which stays loaded, and the placeholder font tests draw with is far
  // wider than any real one.
  testWidgets('on a small phone with large text a tile still says all of it', (
    tester,
  ) async {
    final poppins = FontLoader('Poppins');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      poppins.addFont(rootBundle.load('assets/fonts/Poppins-$weight.ttf'));
    }
    await tester.runAsync(poppins.load);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 5200);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: const MeditationsScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final lines = tester.renderObjectList<RenderParagraph>(
      find.descendant(
        of: find.byType(SessionTile),
        matching: find.textContaining(' · '),
      ),
    );
    expect(lines.length, greaterThan(sessionItems().length));
    for (final line in lines) {
      expect(line.didExceedMaxLines, isFalse, reason: line.text.toPlainText());
    }
  });

  test('a tile says how long, and one thing it is for', () {
    final box = session('breathing:Box breathing');
    expect(box.needs.first, Need.anxious);
    expect(SessionTile.metaOf(box, _en), '3 min · Anxious');
    // The need the list was picked for, when the session answers it.
    expect(
      SessionTile.metaOf(box, _en, forNeed: Need.stressed),
      '3 min · Stressed',
    );
    // Its own first when it doesn't.
    expect(
      SessionTile.metaOf(box, _en, forNeed: Need.urges),
      '3 min · Anxious',
    );
  });

  test('doors go to the needs enough sessions answer, the person\'s own '
      'reasons first', () {
    final all = sessionItems();
    final plain = sessionNeeds(all, goals: const {});
    expect(plain, isNotEmpty);
    expect(plain.length, lessThanOrEqualTo(6));
    for (final need in plain) {
      expect(sessionsFor(need, all).length, greaterThanOrEqualTo(3));
    }
    // A need only a session or two answer gets no door.
    final thin = Need.values.where((n) {
      final held = sessionsFor(n, all).length;
      return held > 0 && held < 3;
    });
    expect(thin, isNotEmpty);
    expect(plain.toSet().intersection(thin.toSet()), isEmpty);

    // Someone here for the last of them sees it first.
    final theirs = plain.last;
    expect(sessionNeeds(all, goals: {theirs}).first, theirs);
    expect(sessionNeeds(all, goals: {theirs}).toSet(), plain.toSet());
  });

  test('sessions for the hour leave out the ones made for another', () {
    final night = sessionsForNow(DateTime(2026, 12, 26, 23));
    expect(night, isNotEmpty);
    expect(
      night.every(
        (i) => i.dayParts.isEmpty || i.dayParts.contains(DayPart.night),
      ),
      isTrue,
    );
    expect(night.map((i) => i.title), isNot(contains('Morning grounding')));
    // With a plan, the ones made for the hour lead.
    PurchasesService.instance.isPro.value = true;
    expect(
      sessionsForNow(DateTime(2026, 12, 26, 23)).first.dayParts,
      contains(DayPart.night),
    );
  });

  test('the sessions opened last: newest first, each once, capped', () async {
    final usage = UsageStore.instance;
    expect(await usage.recentTimed(), isEmpty);

    final at = DateTime(2026, 12, 26, 9);
    Future<void> started(String id, int minute) =>
        usage.noteStarted(session(id), now: at.add(Duration(minutes: minute)));
    await started('breathing:Box breathing', 0);
    await started('meditation:Body scan', 1);
    await started('breathing:Box breathing', 2);
    await started('meditation:Gratitude', 3);

    expect(await usage.recentTimed(), [
      'meditation:Gratitude',
      'breathing:Box breathing',
      'meditation:Body scan',
    ]);
    expect(await usage.recentTimed(max: 2), [
      'meditation:Gratitude',
      'breathing:Box breathing',
    ]);
  });

  test('what was opened is kept with the account\'s own things', () {
    expect(LocalData.isPersonal('discover.starts'), isTrue);
  });
}
