import 'package:flutter/material.dart';

import '../adaptive/icons.dart';
import '../brand_layout.dart';
import '../design/components.dart';
import '../design/illustration.dart';
import '../design/tokens.dart';
import '../discover/content_index.dart';
import '../discover/content_widgets.dart';
import '../discover/goals.dart';
import '../home/home_ui.dart';
import '../l10n/l10n.dart';
import 'pillar_pages.dart';

/// One pillar, on the template all four share: its drawing on its colour,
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
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kWideMaxWidth),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                Space.page,
                Space.m,
                Space.page,
                Space.xxl,
              ),
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: RoundIconButton(
                    icon: SysIcons.back,
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).backButtonTooltip,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ),
                const SizedBox(height: Space.l),
                _PillarHeader(page: page),
                if (start != null) ...[
                  const SizedBox(height: Space.xl),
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
          ),
        ),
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

/// The top of a pillar page: its name and one line on its colour, with
/// its drawing.
class _PillarHeader extends StatelessWidget {
  const _PillarHeader({required this.page});

  final PillarPage page;

  static const _art = 132.0;

  @override
  Widget build(BuildContext context) {
    final tone = context.tone(page.pillar);
    final t = context.type;
    final on = tone.onSolid;
    final l10n = context.l10n;
    return Material(
      color: tone.solid,
      borderRadius: BorderRadius.circular(Radii.hero),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 168),
        child: Stack(
          alignment: AlignmentDirectional.centerStart,
          children: [
            PositionedDirectional(
              end: 4,
              bottom: 0,
              width: _art,
              height: _art,
              child: SceneArt(page.scene, size: _art, on: tone),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                Space.page,
                Space.xl,
                _art + 4,
                Space.xl,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: _WholeWords(
                      page.title(l10n),
                      style: t.display.copyWith(color: on),
                    ),
                  ),
                  const SizedBox(height: Space.s),
                  Text(
                    page.intro(l10n),
                    style: t.body.copyWith(
                      fontSize: 15,
                      height: 1.4,
                      color: on.withValues(alpha: 0.88),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A title that wraps between words and never inside one: where its
/// longest word is wider than the room (large text on a small phone, a
/// long word in another language), the type comes down until it fits.
class _WholeWords extends StatelessWidget {
  const _WholeWords(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      // Measured in the face it is drawn in: the style alone names none.
      final drawn = DefaultTextStyle.of(context).style.merge(style);
      var widest = 0.0;
      for (final word in text.split(RegExp(r'\s+'))) {
        final painter = TextPainter(
          text: TextSpan(text: word, style: drawn),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        if (painter.width > widest) widest = painter.width;
        painter.dispose();
      }
      final fits = widest <= constraints.maxWidth || widest == 0;
      return Text(
        text,
        style: fits
            ? style
            : style.copyWith(
                fontSize:
                    style.fontSize! * (constraints.maxWidth / widest) * 0.98,
              ),
      );
    },
  );
}
