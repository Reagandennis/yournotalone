import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../adaptive/icons.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../cbt/cbt_catalog.dart';
import '../cbt/cbt_content.dart';
import '../cbt/cbt_screen.dart';
import '../content/content_catalog.dart';
import '../courses/course_catalog.dart';
import '../courses/course_screen.dart';
import '../discover/content_index.dart';
import '../discover/content_widgets.dart';
import '../discover/goals.dart';
import '../discover/usage_store.dart';
import '../journal/journal_hub_screen.dart';
import '../l10n/l10n.dart';
import '../meditation/meditations_screen.dart';
import '../recovery/recovery_screen.dart';
import '../sleep/sleep_catalog.dart';
import '../sleep/sleep_content.dart';
import '../sleep/sleep_screen.dart';
import '../sounds/sounds_screen.dart';
import '../stress/stress_catalog.dart';
import '../stress/stress_content.dart';
import '../stress/stress_screen.dart';
import '../therapy/therapy_screen.dart';
import '../toolkit/toolkit_art.dart';
import '../toolkit/toolkit_hub.dart';
import 'home_ui.dart';

/// Soft grey used for the tiles and panels on this tab: a wash of ink over
/// the page, made opaque so the floating card hides what scrolls under it.
Color _tile(BrandColors c) =>
    Color.alphaBlend(c.tint(Pillars.black, 0.08), c.background);

/// Solid card fills that carry their own text and art; the same in both
/// modes.
const _cardRed = Color(0xFFC53C26);
const _cardBlue = Color(0xFF3E6AB7);
const _cardYellow = Color(0xFFF4BB40);
const _radius = 16.0;

/// One of the four pillars, shown as a tile in the grid at the top.
class _Pillar {
  const _Pillar(this.title, this.image, this.open);

  final String Function(AppLocalizations l10n) title;
  final String image;
  final WidgetBuilder open;
}

/// Illustrations lifted from the Canva design, in `assets/explore/`.
String _art(String name) => 'assets/explore/$name.png';
const _bookArt = 'assets/explore/book.png';

final _pillars = <_Pillar>[
  _Pillar(
    (l) => l.explorePillarMeditate,
    _art('meditate'),
    (_) => const MeditationsScreen(),
  ),
  _Pillar(
    (l) => l.explorePillarWellbeing,
    _art('wellbeing'),
    (_) => const SoundsScreen(),
  ),
  _Pillar(
    (l) => l.explorePillarJournal,
    _art('journal'),
    (_) => const JournalHubScreen(),
  ),
  _Pillar(
    (l) => l.explorePillarRecovery,
    _art('recovery'),
    (_) => const RecoveryScreen(),
  ),
];

/// A featured programme: a full-width coloured card inside the grey panel.
class _Program {
  const _Program(
    this.title,
    this.blurb,
    this.image,
    this.color,
    this.open, {
    required this.counts,
  });

  final String Function(AppLocalizations l10n) title;
  final String Function(AppLocalizations l10n) blurb;
  final String image;
  final Color color;
  final RouteBuilder open;

  /// "1 free · 8 Premium", counted from the programme's tools and reads.
  final String counts;
}

String _programCounts(Iterable<bool> tools, Iterable<bool> lessons) =>
    ToolkitHub.countLine([...tools, ...lessons]);

typedef RouteBuilder = Route<void> Function();

// A getter, so the counts follow the catalogue in use.
List<_Program> get _programs => [
  _Program(
    (l) => l.exploreProgramCbtTitle,
    (l) => l.exploreProgramCbtBlurb,
    _art('cbt'),
    _cardRed,
    CbtScreen.route,
    counts: _programCounts(
      toolkitTools(
        cbtAccent,
        cbtTools,
        ToolkitArtKind.learn,
      ).map((t) => t.premium),
      toolkitLessons(cbtAccent, cbtLessons).map((l) => l.premium),
    ),
  ),
  _Program(
    (l) => l.exploreProgramSleepTitle,
    (l) => l.exploreProgramSleepBlurb,
    _art('sleep'),
    _cardBlue,
    SleepScreen.route,
    counts: _programCounts(
      toolkitTools(
        sleepAccent,
        sleepTools,
        ToolkitArtKind.moon,
      ).map((t) => t.premium),
      toolkitLessons(sleepAccent, sleepLessons).map((l) => l.premium),
    ),
  ),
  _Program(
    (l) => l.exploreProgramStressTitle,
    (l) => l.exploreProgramStressBlurb,
    _art('stress'),
    _cardYellow,
    StressScreen.route,
    counts: _programCounts(
      toolkitTools(
        stressAccent,
        stressTools,
        ToolkitArtKind.pause,
      ).map((t) => t.premium),
      toolkitLessons(stressAccent, stressLessons).map((l) => l.premium),
    ),
  ),
];

