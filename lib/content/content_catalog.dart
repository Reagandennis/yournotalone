/// Turns a [CatalogSnapshot] into what the screens use — [ContentItem]s
/// that open the right screen, [Course]s, and the sounds, breathing
/// patterns, meditations, journal prompts and lessons the hubs list — and
/// holds the one in use.
///
/// `content/` is the source of all of it. The Dart catalogues are a frozen
/// fallback, used only with `--dart-define=CATALOG_SNAPSHOT=false` (tests)
/// or when no snapshot could be read at all.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../backgrounds/scene_library.dart';
import '../cbt/cbt_catalog.dart';
import '../courses/course_catalog.dart';
import '../discover/content_index.dart';
import '../journal/journal_prompts.dart';
import '../journal/new_entry.dart';
import '../l10n/l10n.dart';
import '../meditation/breathing_screen.dart';
import '../meditation/meditation_catalog.dart';
import '../meditation/meditation_screen.dart';
import '../recovery/halt_screen.dart';
import '../recovery/insights_screen.dart';
import '../recovery/milestones_screen.dart';
import '../recovery/recovery_screen.dart';
import '../recovery/tape_forward_screen.dart';
import '../sleep/sleep_catalog.dart';
import '../sounds/player_screen.dart';
import '../sounds/sounds_catalog.dart';
import '../stress/stress_catalog.dart';
import '../toolkit/guided_exercise.dart';
import '../toolkit/toolkit_art.dart';
import '../toolkit/toolkit_content.dart';
import '../toolkit/toolkit_lesson_screen.dart';
import 'catalog_snapshot.dart';

/// On by default: the app reads its catalogue from the bundled snapshot and
/// downloads newer published ones. `--dart-define=CATALOG_SNAPSHOT=false`
/// goes back to the frozen Dart catalogues, for tests only: they miss
/// anything added in `content/` since, and most sounds aren't bundled any
/// more, so don't ship a build like that.
const catalogSnapshotEnabled = bool.fromEnvironment(
  'CATALOG_SNAPSHOT',
  defaultValue: true,
);

/// The language content is shown in: the app's own, picked in Settings or
/// followed from the phone. Each item then uses its translation only if
/// that is allowed (see [textFor]), and otherwise English.
String get contentLocale {
  final locale =
      LocaleSetting.instance.locale ??
      resolveDeviceLocale(PlatformDispatcher.instance.locales);
  for (final language in appLanguages) {
    if (language.locale == locale) return language.tag;
  }
  return 'en';
}

/// [item]'s copy in [contentLocale]: a reviewed translation always, an
/// unreviewed one only in a build with drafts on, otherwise English.
ItemText textFor(CatalogItem item) =>
    item.textFor(contentLocale, drafts: l10nDraftsEnabled);

/// The locale [textFor] picks for [item].
String _shownLocale(CatalogItem item) =>
    item.localeFor(contentLocale, drafts: l10nDraftsEnabled);

/// The key a `native` item uses to name its screen: the tool's title,
/// lower-case and hyphenated ("Awake at 3am?" → `awake-at-3am`).
String screenKey(String title) => title
    .toLowerCase()
    .replaceAll(RegExp(r"['’]"), '')
    .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-|-$'), '');

/// Recovery screens built into the app, by the key content uses.
final _recoveryScreens = <String, WidgetBuilder>{
  'halt': (_) => const HaltScreen(),
  'tape-forward': (_) => const TapeForwardScreen(),
  'milestones': (_) => const MilestonesScreen(),
  'trigger-insights': (_) => const TriggerInsightsScreen(),
  'recovery-hub': (_) => const RecoveryScreen(),
};

/// Asset paths built into this app, once [ContentCatalog.load] has read
/// them; null means "don't check" (tests).
Set<String>? _bundledAssets;

/// Whether [path] ships inside this app.
bool isBundledAsset(String path) => _bundledAssets?.contains(path) ?? true;

