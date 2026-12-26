import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

import '../billing/pricing_copy.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../content/content_catalog.dart';
import '../design/tokens.dart';
import '../discover/content_index.dart';
import '../discover/content_widgets.dart';
import '../discover/goals.dart';
import '../discover/library_widgets.dart';
import '../discover/usage_store.dart';
import '../home/home_ui.dart';
import '../l10n/l10n.dart';
import 'breath_line.dart';
import 'meditation_catalog.dart';
import 'meditations_screen.dart';

/// What the Meditate pillar holds: the things with a start and an end.
const sessionKinds = {ContentKind.meditation, ContentKind.breathing};

/// Every meditation and breathing exercise, what a free plan can open
/// first. Two passes rather than a sort, to keep the catalogue's order
/// within each.
List<ContentItem> sessionItems() {
  final all = [
    for (final item in contentIndex)
      if (sessionKinds.contains(item.kind)) item,
  ];
  return isPremiumUser() ? all : _freeFirst(all);
}

List<ContentItem> _freeFirst(List<ContentItem> items) => [
  for (final item in items)
    if (!item.premium) item,
  for (final item in items)
    if (item.premium) item,
];

/// The needs that get a door on the page and a chip in the library: those
/// enough of [items] answer, the person's own reasons for being here
/// first. A door with one thing behind it is not worth opening.
///
/// [goals] is only for tests; the app reads the signed-in person's.
List<Need> sessionNeeds(List<ContentItem> items, {Set<Need>? goals}) => [
  for (final need in needsInGoalOrder(goals ?? userGoals()))
    if (sessionsFor(need, items).length >= 3) need,
].take(6).toList();

/// Those of [items] that answer [need], in the order given.
List<ContentItem> sessionsFor(Need need, List<ContentItem> items) => [
  for (final item in items)
    if (item.needs.contains(need)) item,
];

/// A few sessions for the hour: the ones made for this part of the day,
/// then the ones for any time. One made for another part of the day is
/// left out (a morning session is not offered at night).
List<ContentItem> sessionsForNow(DateTime now) {
  final part = DayPart.of(now);
  final all = sessionItems();
  final suited = [
    for (final item in all)
      if (item.dayParts.contains(part)) item,
    for (final item in all)
      if (item.dayParts.isEmpty) item,
  ];
  return isPremiumUser() ? suited : _freeFirst(suited);
}

/// The rhythm [item] breathes to, when it is a breathing exercise.
BreathPattern? breathPatternOf(ContentItem item) {
  if (item.kind != ContentKind.breathing) return null;
  for (final pattern in breathPatternLibrary) {
    if (pattern.id == item.id) return pattern;
  }
  return null;
}

/// Opens [item], or offers Premium in the sessions' own words when it
/// needs a plan. [source] names where the tap came from.
void openSession(
  BuildContext context,
  ContentItem item, {
  required String source,
}) => openContent(
  context,
  item,
  source: source,
  premiumTitle: context.l10n.meditationsUpgradeTitle,
  premiumMessage: context.l10n.meditationsUpgradeMessage(introOffer),
);

/// One meditation or breathing exercise as a tile: its icon on the
/// pillar's wash (a breathing exercise with its rhythm drawn beside it),
/// its name, how long it takes and what it is for. A tap opens it; the
/// heart keeps it.
class SessionTile extends StatelessWidget {
  const SessionTile({
    super.key,
    required this.item,
    required this.source,
    this.forNeed,
  });

  final ContentItem item;

  /// The need the list around it was picked for, said on the tile in
  /// place of the session's first one.
  final Need? forNeed;

  /// Where the tile sits, for counting taps: "sessions:need:sleep".
  final String source;

  static const _band = 64.0;