/// A collection: everything of some kinds in the index, so the count can
/// never drift from what the list it opens offers.
class _Collection {
  const _Collection(this.unit, this.color, this.kinds);

  /// Names the collection in the analytics source; never shown.
  final String unit;

  /// The pillar colour of whatever the collection holds.
  final Color color;
  final Set<ContentKind> kinds;

  String title(AppLocalizations l10n) => switch (unit) {
    'rhythms' => l10n.exploreCollectionBreathingTitle,
    'sessions' => l10n.exploreCollectionMeditationsTitle,
    'loops' => l10n.exploreCollectionSoundsTitle,
    'prompts' => l10n.exploreCollectionPromptsTitle,
    'reads' => l10n.exploreCollectionReadsTitle,
    _ => l10n.exploreCollectionRecoveryTitle,
  };

  /// The intro on the list it opens.
  String subtitle(AppLocalizations l10n) => switch (unit) {
    'rhythms' => l10n.exploreCollectionBreathingSubtitle,
    'sessions' => l10n.exploreCollectionMeditationsSubtitle,
    'loops' => l10n.exploreCollectionSoundsSubtitle,
    'prompts' => l10n.exploreCollectionPromptsSubtitle,
    'reads' => l10n.exploreCollectionReadsSubtitle,
    _ => l10n.exploreCollectionRecoverySubtitle,
  };

  /// "12 rhythms", in the collection's own word for what it holds.
  String amount(AppLocalizations l10n, int count) => switch (unit) {
    'rhythms' => l10n.exploreCollectionBreathingCount(count),
    'sessions' => l10n.exploreCollectionMeditationsCount(count),
    'loops' => l10n.exploreCollectionSoundsCount(count),
    'prompts' => l10n.exploreCollectionPromptsCount(count),
    'reads' => l10n.exploreCollectionReadsCount(count),
    _ => l10n.exploreCollectionRecoveryCount(count),
  };

  List<ContentItem> get items => [
    for (final item in contentIndex)
      if (kinds.contains(item.kind)) item,
  ];

  /// The card's fill. Ink flips to off-white in the dark, like the logo's
  /// black pillar; the coloured cards look the same in both modes.
  Color fill(BrandColors c) => color == Pillars.black ? c.ink : color;

  /// Ink on yellow (in both modes), white on the other colours, and the
  /// reverse of the ink card on it: keeps the text readable.
  Color foreground(BrandColors c) => switch (color) {
    _cardYellow => BrandColors.light.ink,
    Pillars.black => c.onInk,
    _ => Colors.white,
  };
}

const _collections = <_Collection>[
  _Collection('rhythms', _cardBlue, {ContentKind.breathing}),
  _Collection('sessions', Pillars.black, {ContentKind.meditation}),
  _Collection('loops', _cardYellow, {ContentKind.sound}),
  _Collection('prompts', _cardRed, {ContentKind.prompt}),
  _Collection('reads', _cardBlue, {ContentKind.lesson}),
  _Collection('tools', Pillars.black, {ContentKind.recovery}),
];

/// Explore tab: search, browse by need, the four pillars as tiles,
/// featured programmes, the collections, and a way to book a human
/// therapist.
class ExploreTab extends StatelessWidget {
  const ExploreTab({super.key});

  void _push(BuildContext context, WidgetBuilder builder) =>
      Navigator.of(context).push(MaterialPageRoute(builder: builder));