/// Whether [path] can be played: it ships inside the app, or [media] has a
/// published copy to stream or download.
bool _playable(String path, MediaRef? media) =>
    isBundledAsset(path) || media != null;

/// One published audio file, with the item it belongs to.
class MediaEntry {
  const MediaEntry({
    required this.itemId,
    required this.title,
    required this.role,
    required this.path,
    required this.ref,
  });

  final String itemId;
  final String title;

  /// `audio` (a sound's loop) or `narration` (a meditation's voice).
  final String role;

  /// The path the item's body names, e.g. `assets/sounds/rainfall.m4a`;
  /// the player still knows a sound by it.
  final String path;
  final MediaRef ref;

  /// Whether this build has to fetch it rather than play it from the app.
  bool get remote => !isBundledAsset(path);
}

/// [snapshot]'s published audio, one entry per file.
List<MediaEntry> mediaEntriesFrom(CatalogSnapshot snapshot) => [
  for (final item in snapshot.items)
    for (final MapEntry(key: role, value: ref)
        in (snapshot.media[item.id] ?? const <String, MediaRef>{}).entries)
      if (item.body[role] case final String path)
        MediaEntry(
          itemId: item.id,
          title: textFor(item).title,
          role: role,
          path: path,
          ref: ref,
        ),
];

final _tools = {
  for (final t in [...cbtTools, ...sleepTools, ...stressTools])
    screenKey(t.title): t,
};

/// What [item] is, built from its body: a [BreathPattern], [Meditation],
/// [Sound], [ToolkitLesson], [JournalPrompt] or [GuidedExercise]. Null for a `native` item,
/// or when this build can't use it (a field it doesn't understand, a sound
/// with no file here or online). [media] is the item's published audio by
/// role, for files the app doesn't ship.
Object? modelFor(CatalogItem item, {Map<String, MediaRef> media = const {}}) {
  final t = textFor(item);
  final body = item.body;
  try {
    switch (item.bodyType) {
      case 'breathing':
        return BreathPattern(
          t.title,
          t.blurb,
          item.accent,
          inhale: body['inhale'] as int,
          holdIn: body['holdIn'] as int,
          exhale: body['exhale'] as int,
          holdOut: body['holdOut'] as int,
          premium: item.premium,
          id: item.id,
        );
      case 'meditation':
        final at = (body['promptAt'] as List).cast<num>();
        return Meditation(
          t.title,
          t.blurb,
          item.minutes!,
          item.icon,
          item.accent,
          premium: item.premium,
          prompts: [
            for (var i = 0; i < at.length; i++)
              (at[i].toDouble(), t.prompts[i]),
          ],
          // Without its recording a meditation still runs on its text. The
          // recording is English, so text in another language runs without
          // it rather than against a voice saying something else (§7a).
          narration: switch (body['narration']) {
            final String path
                when _shownLocale(item) == 'en' &&
                    _playable(path, media['narration']) =>
              path,
            _ => null,
          },
          id: item.id,
        );
      case 'sound':
        // A sound with no file here or online can't play: leave it out.
        if (!_playable(body['audio'] as String, media['audio'])) return null;
        return Sound(
          t.title,
          t.blurb,
          item.icon,
          SoundCategory.values.byName(body['category'] as String),
          body['audio'] as String,
          premium: item.premium,
          waveFreq: (body['waveFreq'] as num).toDouble(),
          waveSpeed: body['waveSpeed'] as int,
          waveHeight: (body['waveHeight'] as num).toDouble(),
          pulse: body['pulse'] as bool,
          id: item.id,
        );
      case 'lesson':
        return ToolkitLesson(
          title: t.title,
          blurb: t.blurb,
          minutes: item.minutes!,
          art: ToolkitArtKind.values.byName(body['art'] as String),
          paragraphs: t.paragraphs,
          premium: item.premium,
        );
      case 'guided':
        final steps = (body['steps'] as List).cast<Map<String, dynamic>>();
        // Each language carries one heading and one instruction per step.
        if (t.steps.length != steps.length ||
            t.stepTitles.length != steps.length) {
          return null;
        }
        return GuidedExercise(
          id: item.id,
          title: t.title,
          blurb: t.blurb,
          minutes: item.minutes ?? 5,
          icon: item.icon,
          accent: item.accent,
          premium: item.premium,
          art: ToolkitArtKind.values.asNameMap()[body['art']],
          steps: [
            for (final (i, s) in steps.indexed)
              GuidedStep(
                title: t.stepTitles[i],
                text: t.steps[i],
                timerSeconds: s['timer'] as int?,
                input: GuidedInput.values.byName(
                  s['input'] as String? ?? 'none',
                ),
                count: s['count'] as int? ?? 3,
              ),
          ],
        );
      case 'prompt':
        final group = body['group'];
        return JournalPrompt(
          t.title,
          t.blurb,
          item.icon,
          item.accent,
          // A group the hub has no heading for goes under the first one.
          group: promptGroups.contains(group)
              ? group as String
              : promptGroups.first,
          seed: t.seed ?? '',
          premium: item.premium,
        );
    }
  } catch (e) {
    debugPrint('Can\'t show ${item.id}: $e');
  }
  return null;
}

