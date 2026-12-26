import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:yournotalone/account/local_data.dart';
import 'package:yournotalone/brand.dart';
import 'package:yournotalone/content/content_catalog.dart';
import 'package:yournotalone/design/components.dart';
import 'package:yournotalone/discover/content_widgets.dart';
import 'package:yournotalone/discover/saved_store.dart';
import 'package:yournotalone/media/media_links.dart';
import 'package:yournotalone/media/media_source.dart';
import 'package:yournotalone/meditation/meditation_catalog.dart';
import 'package:yournotalone/practice/practice_repository.dart';
import 'package:yournotalone/sounds/player_screen.dart';
import 'package:yournotalone/sounds/recent_sounds.dart';
import 'package:yournotalone/sounds/sound_player.dart';
import 'package:yournotalone/sounds/sound_widgets.dart';
import 'package:yournotalone/sounds/sounds_catalog.dart';
import 'package:yournotalone/sounds/sounds_screen.dart';

import 'audio_fakes.dart';

/// A repository whose writes never come back — a dead connection.
class _StuckPractice extends PracticeRepository {
  final logged = <(String, double)>[];

  @override
  Future<void> logSession({
    required PracticeKind kind,
    required String slug,
    required String title,
    required double minutes,
  }) async {
    logged.add((title, minutes));
    await Completer<void>().future;
  }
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

  setUp(() {
    // Nothing played or saved by the test before.
    SharedPreferences.setMockInitialValues({});
    RecentSounds.instance.reset();
    SavedStore.instance.reset();
    freshNowPlaying();
    resetSoundPlayer();
    SoundPlayer.instance
      ..clock = DateTime.now
      ..practice = PracticeRepository();
    return SoundPlayer.instance.stop();
  });
  tearDown(resetSoundPlayer);

  test('pausing and stopping never wait on the practice write', () async {
    final practice = _StuckPractice();
    var now = DateTime(2026, 9, 18, 21);
    final player = SoundPlayer.instance
      ..practice = practice
      ..clock = () => now;

    final sound = soundLibrary.first;
    await player.play(sound.asset);
    now = now.add(const Duration(minutes: 5));

    // The write hangs forever; pause must not.
    await player.pause().timeout(const Duration(seconds: 1));
    expect(player.paused.value, isTrue);
    expect(practice.logged, [(sound.title, 5.0)]);

    // Resume, listen on, and stop: same again.
    await player.resume();
    now = now.add(const Duration(minutes: 4));
    await player.stop().timeout(const Duration(seconds: 1));
    expect(player.nowPlaying.value, isNull);
    expect(practice.logged, hasLength(2));
    expect(practice.logged.last.$2, 4.0);
  });

  Widget wrap(Widget screen) =>
      MaterialApp(theme: buildAppTheme(), home: screen);

  test('every catalogued sound ships as a real asset', () {
    for (final sound in [...soundsCatalog.map((s) => s.asset), chimeAsset]) {
      final file = File(sound);
      expect(file.existsSync(), isTrue, reason: 'missing asset: $sound');
      expect(file.lengthSync(), greaterThan(10 * 1024), reason: 'stub: $sound');
    }
  });

  // Rainfall and white noise are the sounds people reach for most, to
  // sleep or to focus: free, like Deep focus, not behind the paywall.
  test('three sounds are free to try, the rest are Premium', () {
    final free = soundsCatalog.where((s) => !s.premium).toList();
    expect(free.map((s) => s.title), ['Deep focus', 'White noise', 'Rainfall']);
    expect(soundsCatalog.length, 13);
  });