  /// "8 min · Anxious": how long, then one thing it is for. One, because
  /// two rarely fit a tile: the need [forNeed] names when the session
  /// answers it, its first otherwise.
  static String metaOf(
    ContentItem item,
    AppLocalizations l10n, {
    Need? forNeed,
  }) {
    final need = item.needs.contains(forNeed)
        ? forNeed
        : item.needs.firstOrNull;
    return [
      if (item.minutes case final minutes?) l10n.sessionsMinutes(minutes),
      ?need?.label(l10n),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    final tone = context.tone(Pillar.meditate);
    final locked = item.premium && !isPremiumUser();
    final isNew = item.isNewAt(clock.now());
    final pattern = breathPatternOf(item);
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
        side: BorderSide(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openSession(context, item, source: source),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: _band,
              child: Stack(
                children: [
                  Positioned.fill(child: ColoredBox(color: tone.soft)),
                  // Between the icon and the heart, so the line never
                  // runs behind either.
                  if (pattern != null)
                    PositionedDirectional(
                      start: 64,
                      end: 46,
                      top: 0,
                      bottom: 0,
                      child: ExcludeSemantics(
                        child: CustomPaint(
                          painter: BreathLinePainter(
                            pattern: pattern,
                            color: tone.onSoft.withValues(alpha: 0.6),
                            minWidth: 36,
                          ),
                        ),
                      ),
                    ),
                  PositionedDirectional(
                    start: 10,
                    top: 10,
                    child: SizedBox.square(
                      dimension: 46,
                      child: Stack(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: c.card,
                            ),
                            child: Icon(
                              item.icon,
                              size: 22,
                              color: tone.onSoft,
                            ),
                          ),
                          if (locked)
                            PositionedDirectional(
                              end: 0,
                              bottom: 0,
                              child: ThumbLock(label: l10n.homeUiPremiumChip),
                            ),
                        ],
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    end: 2,
                    top: 12,
                    child: SaveButton(item: item),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.heading.copyWith(fontSize: 15),
                  ),
                  const SizedBox(height: 2),
                  // As tall with the "New" tag as without, so the rows
                  // of a grid keep one height.
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: MediaQuery.textScalerOf(context).scale(24),
                    ),
                    child: Row(
                      children: [
                        // Two lines, so a long need ("Sommeil difficile")
                        // or large text wraps and is not cut short.
                        Flexible(
                          child: Text(
                            metaOf(item, l10n, forNeed: forNeed),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: t.caption.copyWith(fontSize: 13),
                          ),
                        ),
                        if (isNew) ...[
                          const SizedBox(width: 6),
                          const NewChip(),
                        ],
                      ],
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

/// Tiles side by side, two to a row on a phone and up to four where there
/// is room.
class SessionGrid extends StatelessWidget {
  const SessionGrid({
    super.key,
    required this.items,
    required this.source,
    this.forNeed,
  });

  final List<ContentItem> items;
  final String source;

  /// See [SessionTile.forNeed].
  final Need? forNeed;

  @override
  Widget build(BuildContext context) => CardGrid(
    minTileWidth: 130,
    maxColumns: 4,
    spacing: Space.m,
    children: [
      for (final item in items)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.m),
          child: SessionTile(item: item, source: source, forNeed: forNeed),
        ),
    ],
  );
}

/// The sessions on the Meditate page: a door for each thing people come
/// for, opening the library on it, then rows to pick from at once: what
/// they opened last, once they have opened something, and a few that suit
/// the hour.
class SessionsShelf extends StatefulWidget {
  const SessionsShelf({super.key, required this.source, this.skipId});

  /// Where the shelf sits, for counting taps.
  final String source;

  /// A session the page already shows above, not to be repeated here.
  final String? skipId;

  /// How many tiles a row holds.
  static const rowLength = 6;

  @override
  State<SessionsShelf> createState() => _SessionsShelfState();
}

class _SessionsShelfState extends State<SessionsShelf> {
  /// What had been opened last when the page was. Read once: the rows stay
  /// as they are while the page is open.
  List<String> _recent = const [];

  @override
  void initState() {
    super.initState();
    // One more than a row holds, in case one of them is the page's start.
    UsageStore.instance.recentTimed(max: SessionsShelf.rowLength + 1).then((
      ids,
    ) {
      if (mounted && ids.isNotEmpty) setState(() => _recent = ids);
    });
  }

  String _forNow(AppLocalizations l10n, DateTime now) =>
      switch (DayPart.of(now)) {
        DayPart.morning => l10n.soundsForMorning,
        DayPart.afternoon => l10n.soundsForAfternoon,
        DayPart.evening => l10n.soundsForEvening,
        DayPart.night => l10n.soundsForNight,
      };

  Widget _row(String label, List<ContentItem> items) => TileRow(
    label: label,
    tiles: [
      for (final item in items) SessionTile(item: item, source: widget.source),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final items = sessionItems();
    final byId = {for (final item in items) item.id: item};
    final recent = [
      for (final id in _recent)
        if (byId[id] case final item? when id != widget.skipId) item,
    ].take(SessionsShelf.rowLength).toList();
    final now = clock.now();
    final suited = [
      for (final item in sessionsForNow(now))
        if (item.id != widget.skipId && !recent.contains(item)) item,
    ].take(SessionsShelf.rowLength).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Three to a row on a phone, all in one on an iPad.
        CardGrid(
          minTileWidth: 96,
          maxColumns: 6,
          spacing: Space.s,
          children: [
            for (final need in sessionNeeds(items))
              Padding(
                padding: const EdgeInsets.only(bottom: Space.s),
                child: DoorTile(
                  pillar: Pillar.meditate,
                  icon: need.icon,
                  title: need.label(l10n),
                  detail: l10n.sessionsCount(sessionsFor(need, items).length),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => MeditationsScreen(need: need),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (recent.isNotEmpty) ...[
          const SizedBox(height: Space.s),
          _row(l10n.sessionsRecent, recent),
        ],
        if (suited.isNotEmpty) ...[
          SizedBox(height: recent.isEmpty ? Space.s : Space.l),
          _row(_forNow(l10n, now), suited),
        ],
      ],
    );
  }
}