/// The screen [item] opens, or null when this build can't show it (a
/// screen it doesn't have, a field it doesn't understand) — such items are
/// left out rather than shown as tiles that do nothing. [media] is the
/// item's published audio by role, for files the app doesn't ship.
WidgetBuilder? screenFor(
  CatalogItem item, {
  Map<String, MediaRef> media = const {},
}) {
  if (item.bodyType == 'native') {
    final key = item.body['screen'];
    return item.kind == ContentKind.tool
        ? _tools[key]?.open
        : _recoveryScreens[key];
  }
  return switch (modelFor(item, media: media)) {
    final BreathPattern p => (_) => BreathingScreen(pattern: p),
    final Meditation m => (_) => MeditationScreen(meditation: m),
    final Sound s => (_) => PlayerScreen(sound: s),
    final ToolkitLesson l => (_) => ToolkitLessonScreen(
      lesson: l,
      accent: item.accent,
    ),
    final GuidedExercise g => (_) => GuidedExerciseScreen(exercise: g),
    _ => null,
  };
}

/// [snapshot]'s items as the index lists them.
List<ContentItem> contentItemsFrom(CatalogSnapshot snapshot) => [
  for (final item in snapshot.items)
    ?_contentItem(item, snapshot.media[item.id] ?? const {}),
];

ContentItem? _contentItem(CatalogItem item, Map<String, MediaRef> media) {
  final t = textFor(item);
  final english = _shownLocale(item) == 'en';
  final en = item.textFor('en');
  void Function(BuildContext) open;
  if (item.bodyType == 'prompt') {
    open = (context) =>
        openNewJournalEntry(context, title: t.title, content: t.seed);
  } else {
    final screen = screenFor(item, media: media);
    if (screen == null) return null;
    open = (context) =>
        Navigator.of(context).push(MaterialPageRoute(builder: screen));
  }
  return ContentItem(
    kind: item.kind,
    title: t.title,
    blurb: t.blurb,
    icon: item.icon,
    accent: item.accent,
    premium: item.premium,
    open: open,
    minutes: item.minutes,
    area: t.area,
    needs: item.needs,
    dayParts: item.dayParts,
    addedOn: item.addedOn,
    id: item.id,
    alsoMatches: english ? const [] : [en.title, en.blurb],
    inEnglish: english && contentLocale != 'en',
  );
}

