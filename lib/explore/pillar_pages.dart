import 'package:flutter/material.dart';

import '../cbt/cbt_screen.dart';
import '../design/content_look.dart';
import '../design/illustration.dart';
import '../design/tokens.dart';
import '../discover/content_index.dart';
import '../home/mood_history_screen.dart';
import '../journal/journal_hub_screen.dart';
import '../journal/journal_screen.dart';
import '../journal/new_entry.dart';
import '../l10n/l10n.dart';
import '../recovery/recovery_screen.dart';
import '../sleep/sleep_screen.dart';
import '../sounds/sound_widgets.dart';
import '../sounds/sounds_screen.dart';
import '../stress/stress_screen.dart';

/// A screen a pillar page leads to that isn't a piece of content: the
/// journal, the recovery tracker, a toolkit.
class PillarLink {
  const PillarLink({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.open,
  });

  final IconData icon;
  final String Function(AppLocalizations l10n) title;
  final String Function(AppLocalizations l10n) subtitle;
  final void Function(BuildContext context) open;
}

/// One kind of thing on a pillar page: a few of them, and a way to the
/// rest.
class PillarShelf {
  const PillarShelf({
    required this.id,
    required this.kinds,
    required this.title,
    required this.subtitle,
    this.all,
    this.body,
  });

  /// Names the shelf where a tap is counted; never shown.
  final String id;
  final Set<ContentKind> kinds;
  final String Function(AppLocalizations l10n) title;

  /// The line under the title on the list "See all" opens.
  final String Function(AppLocalizations l10n) subtitle;

  /// The screen "See all" opens when this kind has one of its own (the
  /// sounds with their mixer, the prompts in their groups); a plain list
  /// of the shelf otherwise.
  final WidgetBuilder? all;

  /// Drawn in place of the plain rows, for a kind with a better way to be
  /// browsed (the sounds, by mood). [source] is where a tap is counted;
  /// [skip] is what the page already shows under "Start here".
  final Widget Function(
    BuildContext context,
    String source,
    ContentItem? skip,
  )?
  body;
}

/// One of the four pillars as a page: its drawing and colour, where to
/// start, its own screens, and its content by kind.
class PillarPage {
  const PillarPage({
    required this.pillar,
    required this.scene,
    required this.title,
    required this.door,
    required this.intro,
    required this.shelves,
    this.linksTitle,
    this.links = const [],
    this.toolkits = const [],
  });

  final Pillar pillar;
  final Scene scene;
  final String Function(AppLocalizations l10n) title;

  /// What is behind the door, in a few words, on Explore.
  final String Function(AppLocalizations l10n) door;

  /// The line under the title on the page itself.
  final String Function(AppLocalizations l10n) intro;
  final List<PillarShelf> shelves;
  final String Function(AppLocalizations l10n)? linksTitle;
  final List<PillarLink> links;
  final List<PillarLink> toolkits;

  /// Everything of [shelf]'s kinds that belongs to this pillar, what a
  /// free plan opens first. Two passes rather than a sort, which in Dart
  /// isn't guaranteed to keep the catalogue's order.
  List<ContentItem> itemsOf(PillarShelf shelf) {
    bool here(ContentItem item) =>
        shelf.kinds.contains(item.kind) && pillarOf(item) == pillar;
    return [
      for (final item in contentIndex)
        if (here(item) && !item.premium) item,
      for (final item in contentIndex)
        if (here(item) && item.premium) item,
    ];
  }

  /// The first thing to try: free, and for what they came to the app for
  /// when something here is.
  ContentItem? startHere(List<Need> goals) {
    final free = [
      for (final shelf in shelves)
        for (final item in itemsOf(shelf))
          if (!item.premium) item,
    ];
    for (final goal in goals) {
      for (final item in free) {
        if (item.needs.contains(goal)) return item;
      }
    }
    return free.firstOrNull;
  }
}

void _push(BuildContext context, WidgetBuilder builder) =>
    Navigator.of(context).push(MaterialPageRoute(builder: builder));

