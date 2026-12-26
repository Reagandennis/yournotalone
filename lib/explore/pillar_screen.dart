import 'package:flutter/material.dart';

import '../brand.dart';
import '../brand_layout.dart';
import '../design/components.dart';
import '../design/pillar_figure.dart';
import '../design/sky_header.dart';
import '../design/tokens.dart';
import '../discover/content_index.dart';
import '../discover/content_widgets.dart';
import '../discover/goals.dart';
import '../home/home_ui.dart';
import '../l10n/l10n.dart';
import 'pillar_pages.dart';

/// One pillar, on the template all four share: itself on its colour,
/// one free thing to start with, its own screens, then what it holds by
/// kind, a few of each with a way to the rest.
class PillarScreen extends StatelessWidget {
  const PillarScreen({super.key, required this.page});

  final PillarPage page;

  /// How many of a kind a shelf shows before "See all".
  static const shelfLength = 3;

  static Route<void> route(Pillar pillar) =>
      MaterialPageRoute(builder: (_) => PillarScreen(page: pageOf(pillar)));

  @override
  Widget build(BuildContext context) =>
      // Rebuilt when a plan is bought, so the locks go at once.
      PremiumBuilder(builder: (context, _) => _page(context));

  String get _source => 'pillar:${page.pillar.name}';

  void _seeAll(BuildContext context, PillarShelf shelf, List<ContentItem> all) {
    final l10n = context.l10n;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder:
            shelf.all ??
            (_) => ContentListScreen(
              title: shelf.title(l10n),
              subtitle: shelf.subtitle(l10n),
              items: all,
              source: '$_source:${shelf.id}',
            ),
      ),
    );
  }

  Widget _links(BuildContext context, List<PillarLink> links) => CardGrid(
    spacing: Space.m,
    children: [
      for (final link in links)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PlainTile(
            icon: link.icon,
            pillar: page.pillar,
            title: link.title(context.l10n),
            subtitle: link.subtitle(context.l10n),
            onTap: () => link.open(context),
          ),
        ),
    ],
  );

  Widget _page(BuildContext context) {
    final l10n = context.l10n;
    // Only what they said they came for: without it, the page's own first
    // free thing.
    final goals = userGoals();
    final start = page.startHere([
      for (final need in needsInGoalOrder(goals))
        if (goals.contains(need)) need,
    ]);
    return Scaffold(
      body: SkyPage(
        maxWidth: kWideMaxWidth,
        header: (banner) => SkyHeader(
          sky: Sky.of(context.tone(page.pillar), context.brand),
          back: true,
          title: page.title(l10n),
          line: page.intro(l10n),
          friend: page.pillar,
          banner: banner,
        ),
        children: [
        if (start != null) ...[
          SectionTitle(l10n.planStartHere),
          const SizedBox(height: Space.m),
          ContentRow(item: start, source: '$_source:start'),
        ],
        if (page.links.isNotEmpty) ...[
          const SizedBox(height: Space.l),
          if (page.linksTitle != null) ...[
            SectionTitle(page.linksTitle!(l10n)),
            const SizedBox(height: Space.m),
          ],
          _links(context, page.links),
        ],
        for (final shelf in page.shelves)
          ..._shelf(context, shelf, skip: start),
        if (page.toolkits.isNotEmpty) ...[
          const SizedBox(height: Space.l),
          SectionTitle(l10n.pillarToolkitsTitle),
          const SizedBox(height: Space.m),
          _links(context, page.toolkits),
        ],
        ],
      ),
    );
  }

  /// A few of [shelf]'s things, not repeating the one under "Start here",
  /// and "See all" when there are more.
  List<Widget> _shelf(
    BuildContext context,
    PillarShelf shelf, {
    ContentItem? skip,
  }) {
    final all = page.itemsOf(shelf);
    if (all.isEmpty) return const [];
    if (shelf.body case final body?) {
      return [
        const SizedBox(height: Space.l),
        SectionTitle(
          shelf.title(context.l10n),
          action: context.l10n.homeUiSeeAll,
          onAction: () => _seeAll(context, shelf, all),
        ),
        const SizedBox(height: Space.m),
        body(context, '$_source:${shelf.id}', skip),
      ];
    }
    final shown = [
      for (final item in all)
        if (item.id != skip?.id) item,
    ].take(shelfLength).toList();
    if (shown.isEmpty) return const [];
    final more = all.length > shown.length;
    return [
      const SizedBox(height: Space.l),
      SectionTitle(
        shelf.title(context.l10n),
        action: more ? context.l10n.homeUiSeeAll : null,
        onAction: more ? () => _seeAll(context, shelf, all) : null,
      ),
      const SizedBox(height: Space.m),
      CardGrid(
        spacing: Space.m,
        children: [
          for (final item in shown)
            ContentRow(item: item, source: '$_source:${shelf.id}'),
        ],
      ),
    ];
  }
}