/// [snapshot]'s courses, leaving out any with a day that isn't in [items]
/// (a course with a hole in it can't be followed).
List<Course> coursesFrom(CatalogSnapshot snapshot, List<ContentItem> items) {
  final ids = {for (final i in items) i.id};
  return [
    for (final c in snapshot.courses)
      if (c.days.every(ids.contains))
        Course(
          id: c.id,
          title: _courseText(c).title,
          blurb: _courseText(c).blurb,
          accent: c.accent,
          icon: c.icon,
          need: c.need,
          days: [
            for (var i = 0; i < c.days.length; i++)
              CourseDay(c.days[i], _courseText(c).notes[i]),
          ],
        ),
  ];
}

CourseText _courseText(CatalogCourse c) =>
    c.textFor(contentLocale, drafts: l10nDraftsEnabled);

/// Where published catalogues are fetched from.
const catalogBaseUrl = String.fromEnvironment(
  'CATALOG_BASE_URL',
  defaultValue: 'https://database.techgetafrica.com',
);

/// Whether [version] (`1.2.0`) is at least [minimum].
bool appVersionAtLeast(String version, String minimum) {
  List<int> parts(String v) => [
    for (final p in v.split('+').first.split('.')) int.tryParse(p) ?? 0,
  ];
  final a = parts(version), b = parts(minimum);
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return true;
}

/// The catalogue the screens read, when it comes from a snapshot.
///
/// At launch it uses the newest of the bundled snapshot and the last one
/// downloaded, then checks in the background for a newer published one.
/// A download takes effect at the next launch, so nothing changes under
/// someone mid-session.
class ContentCatalog {
  ContentCatalog._([
    this._client,
    Future<String> Function()? appVersion,
    this._baseUrl = catalogBaseUrl,
  ]) : _appVersion = appVersion ?? _platformVersion;

  static final instance = ContentCatalog._();

  @visibleForTesting
  factory ContentCatalog.forTest({
    required http.Client client,
    required String appVersion,
    String baseUrl = catalogBaseUrl,
  }) => ContentCatalog._(client, () async => appVersion, baseUrl);

  static Future<String> _platformVersion() async =>
      (await PackageInfo.fromPlatform()).version;

  static const _cacheKey = 'catalog.snapshot';

  final http.Client? _client;
  final Future<String> Function() _appVersion;
  final String _baseUrl;

  CatalogSnapshot? _snapshot;
  List<ContentItem>? _items;
  List<Course>? _courses;
  List<Sound>? _sounds;
  List<BreathPattern>? _breathPatterns;
  List<Meditation>? _meditations;
  List<JournalPrompt>? _journalPrompts;
  Map<Color, List<ToolkitLesson>>? _lessons;
  Map<Color, List<GuidedExercise>>? _guidedTools;
  List<GuidedExercise>? _guidedRecovery;
  Map<String, List<MediaEntry>> _mediaByItem = const {};
  Map<String, MediaEntry> _mediaByPath = const {};

  /// Null means "use the Dart catalogues".
  List<ContentItem>? get items => _items;

  /// The ids of the items tagged deep, or null with no snapshot. See
  /// [deepContent].
  Set<String>? get deepIds => _deepIds;
  Set<String>? _deepIds;
  List<Course>? get courses => _courses;
  List<Sound>? get sounds => _sounds;
  List<BreathPattern>? get breathPatterns => _breathPatterns;
  List<Meditation>? get meditations => _meditations;
  List<JournalPrompt>? get journalPrompts => _journalPrompts;

  /// The lessons of the toolkit with [accent] (CBT, Sleep or Stress).
  List<ToolkitLesson>? lessonsFor(Color accent) =>
      _lessons == null ? null : _lessons![accent] ?? const [];

  /// Guided tools for the toolkit with [accent]; empty with no snapshot.
  List<GuidedExercise> guidedToolsFor(Color accent) =>
      _guidedTools?[accent] ?? const [];

  /// Guided recovery exercises; empty with no snapshot.
  List<GuidedExercise> get guidedRecovery => _guidedRecovery ?? const [];
  int? get version => _snapshot?.version;

