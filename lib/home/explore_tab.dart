import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../adaptive/icons.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../courses/course_catalog.dart';
import '../courses/course_progress.dart';
import '../courses/course_screen.dart';
import '../design/components.dart';
import '../design/illustration.dart';
import '../design/tokens.dart';
import '../discover/content_index.dart';
import '../discover/content_widgets.dart';
import '../discover/goals.dart';
import '../discover/usage_store.dart';
import '../explore/pillar_pages.dart';
import '../explore/pillar_screen.dart';
import '../l10n/l10n.dart';
import 'home_ui.dart';

/// Soft grey behind the search field: a wash of ink over the page.
Color _tile(BrandColors c) =>
    Color.alphaBlend(c.tint(Pillars.black, 0.08), c.background);

/// Explore: search, "what do you need right now?", the four pillars as
/// four doors, and one shelf of programs. Everything else is behind a
/// door, on that pillar's page.
class ExploreTab extends StatelessWidget {
  const ExploreTab({super.key});

  /// "What do you need right now?": one chip per need, each opening
  /// everything tagged for it. The one route that cuts across the pillars.
  Widget _needs(BuildContext context) {
    // Their own reasons for being here come first.
    final needs = needsInGoalOrder(userGoals());
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(context.l10n.exploreNeedsTitle),
        const SizedBox(height: Space.m),
        SizedBox(
          height: 22 + 18 * scale,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: needs.length,
            separatorBuilder: (_, _) => const SizedBox(width: Space.s),
            itemBuilder: (context, i) {
              final need = needs[i];
              return TagPill(
                label: need.label(context.l10n),
                icon: need.icon,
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
    final label = context.l10n.exploreSearch;
    return Semantics(
      button: true,
      child: Material(
        color: _tile(c),
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showSearch(
            context: context,
            delegate: _ExploreSearchDelegate(label),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                children: [
                  Icon(SysIcons.search, size: 22, color: c.textMuted),
                  const SizedBox(width: Space.m),
                  Text(
                    label,
                    style: context.type.body.copyWith(color: c.textMuted),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The four pillars, each a door in its own colour: two by two on a
  /// phone, four in a row where there is room.
  Widget _doors(BuildContext context) {
    final l10n = context.l10n;
    return CardGrid(
      minTileWidth: 150,
      maxColumns: 4,
      spacing: Space.m,
      children: [
        for (final page in pillarPages)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.m),
            child: PillarDoor(
              pillar: page.pillar,
              title: page.title(l10n),
              subtitle: page.door(l10n),
              art: SceneArt(
                page.scene,
                size: PillarDoor.artSize,
                on: context.tone(page.pillar),
              ),
              onTap: () =>
                  Navigator.of(context).push(PillarScreen.route(page.pillar)),
            ),
          ),
      ],
    );
  }

  /// One shelf for everything with more than one sitting to it: the
  /// courses, a day at a time, and the toolkits. Each says which it is.
  Widget _programs(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(l10n.exploreProgramsTitle),
        const SizedBox(height: Space.xs),
        Text(l10n.exploreProgramsSubtitle, style: context.type.caption),
        const SizedBox(height: Space.m),
        // Listens for itself: the course they're on leads.
        ValueListenableBuilder(
          valueListenable: CourseStore.instance,
          builder: (context, _, _) {
            final active = CourseStore.instance.active;
            return CardGrid(
              spacing: Space.m,
              children: [
                for (final course in [
                  ?active,
                  for (final course in courses)
                    if (course.id != active?.id) course,
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: CourseCard(course: course),
                  ),
                for (final page in pillarPages)
                  for (final kit in page.toolkits)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: PlainTile(
                        eyebrow: l10n.exploreLabelToolkit,
                        title: kit.title(l10n),
                        subtitle: kit.subtitle(l10n),
                        icon: kit.icon,
                        pillar: page.pillar,
                        onTap: () => kit.open(context),
                      ),
                    ),
              ],
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (context.isCupertino) {
      return _CupertinoExplore(sections: _sections(context));
    }
    return _list(context);
  }

  Widget _list(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(
        Space.page,
        Space.l,
        Space.page,
        // The tab bar's height: the page runs on under it.
        Space.xl + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        PageHeader(title: context.l10n.shellTabExplore),
        const SizedBox(height: Space.l),
        _searchBar(context),
        const SizedBox(height: Space.xl),
        ..._sections(context),
      ],
    );
  }

  /// Everything under the title and the search field.
  List<Widget> _sections(BuildContext context) => [
    _needs(context),
    const SizedBox(height: Space.xl),
    _doors(context),
    const SizedBox(height: Space.m),
    _programs(context),
  ];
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
          fontFamilyFallback: context.appFallback,
          fontSize: 16,
          color: c.ink,
        ),
      ),
    );
  }

  @override
  List<Widget> buildActions(BuildContext context) => [
    if (query.isNotEmpty)
      IconButton(icon: Icon(SysIcons.close), onPressed: () => query = ''),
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
  }
}

/// iPhone: Explore under an iOS large title, with the search field in the
/// bar. Tapping it folds the title away and shows search in the page.
class _CupertinoExplore extends StatefulWidget {
  const _CupertinoExplore({required this.sections});

  final List<Widget> sections;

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
    return CustomScrollView(
      slivers: [
        CupertinoSliverNavigationBar.search(
          largeTitle: Text(l10n.shellTabExplore),
          automaticallyImplyLeading: false,
          // More than one tab has a bar and stays built, so none flies
          // into the next page.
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
            // The large title's own margin, so the page hangs from one
            // edge.
            padding: EdgeInsets.fromLTRB(
              Space.l,
              Space.s,
              Space.l,
              Space.xl + inset,
            ),
            sliver: SliverList.list(children: widget.sections),
          ),
      ],
    );
  }
}