  /// "What do you need right now?": one chip per need, each opening
  /// everything tagged for it.
  Widget _needs(BuildContext context) {
    final c = context.brand;
    // Their own reasons for being here come first.
    final needs = needsInGoalOrder(userGoals());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            context.l10n.exploreNeedsTitle,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
        ),
        SizedBox(
          height: 18 + 22 * MediaQuery.textScalerOf(context).scale(1),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: needs.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final need = needs[i];
              return FilterPill(
                label: need.label(context.l10n),
                icon: need.icon,
                color: need.color,
                selected: false,
                onTap: () => Navigator.of(context).push(
                  ContentListScreen.route(ContentListScreen.forNeed(need)),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _searchBar(BuildContext context) {
    final c = context.brand;
    return Material(
      color: _tile(c),
      borderRadius: BorderRadius.circular(_radius),
      child: InkWell(
        borderRadius: BorderRadius.circular(_radius),
        onTap: () => showSearch(
          context: context,
          delegate: _ExploreSearchDelegate(context.l10n.exploreSearch),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          child: Row(
            children: [
              Icon(SysIcons.search, size: 22, color: c.ink),
              const SizedBox(width: 12),
              Text(
                context.l10n.exploreSearch,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: c.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pillarTile(BuildContext context, _Pillar pillar) {
    final c = context.brand;
    return Material(
      color: _tile(c),
      borderRadius: BorderRadius.circular(_radius),
      child: InkWell(
        borderRadius: BorderRadius.circular(_radius),
        onTap: () => _push(context, pillar.open),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              SizedBox(
                width: 32,
                height: 32,
                child: Image.asset(pillar.image, fit: BoxFit.contain),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  pillar.title(context.l10n),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Two by two on a phone, one row of four where there's room.
  Widget _pillarGrid(BuildContext context) => CardGrid(
    minTileWidth: 150,
    maxColumns: 4,
    spacing: 12,
    children: [
      for (final pillar in _pillars)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _pillarTile(context, pillar),
        ),
    ],
  );

  Widget _programCard(BuildContext context, _Program program) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: program.color,
        borderRadius: BorderRadius.circular(_radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(_radius),
          onTap: () => Navigator.of(context).push(program.open()),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        program.title(context.l10n),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        program.blurb(context.l10n),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Colors.white,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        program.counts,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: Image.asset(program.image, fit: BoxFit.contain),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _featuredPanel(BuildContext context) {
    final c = context.brand;
    return Container(
      decoration: BoxDecoration(
        color: _tile(c),
        borderRadius: BorderRadius.circular(_radius),
      ),
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              context.l10n.exploreFeaturedTitle,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: c.ink,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              context.l10n.exploreFeaturedSubtitle,
              style: TextStyle(fontSize: 12, color: c.ink, height: 1.4),
            ),
          ),
          const SizedBox(height: 12),
          CardGrid(
            minTileWidth: 300,
            spacing: 12,
            children: [
              for (final program in _programs) _programCard(context, program),
            ],
          ),
        ],
      ),
    );
  }

  Widget _collectionCard(BuildContext context, _Collection collection) {
    final c = context.brand;
    final l10n = context.l10n;
    final foreground = collection.foreground(c);
    final items = collection.items;
    final fresh = items.any((i) => i.isNewAt(DateTime.now()));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: collection.fill(c),
        borderRadius: BorderRadius.circular(_radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(_radius),
          onTap: () => Navigator.of(context).push(
            ContentListScreen.route(
              ContentListScreen(
                title: collection.title(l10n),
                subtitle: collection.subtitle(l10n),
                items: items,
                source: 'collection:${collection.unit}',
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              collection.title(l10n),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                                color: foreground,
                              ),
                            ),
                          ),
                          if (fresh) ...[
                            const SizedBox(width: 8),
                            const NewChip(),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.exploreCollectionMeta(
                          collection.amount(l10n, items.length),
                          countLine(items),
                        ),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: foreground,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  SysIcons.forward,
                  size: 14,
                  color: foreground,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bookSession(BuildContext context) {
    final c = context.brand;
    return Material(
      color: _tile(c),
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(_radius),
      child: InkWell(
        borderRadius: BorderRadius.circular(_radius),
        onTap: () => Navigator.of(context).push(TherapyScreen.route()),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                height: 34,
                child: Image.asset(_bookArt, fit: BoxFit.contain),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.exploreBookTitle,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      context.l10n.exploreBookSubtitle,
                      style: TextStyle(fontSize: 12.5, color: c.ink),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Room left under the list so the last collection can scroll clear of
  /// the floating card.
  static const _floatingCardClearance = 96.0;

  @override
  Widget build(BuildContext context) {
    if (context.isCupertino) {
      return _CupertinoExplore(
        sections: _sections(context),
        bookSession: _bookSession(context),
      );
    }
    return Stack(
      children: [
        _list(context),
        Positioned(
          left: 18,
          right: 18,
          // Above the iPhone tab bar, which the page runs under (zero on
          // Android).
          bottom: 12 + MediaQuery.paddingOf(context).bottom,
          child: ReadableWidth(child: _bookSession(context)),
        ),
      ],
    );
  }

  Widget _list(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        18,
        16,
        18,
        _floatingCardClearance + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        _searchBar(context),
        const SizedBox(height: 20),
        ..._sections(context),
      ],
    );
  }

  /// Everything under the search bar.
  List<Widget> _sections(BuildContext context) {
    return [
      _needs(context),
      const SizedBox(height: 22),
      _pillarGrid(context),
      const SizedBox(height: 10),
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 4),
        child: Text(
          context.l10n.exploreCoursesTitle,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: context.brand.ink,
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 12),
        child: Text(
          context.l10n.exploreCoursesSubtitle,
          style: TextStyle(fontSize: 12.5, color: context.brand.textMuted),
        ),
      ),
      CardGrid(
        spacing: 12,
        children: [
          for (final course in courses)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: CourseCard(course: course),
            ),
        ],
      ),
      const SizedBox(height: 12),
      _featuredPanel(context),
      const SizedBox(height: 22),
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 12),
        child: Text(
          context.l10n.exploreCollectionsTitle,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: context.brand.ink,
          ),
        ),
      ),
      CardGrid(
        spacing: 12,
        children: [
          for (final collection in _collections)
            _collectionCard(context, collection),
        ],
      ),
    ];
  }
}

/// Whether [item] matches [query]: title, meta, blurb, its English text
/// when it's shown in another language, or a need it's tagged for
/// ("sleep", "anxious").
bool _matches(ContentItem item, String query) =>
    item.title.toLowerCase().contains(query) ||
    item.meta().toLowerCase().contains(query) ||
    item.blurb.toLowerCase().contains(query) ||
    item.alsoMatches.any((t) => t.toLowerCase().contains(query)) ||
    item.needs.any((n) => n.label(currentL10n()).toLowerCase().contains(query));

/// What a search for [query] (trimmed, lower case) finds in [items], best
/// first: titles that match, then the rest. Within each, sounds come after
/// everything else, so a search for a feeling ("panic") leads with the
/// exercises and tools for it, not the many sounds tagged for it.
/// Otherwise in the order of [items].
List<ContentItem> searchContent(Iterable<ContentItem> items, String query) {
  int rank(ContentItem item) =>
      (item.title.toLowerCase().contains(query) ? 0 : 2) +
      (item.kind == ContentKind.sound ? 1 : 0);
  final hits = [
    for (final (i, item) in items.indexed)
      if (_matches(item, query)) (i, rank(item), item),
  ]..sort((a, b) => a.$2 != b.$2 ? a.$2 - b.$2 : a.$1 - b.$1);
  return [for (final (_, _, item) in hits) item];
}

/// Searches the whole index. A result opens the item itself (through the
/// usual Premium check), not the list it lives in.
class _ExploreSearchDelegate extends SearchDelegate<void> {
  _ExploreSearchDelegate(String label) : super(searchFieldLabel: label);

  @override
  ThemeData appBarTheme(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.brand;
    return theme.copyWith(
      inputDecorationTheme: InputDecorationThemeData(
        border: InputBorder.none,
        hintStyle: TextStyle(color: c.textMuted, fontSize: 16),
      ),
      textTheme: theme.textTheme.copyWith(
        titleLarge: TextStyle(
          fontFamily: context.appFont,
          fontFamilyFallback: appFontFallback,
          fontSize: 16,
          color: c.ink,
        ),
      ),
    );
  }

  @override
  List<Widget> buildActions(BuildContext context) => [
    if (query.isNotEmpty)
      IconButton(
        icon: Icon(SysIcons.close),
        onPressed: () => query = '',
      ),
  ];

  @override
  Widget buildLeading(BuildContext context) => IconButton(
    icon: Icon(SysIcons.back),
    onPressed: () => close(context, null),
  );

  @override
  Widget buildResults(BuildContext context) => _body(context);

  @override
  Widget buildSuggestions(BuildContext context) => _body(context);

  Widget _body(BuildContext context) => _SearchBody(
    query: query,
    onRecent: (recent) {
      query = recent;
      showResults(context);
    },
    // Rebuild the suggestions with the list gone.
    onCleared: () {
      query = '';
      showSuggestions(context);
    },
    onClose: () => close(context, null),
  );

}


/// What search shows: recent searches and needs before anything is typed,
/// then everything in the index that matches [query]. Drawn by the search
/// page on Android and inside Explore's iOS search bar on iPhone.
class _SearchBody extends StatelessWidget {
  const _SearchBody({
    required this.query,
    required this.onRecent,
    required this.onCleared,
    required this.onClose,
    this.bottomInset = 0,
  });

  final String query;

  /// A recent search was tapped: search for it.
  final ValueChanged<String> onRecent;

  /// The recent searches were cleared: start again with an empty field.
  final VoidCallback onCleared;

  /// Called just before something found is opened.
  final VoidCallback onClose;

  /// Room at the end of the list (the iPhone tab bar).
  final double bottomInset;

  @override
  Widget build(BuildContext context) =>
      query.trim().isEmpty ? _start(context) : _list(context);

  Widget _heading(BuildContext context, String text, {Widget? trailing}) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 12, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: context.brand.ink,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      );

  /// Before anything is typed: recent searches, then a nudge by need.
  Widget _start(BuildContext context) {
    final c = context.brand;
    return FutureBuilder<List<String>>(
      future: UsageStore.instance.recentSearches(),
      builder: (context, snapshot) {
        final recent = snapshot.data ?? const <String>[];
        return ListView(
          padding: EdgeInsets.only(bottom: 24 + bottomInset),
          children: [
            if (recent.isNotEmpty) ...[
              _heading(
                context,
                context.l10n.exploreSearchRecent,
                trailing: TextButton(
                  onPressed: () async {
                    await UsageStore.instance.clearSearches();
                    if (context.mounted) onCleared();
                  },
                  child: Text(
                    context.l10n.exploreSearchClear,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ),
              for (final r in recent)
                ListTile(
                  leading: Icon(Icons.history_rounded, color: c.textMuted),
                  title: Text(r, style: TextStyle(fontSize: 15, color: c.ink)),
                  onTap: () => onRecent(r),
                ),
            ],
            _heading(context, context.l10n.exploreSearchSuggestions),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final need in Need.values)
                    if (needOffered(need))
                      FilterPill(
                        label: need.label(context.l10n),
                        icon: need.icon,
                        color: need.color,
                        selected: false,
                        onTap: () {
                          onClose();
                          Navigator.of(context).push(
                            ContentListScreen.route(
                              ContentListScreen.forNeed(need),
                            ),
                          );
                        },
                      ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _list(BuildContext context) {
    final c = context.brand;
    final q = query.trim().toLowerCase();
    final hits = searchContent(contentIndex, q);
    if (hits.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            context.l10n.exploreSearchEmpty,
            style: TextStyle(color: c.textMuted, fontSize: 14),
          ),
        ),
      );
    }
    return ListView.builder(
      padding: EdgeInsets.only(top: 8, bottom: 8 + bottomInset),
      itemCount: hits.length,
      itemBuilder: (context, i) {
        final item = hits[i];
        final locked = item.premium && !isPremiumUser();
        return ListTile(
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _tile(c),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(item.icon, size: 20, color: c.ink),
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: c.ink,
                  ),
                ),
              ),
              if (locked) ...[const SizedBox(width: 6), const PremiumChip()],
            ],
          ),
          subtitle: Text(
            item.meta(context.l10n),
            style: TextStyle(fontSize: 12.5, color: c.textMuted),
          ),
          onTap: () {
            UsageStore.instance.recordSearch(query);
            onClose();
            openContent(context, item, source: 'search');
          },
        );
      },
    );
  }}

/// iPhone: Explore under an iOS large title, with the search field in the
/// bar. Tapping it folds the title away and shows search in the page.
class _CupertinoExplore extends StatefulWidget {
  const _CupertinoExplore({required this.sections, required this.bookSession});

  final List<Widget> sections;
  final Widget bookSession;

  @override
  State<_CupertinoExplore> createState() => _CupertinoExploreState();
}

class _CupertinoExploreState extends State<_CupertinoExplore> {
  final _search = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _query(String text) {
    _search.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    // The tab bar's height: the page runs on under it.
    final inset = MediaQuery.paddingOf(context).bottom;
    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            CupertinoSliverNavigationBar.search(
              largeTitle: Text(l10n.shellTabExplore),
              automaticallyImplyLeading: false,
              // Explore and Settings both have a bar and both stay built,
              // so neither flies into the next page.
              transitionBetweenRoutes: false,
              backgroundColor: c.background.withValues(alpha: 0.86),
              border: null,
              searchField: CupertinoSearchTextField(
                controller: _search,
                autofocus: _searching,
                placeholder: l10n.exploreSearch,
                onChanged: (_) => setState(() {}),
              ),
              onSearchableBottomTap: (active) => setState(() {
                _searching = active;
                if (!active) _search.clear();
              }),
            ),
            if (_searching)
              SliverFillRemaining(
                child: PrimaryScrollController.none(
                  child: _SearchBody(
                    query: _search.text,
                    onRecent: _query,
                    onCleared: () => _query(''),
                    // Search stays open behind what's opened, as on iOS.
                    onClose: () {},
                    bottomInset: inset,
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  18,
                  8,
                  18,
                  ExploreTab._floatingCardClearance + inset,
                ),
                sliver: SliverList.list(children: widget.sections),
              ),
          ],
        ),
        if (!_searching)
          Positioned(
            left: 18,
            right: 18,
            bottom: 12 + inset,
            child: ReadableWidth(child: widget.bookSession),
          ),
      ],
    );
  }
}