  /// [itemId]'s published audio; empty with no snapshot, or none.
  List<MediaEntry> mediaFor(String itemId) => _mediaByItem[itemId] ?? const [];

  /// The published copy of the file at [path], if there is one.
  MediaEntry? mediaAt(String path) => _mediaByPath[path];

  /// [itemId]'s audio this build has to fetch: what a download saves.
  List<MediaEntry> downloadableFor(String itemId) => [
    for (final e in mediaFor(itemId))
      if (e.remote) e,
  ];

  /// Picks the snapshot to use when the flag is on, then looks for a newer
  /// one in the background. Never throws: on any problem the bundled
  /// snapshot, or failing that the Dart catalogues, stay in use.
  Future<void> load() async {
    if (!catalogSnapshotEnabled) return;
    // Content follows the app's language when it's changed in Settings.
    LocaleSetting.instance.addListener(relocalise);
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      _bundledAssets = manifest.listAssets().toSet();
      await loadFrom(await CatalogSnapshot.bundled());
    } catch (error, stackTrace) {
      debugPrint('Catalogue snapshot unavailable: $error');
      await Sentry.captureException(error, stackTrace: stackTrace);
    }
    unawaited(refresh());
  }

  /// Uses [bundled], or the downloaded snapshot if that's newer (see
  /// [catalogNewer]).
  @visibleForTesting
  Future<void> loadFrom(CatalogSnapshot bundled) async {
    var best = bundled;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw != null) {
        final cached = CatalogSnapshot.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        if (cached != null &&
            catalogNewer(
              version: cached.version,
              builtAt: cached.builtAt,
              than: bundled,
            )) {
          best = cached;
        } else if (cached != null) {
          // An app update brought newer content than this download, which
          // can't win again: don't read it at every launch.
          await prefs.remove(_cacheKey);
        }
      }
    } catch (e) {
      debugPrint('Downloaded catalogue unreadable, using the bundled one: $e');
    }
    use(best);
  }

  /// Downloads the published catalogue if it's newer than the one in use
  /// and this app is new enough to read it. Returns whether it did. Never
  /// throws.
  Future<bool> refresh() async {
    final client = _client ?? http.Client();
    try {
      // With a trailing slash, so a base with a path (…/staging) keeps it.
      final base = Uri.parse(_baseUrl.endsWith('/') ? _baseUrl : '$_baseUrl/');
      final latest = await client
          .get(base.resolve('catalog/latest.json'))
          .timeout(const Duration(seconds: 10));
      if (latest.statusCode != 200) return false;
      final pointer = jsonDecode(latest.body) as Map<String, dynamic>;
      final version = pointer['version'] as int;
      final path = pointer['path'] as String;
      final minApp = pointer['minApp'] as String? ?? '0.0.0';
      final builtAt = switch (pointer['builtAt']) {
        final String at => DateTime.tryParse(at),
        _ => null,
      };
      if (_snapshot case final s?
          when !catalogNewer(version: version, builtAt: builtAt, than: s)) {
        return false;
      }
      // The same catalogue we already have (the bundled copy is built from
      // what was published): nothing to fetch.
      if (_snapshot case final s? when path.endsWith('-${s.hash}.json')) {
        return false;
      }
      if (!appVersionAtLeast(await _appVersion(), minApp)) return false;

      final res = await client
          .get(base.resolve(path))
          .timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) return false;
      final json =
          jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final snapshot = CatalogSnapshot.fromJson(json);
      // The file named in latest.json, whole and in a format we read.
      if (snapshot == null ||
          snapshot.version != version ||
          !path.endsWith('-${snapshot.hash}.json')) {
        return false;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, utf8.decode(res.bodyBytes));
      return true;
    } catch (e) {
      debugPrint('Catalogue check failed: $e');
      return false;
    } finally {
      if (_client == null) client.close();
    }
  }

  void use(CatalogSnapshot snapshot) {
    final items = contentItemsFrom(snapshot);
    final media = mediaEntriesFrom(snapshot);
    _snapshot = snapshot;
    _items = items;
    _deepIds = {
      for (final item in snapshot.items)
        if (item.deep) item.id,
    };
    _courses = coursesFrom(snapshot, items);
    // What the hubs list, by kind, in the snapshot's order. Recovery's
    // urge surfing is a meditation too, but it lives on the recovery hub.
    final models = [
      for (final item in snapshot.items)
        (item, modelFor(item, media: snapshot.media[item.id] ?? const {})),
    ];
    _sounds = [
      for (final (_, m) in models)
        if (m is Sound) m,
    ];
    _breathPatterns = [
      for (final (_, m) in models)
        if (m is BreathPattern) m,
    ];
    _meditations = [
      for (final (item, m) in models)
        if (m is Meditation && item.kind == ContentKind.meditation) m,
    ];
    _journalPrompts = [
      for (final (_, m) in models)
        if (m is JournalPrompt) m,
    ];
    _lessons = {};
    _guidedTools = {};
    _guidedRecovery = [];
    for (final (item, m) in models) {
      if (m is ToolkitLesson) (_lessons![item.accent] ??= []).add(m);
      if (m is GuidedExercise) {
        if (item.kind == ContentKind.recovery) {
          _guidedRecovery!.add(m);
        } else {
          (_guidedTools![item.accent] ??= []).add(m);
        }
      }
    }
    SceneLibrary.instance.use(snapshot);
    _mediaByItem = {};
    for (final e in media) {
      (_mediaByItem[e.itemId] ??= []).add(e);
    }
    _mediaByPath = {for (final e in media) e.path: e};
  }

  /// Rebuilds the items and courses in the current [contentLocale].
  void relocalise() {
    final snapshot = _snapshot;
    if (snapshot != null) use(snapshot);
  }

  @visibleForTesting
  void reset() {
    _snapshot = null;
    _items = null;
    _deepIds = null;
    _courses = null;
    _sounds = null;
    _breathPatterns = null;
    _meditations = null;
    _journalPrompts = null;
    _lessons = null;
    _guidedTools = null;
    _guidedRecovery = null;
    _mediaByItem = const {};
    _mediaByPath = const {};
  }
}