/// The four pages, in the order of the doors on Explore.
final pillarPages = <PillarPage>[
  PillarPage(
    pillar: Pillar.meditate,
    scene: Scene.meditate,
    title: (l) => l.explorePillarMeditate,
    door: (l) => l.exploreDoorMeditateSub,
    intro: (l) => l.pillarMeditateIntro,
    shelves: [
      PillarShelf(
        id: 'sessions',
        kinds: const {ContentKind.meditation},
        title: (l) => l.exploreCollectionMeditationsTitle,
        subtitle: (l) => l.exploreCollectionMeditationsSubtitle,
      ),
      PillarShelf(
        id: 'rhythms',
        kinds: const {ContentKind.breathing},
        title: (l) => l.exploreCollectionBreathingTitle,
        subtitle: (l) => l.exploreCollectionBreathingSubtitle,
      ),
    ],
  ),
  PillarPage(
    pillar: Pillar.wellbeing,
    scene: Scene.wellbeing,
    title: (l) => l.explorePillarWellbeing,
    door: (l) => l.exploreDoorWellbeingSub,
    intro: (l) => l.pillarWellbeingIntro,
    shelves: [
      PillarShelf(
        id: 'loops',
        kinds: const {ContentKind.sound},
        title: (l) => l.pillarSoundsTitle,
        subtitle: (l) => l.exploreCollectionSoundsSubtitle,
        all: (_) => const SoundsScreen(),
        body: (context, source, skip) =>
            SoundsShelf(source: source, skipId: skip?.id),
      ),
      PillarShelf(
        id: 'tools',
        kinds: const {ContentKind.tool},
        title: (l) => l.toolkitToolsTitle,
        subtitle: (l) => l.pillarWellbeingIntro,
      ),
      PillarShelf(
        id: 'reads',
        kinds: const {ContentKind.lesson},
        title: (l) => l.exploreCollectionReadsTitle,
        subtitle: (l) => l.exploreCollectionReadsSubtitle,
      ),
    ],
    toolkits: [
      PillarLink(
        icon: Icons.bedtime_rounded,
        title: (l) => l.exploreProgramSleepTitle,
        subtitle: (l) => l.exploreProgramSleepBlurb,
        open: (context) => Navigator.of(context).push(SleepScreen.route()),
      ),
      PillarLink(
        icon: Icons.spa_rounded,
        title: (l) => l.exploreProgramStressTitle,
        subtitle: (l) => l.exploreProgramStressBlurb,
        open: (context) => Navigator.of(context).push(StressScreen.route()),
      ),
    ],
  ),
  PillarPage(
    pillar: Pillar.journal,
    scene: Scene.journal,
    title: (l) => l.explorePillarJournal,
    door: (l) => l.exploreDoorJournalSub,
    intro: (l) => l.pillarJournalIntro,
    linksTitle: (l) => l.pillarJournalLinks,
    links: [
      PillarLink(
        icon: Icons.menu_book_rounded,
        title: (l) => l.journalHubMyJournal,
        subtitle: (l) => l.journalHubMyJournalDetail,
        open: (context) => _push(context, (_) => const JournalScreen()),
      ),
      PillarLink(
        icon: Icons.edit_note_rounded,
        title: (l) => l.journalHubFreeWrite,
        subtitle: (l) => l.journalHubFreeWriteDetail,
        open: (context) => openNewJournalEntry(context),
      ),
      PillarLink(
        icon: Icons.insights_rounded,
        title: (l) => l.journalHubMoodHistory,
        subtitle: (l) => l.journalHubMoodHistoryDetail,
        open: (context) => _push(context, (_) => const MoodHistoryScreen()),
      ),
    ],
    shelves: [
      PillarShelf(
        id: 'prompts',
        kinds: const {ContentKind.prompt},
        title: (l) => l.exploreCollectionPromptsTitle,
        subtitle: (l) => l.exploreCollectionPromptsSubtitle,
        all: (_) => const JournalHubScreen(),
      ),
      PillarShelf(
        id: 'tools',
        kinds: const {ContentKind.tool},
        title: (l) => l.toolkitToolsTitle,
        subtitle: (l) => l.exploreProgramCbtBlurb,
      ),
      PillarShelf(
        id: 'reads',
        kinds: const {ContentKind.lesson},
        title: (l) => l.exploreCollectionReadsTitle,
        subtitle: (l) => l.exploreCollectionReadsSubtitle,
      ),
    ],
    toolkits: [
      PillarLink(
        icon: Icons.psychology_rounded,
        title: (l) => l.exploreProgramCbtTitle,
        subtitle: (l) => l.exploreProgramCbtBlurb,
        open: (context) => Navigator.of(context).push(CbtScreen.route()),
      ),
    ],
  ),
  PillarPage(
    pillar: Pillar.recovery,
    scene: Scene.recovery,
    title: (l) => l.explorePillarRecovery,
    door: (l) => l.exploreDoorRecoverySub,
    intro: (l) => l.pillarRecoveryIntro,
    links: [
      PillarLink(
        icon: Icons.flag_rounded,
        title: (l) => l.pillarMyRecoveryTitle,
        subtitle: (l) => l.pillarMyRecoverySub,
        open: (context) => _push(context, (_) => const RecoveryScreen()),
      ),
    ],
    shelves: [
      PillarShelf(
        id: 'tools',
        kinds: const {
          ContentKind.recovery,
          ContentKind.tool,
          ContentKind.lesson,
        },
        title: (l) => l.exploreCollectionRecoveryTitle,
        subtitle: (l) => l.exploreCollectionRecoverySubtitle,
      ),
    ],
  ),
];

/// [pillar]'s page.
PillarPage pageOf(Pillar pillar) =>
    pillarPages.firstWhere((page) => page.pillar == pillar);