  /// A phone tall enough to build every group at once.
  void tallPhone(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 4200);
    addTearDown(tester.view.reset);
  }

  Finder tileOf(String title) => find.widgetWithText(SoundTile, title);
  Finder chip(String label) => find.widgetWithText(TagPill, label);
  Sound named(String title) =>
      soundLibrary.firstWhere((s) => s.title == title);

  testWidgets('the library groups every sound by mood, free ones gathered first',
      (tester) async {
    tallPhone(tester);
    await tester.pumpWidget(wrap(const SoundsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Wellbeing sounds'), findsOneWidget);
    for (final sound in soundLibrary) {
      expect(tileOf(sound.title), findsWidgets, reason: sound.title);
    }
    // On a free plan what can be played leads, and is in its group too.
    expect(find.text('Free to play'), findsOneWidget);
    expect(find.text('Recently played'), findsNothing);
    expect(tileOf('Deep focus'), findsNWidgets(2));
    final tiles = tester.widgetList<SoundTile>(find.byType(SoundTile)).toList();
    final free = soundLibrary.where((s) => !s.premium).toList();
    expect(tiles.take(free.length).map((t) => t.sound.id), free.map((s) => s.id));
    // Then the three moods, each with its own first free sound in front.
    expect(
      tiles.skip(free.length).map((t) => t.sound.category).toSet().toList(),
      SoundCategory.inOrder,
    );

    // A locked sound carries the lock where the play button would be; a
    // free one doesn't. The word "Premium" waits until one is opened.
    Finder lockIn(String title) => find.descendant(
          of: tileOf(title).first,
          matching: find.byType(LockMark),
        );
    expect(find.text('Premium'), findsNothing);
    expect(lockIn('Deep focus'), findsNothing);
    expect(lockIn('White noise'), findsOneWidget);
    expect(
      find.descendant(
        of: tileOf('White noise'),
        matching: find.byIcon(Icons.play_arrow_rounded),
      ),
      findsNothing,
    );

    // Filter down to Sleep.
    await tester.tap(chip('Sleep'));
    await tester.pumpAndSettle();
    expect(tileOf('Rainfall'), findsOneWidget);
    expect(tileOf('Crickets at night'), findsOneWidget);
    expect(tileOf('Deep focus'), findsNothing);
    expect(find.text('Free to play'), findsNothing);

    // Back to all.
    await tester.tap(chip('All'));
    await tester.pumpAndSettle();
    expect(tileOf('Deep focus'), findsNWidgets(2));
  });

  testWidgets('opened on a mood, the library shows that mood',
      (tester) async {
    tallPhone(tester);
    await tester.pumpWidget(
      wrap(const SoundsScreen(category: SoundCategory.calm)),
    );
    await tester.pumpAndSettle();

    expect(tester.widget<TagPill>(chip('Calm')).selected, isTrue);
    final tiles = tester.widgetList<SoundTile>(find.byType(SoundTile)).toList();
    expect(tiles, isNotEmpty);
    expect(tiles.every((t) => t.sound.category == SoundCategory.calm), isTrue);
    // What a free plan can play is first.
    expect(tiles.first.sound.premium, isFalse);
    expect(
      tiles.skipWhile((t) => !t.sound.premium).every((t) => t.sound.premium),
      isTrue,
    );
  });

  testWidgets('search finds a sound by name, whatever mood is picked',
      (tester) async {
    tallPhone(tester);
    await tester.pumpWidget(
      wrap(const SoundsScreen(category: SoundCategory.focus)),
    );
    await tester.pumpAndSettle();
    expect(tileOf('Rainfall'), findsNothing);

    await tester.enterText(find.byType(TextField), 'rain');
    await tester.pumpAndSettle();
    expect(tileOf('Rainfall'), findsOneWidget);
    expect(tileOf('Rainy window'), findsOneWidget);
    expect(tileOf('Deep focus'), findsNothing);
    // The chips step aside while something is typed.
    expect(chip('Sleep'), findsNothing);

    // By what it is for, too.
    await tester.enterText(find.byType(TextField), 'Crickets SLEEP');
    await tester.pumpAndSettle();
    expect(find.byType(SoundTile), findsOneWidget);
    expect(tileOf('Crickets at night'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'whale song');
    await tester.pumpAndSettle();
    expect(find.byType(SoundTile), findsNothing);
    expect(find.text('No sounds match “whale song”.'), findsOneWidget);

    // Cleared, it is back on the mood it was opened on.
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(tester.widget<TagPill>(chip('Focus')).selected, isTrue);
    expect(tileOf('Deep focus'), findsOneWidget);
    expect(tileOf('Rainfall'), findsNothing);
  });

  testWidgets('a sound just played leads the library, newest first',
      (tester) async {
    tallPhone(tester);
    final player = SoundPlayer.instance;
    final deep = named('Deep focus');
    final clean = named('Clean code');
    await player.play(deep.asset);
    await tester.pump();
    await player.play(clean.asset);
    await tester.pump();
    await player.stop();
    expect(RecentSounds.instance.value, [clean.id, deep.id]);

    await tester.pumpWidget(wrap(const SoundsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Recently played'), findsOneWidget);
    final tiles = tester.widgetList<SoundTile>(find.byType(SoundTile)).toList();
    expect(tiles.take(2).map((t) => t.sound.title), ['Clean code', 'Deep focus']);
    expect(tiles.first.source, 'sounds:recent');
    expect(tiles[2].source, 'sounds:free');
  });

  test('recently played keeps the newest first, once each, and only so many',
      () async {
    final recent = RecentSounds.instance;
    for (var i = 0; i < RecentSounds.max + 2; i++) {
      await recent.note('s$i');
    }
    await recent.note('s3');
    expect(recent.value.first, 's3');
    expect(recent.value, hasLength(RecentSounds.max));
    expect(recent.value.toSet(), hasLength(RecentSounds.max));

    // It belongs to one account: set aside with the rest at sign-out, and
    // what the phone holds wins over what was in memory.
    expect(LocalData.isPersonal(RecentSounds.storageKey), isTrue);
    SharedPreferences.setMockInitialValues({});
    await recent.load();
    expect(recent.value, isEmpty);
  });

  test('a sound laid under a meditation is not one they picked to hear',
      () async {
    final player = SoundPlayer.instance;
    await player.play(soundLibrary.first.asset, underneath: true);
    await pumpEventQueue();
    await player.stop();
    expect(RecentSounds.instance.value, isEmpty);
  });

  testWidgets('Saved holds the sounds that were hearted', (tester) async {
    tallPhone(tester);
    await tester.pumpWidget(wrap(const SoundsScreen()));
    await tester.pumpAndSettle();

    // The last chip, past the edge of a phone until the row is scrolled.
    await tester.ensureVisible(chip('Saved'));
    await tester.pumpAndSettle();
    await tester.tap(chip('Saved'));
    await tester.pumpAndSettle();
    expect(find.byType(SoundTile), findsNothing);
    expect(find.textContaining('Nothing saved yet'), findsOneWidget);

    await SavedStore.instance.toggle(soundItem(named('Rainfall'))!);
    await tester.pumpAndSettle();
    expect(find.byType(SoundTile), findsOneWidget);
    expect(tileOf('Rainfall'), findsOneWidget);
    expect(find.textContaining('Nothing saved yet'), findsNothing);
  });

  testWidgets('the player has the heart that saves its sound', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);
    final deep = named('Deep focus');
    await tester.pumpWidget(wrap(PlayerScreen(sound: deep)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(SavedStore.instance.value, isEmpty);
    await tester.tap(find.byType(SaveButton));
    await tester.pump();
    expect(SavedStore.instance.value, contains(deep.id));
    await SoundPlayer.instance.stop();
  });

  testWidgets('what is playing floats over the foot of the library',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(const SoundsScreen()));
    await tester.pumpAndSettle();
    final bar = find.byType(NowPlayingBar);
    Finder inBar(Finder f) => find.descendant(of: bar, matching: f);
    expect(inBar(find.byType(Text)), findsNothing);

    await tester.tap(
      find.descendant(
        of: tileOf('Deep focus').first,
        matching: find.byIcon(Icons.play_arrow_rounded),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(inBar(find.text('Deep focus')), findsOneWidget);
    expect(inBar(find.text('Playing · Focus')), findsOneWidget);

    await tester.tap(inBar(find.byTooltip('Pause Deep focus')));
    await tester.pump();
    expect(SoundPlayer.instance.paused.value, isTrue);
    expect(inBar(find.text('Paused')), findsOneWidget);

    await tester.tap(inBar(find.byTooltip('Play Deep focus')));
    await tester.pump();
    expect(SoundPlayer.instance.paused.value, isFalse);
    // Nothing moved as it started: what was just played is at the top the
    // next time the library is opened, not this time.
    expect(RecentSounds.instance.value, isNotEmpty);
    expect(find.text('Recently played'), findsNothing);

    // Stop puts it away; the old "Stop sound" button sat under the last
    // sound in the list.
    await tester.tap(inBar(find.byTooltip('Stop sound')));
    await tester.pump();
    expect(SoundPlayer.instance.nowPlaying.value, isNull);
    expect(inBar(find.byType(Text)), findsNothing);
  });

  testWidgets('locked sound opens the upgrade sheet for free users',
      (tester) async {
    tallPhone(tester);
    await tester.pumpWidget(wrap(const SoundsScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('White noise'));
    await tester.pumpAndSettle();
    expect(find.text('This sound is part of Premium'), findsOneWidget);
    expect(find.text('Unlock with Premium'), findsOneWidget);
    // It counts what the catalogue leaves free, not a number written down.
    final free = soundLibrary.where((s) => !s.premium).length;
    expect(free, greaterThan(1));
    expect(find.textContaining('Free includes $free sounds to try'),
        findsOneWidget);
  });

  testWidgets('free sound opens the player, autoplays, and can pause',
      (tester) async {
    // A real phone, not the 800x600 default: the player fills the screen.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 900);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(const SoundsScreen()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Deep focus').first);
    await tester.pump(); // start route transition
    await tester.pump(const Duration(seconds: 1)); // finish transition
    await tester.pump(); // reflect post-frame autoplay state

    // Player screen with the sound playing (pause shown) and controls.
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(SoundPlayer.instance.nowPlaying.value,
        soundLibrary.firstWhere((s) => s.title == 'Deep focus').asset);

    // Pause flips the control and the service state.
    await tester.tap(find.byIcon(Icons.pause_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    expect(SoundPlayer.instance.paused.value, isTrue);
  });

  group('playback', () {
    const bundled = 'assets/sounds/brown_noise.m4a';
    const online = 'assets/sounds/rainfall.m4a';
    late FakeLoop loop;
    late Completer<File> download;

    setUp(() {
      loop = FakeLoop();
      download = Completer<File>();
      SoundPlayer.instance
        ..loopEngine = loop
        ..resolve = ((path) async => path == online
            ? RemoteAudio(remoteEntry(online))
            : BundledAudio(path))
        ..fetch = ((entry) => download.future);
    });

    test('a sound in the app plays at once', () async {
      await SoundPlayer.instance.play(bundled);
      expect(loop.log, ['stop', 'load $bundled', 'play']);
      expect(SoundPlayer.instance.isActive(bundled), isTrue);
    });

    test('paused while it downloads, it waits for play', () async {
      final player = SoundPlayer.instance;
      final playing = player.play(online);
      await pumpEventQueue();
      expect(player.preparing.value, online);
      expect(shownState.processingState, AudioProcessingState.loading);

      await player.pause();
      download.complete(downloadedFile('rain.m4a'));
      await playing;

      expect(loop.log, ['stop', 'load /tmp/rain.m4a']);
      expect(player.paused.value, isTrue);
      expect(player.preparing.value, isNull);
      expect(shownState.playing, isFalse);

      await player.resume();
      expect(loop.log.last, 'play');
      expect(shownState.playing, isTrue);
    });

    test('the newest choice wins over a slow download', () async {
      final player = SoundPlayer.instance;
      final first = player.play(online);
      await pumpEventQueue();
      await player.play(bundled);
      download.complete(downloadedFile('rain.m4a'));
      await first;

      expect(loop.loaded, bundled);
      expect(loop.log, isNot(contains('load /tmp/rain.m4a')));
      expect(player.nowPlaying.value, bundled);
      expect(shownItem!.title, 'Brown noise');
    });

    test('stopped while it downloads, nothing plays', () async {
      final player = SoundPlayer.instance;
      final playing = player.play(online);
      await pumpEventQueue();
      await player.stop();
      download.complete(downloadedFile('rain.m4a'));
      await playing;

      expect(loop.log, isNot(contains('play')));
      expect(loop.loaded, isNull);
      expect(player.nowPlaying.value, isNull);
      expect(player.preparing.value, isNull);
      expect(shownState.processingState, AudioProcessingState.idle);
    });

    test('a failed download clears the sound and says why', () async {
      final player = SoundPlayer.instance;
      final playing = player.play(online);
      await pumpEventQueue();
      download.completeError(const MediaUnavailable('offline'));
      await expectLater(playing, throwsA(isA<MediaUnavailable>()));
      expect(player.nowPlaying.value, isNull);
      expect(shownState.processingState, AudioProcessingState.idle);
    });

    test('a load cut short by the next sound is not an error', () async {
      final player = SoundPlayer.instance;
      final hold = loop.holdLoad = Completer<void>();
      final first = player.play(bundled);
      await pumpEventQueue(); // loading
      final second = player.play('assets/sounds/white_noise.m4a');
      await pumpEventQueue();
      // The first load fails because the second cut it short.
      loop.failLoad = Exception('Loading interrupted');
      hold.complete();
      await first; // doesn't throw
      await second;
      expect(player.nowPlaying.value, 'assets/sounds/white_noise.m4a');
      expect(loop.loaded, 'assets/sounds/white_noise.m4a');
    });

    test('playback that breaks shows as stopped, not as playing', () async {
      final player = SoundPlayer.instance;
      await player.play(bundled);
      loop.breakPlayback(Exception('damaged file'));
      await pumpEventQueue();
      expect(player.nowPlaying.value, isNull);
      expect(shownState.processingState, AudioProcessingState.idle);
    });

    testWidgets('the list shows a sound being fetched, and pause holds it', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 1400);
      addTearDown(tester.view.reset);
      // Deep focus, the free one, is published online only.
      final deepFocus = soundLibrary.firstWhere((s) => s.title == 'Deep focus');
      SoundPlayer.instance.resolve = (path) async =>
          RemoteAudio(remoteEntry(path, title: 'Deep focus'));

      await tester.pumpWidget(wrap(const SoundsScreen()));
      await tester.pumpAndSettle();
      final card = find.widgetWithText(SoundTile, 'Deep focus');
      Finder inCard(Finder f) =>
          find.descendant(of: card.first, matching: f);

      await tester.tap(inCard(find.byIcon(Icons.play_arrow_rounded)));
      await tester.pump();
      expect(inCard(find.byType(CircularProgressIndicator)), findsOneWidget);
      expect(inCard(find.byIcon(Icons.pause_rounded)), findsOneWidget);

      // Pause before it arrives: it mustn't start by itself.
      await tester.tap(inCard(find.byIcon(Icons.pause_rounded)));
      await tester.pump();
      expect(inCard(find.byIcon(Icons.play_arrow_rounded)), findsOneWidget);
      await tester.runAsync(() async {
        download.complete(downloadedFile('deep.m4a'));
        await pumpEventQueue();
      });
      await tester.pump();
      expect(loop.log, isNot(contains('play')));
      expect(SoundPlayer.instance.nowPlaying.value, deepFocus.asset);
      expect(inCard(find.byType(CircularProgressIndicator)), findsNothing);
      expect(inCard(find.byIcon(Icons.play_arrow_rounded)), findsOneWidget);

      await tester.tap(inCard(find.byIcon(Icons.play_arrow_rounded)));
      await tester.pump();
      expect(loop.log.last, 'play');
      expect(inCard(find.byIcon(Icons.pause_rounded)), findsOneWidget);
      await SoundPlayer.instance.stop();
    });
  });
}