@visibleForTesting
set bundledAssetsForTest(Set<String>? assets) => _bundledAssets = assets;

// What the hubs list: the catalogue in use, or the Dart catalogues when
// there's no snapshot (see [catalogSnapshotEnabled]).

/// Every sound, for the Sounds tab and the player.
List<Sound> get soundLibrary => ContentCatalog.instance.sounds ?? soundsCatalog;

/// Every breathing pattern.
List<BreathPattern> get breathPatternLibrary =>
    ContentCatalog.instance.breathPatterns ?? breathPatterns;

/// Every meditation on the meditations hub (not recovery's urge surfing).
List<Meditation> get meditationLibrary =>
    ContentCatalog.instance.meditations ?? meditations;

/// Every journal prompt, each with its hub group.
List<JournalPrompt> get journalPromptLibrary =>
    ContentCatalog.instance.journalPrompts ?? journalPrompts;

/// The tools of the toolkit with [accent]: [builtIn], then any guided ones
/// added in the content admin, drawn with their own picture or [art].
List<ToolkitTool> toolkitTools(
  Color accent,
  List<ToolkitTool> builtIn,
  ToolkitArtKind art,
) => [
  ...builtIn,
  for (final g in ContentCatalog.instance.guidedToolsFor(accent)) g.toTool(art),
];

/// The lessons of the toolkit with [accent]; [builtIn] without a snapshot.
List<ToolkitLesson> toolkitLessons(Color accent, List<ToolkitLesson> builtIn) =>
    ContentCatalog.instance.lessonsFor(accent) ?? builtIn;
