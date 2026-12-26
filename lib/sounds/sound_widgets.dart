import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

import '../adaptive/icons.dart';
import '../adaptive/message.dart';
import '../adaptive/spinner.dart';
import '../billing/pricing_copy.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../content/content_catalog.dart';
import '../design/components.dart';
import '../design/tokens.dart';
import '../discover/content_index.dart';
import '../discover/content_widgets.dart';
import '../home/home_ui.dart';
import '../l10n/l10n.dart';
import 'player_screen.dart';
import 'recent_sounds.dart';
import 'sound_player.dart';
import 'sound_wave.dart';
import 'sounds_catalog.dart';
import 'sounds_screen.dart';

/// The index's entry for [sound]: what its heart and its "New" go by.
ContentItem? soundItem(Sound sound) {
  for (final item in contentIndex) {
    if (item.id == sound.id) return item;
  }
  return null;
}

/// [category]'s sounds, the ones a free plan can play first. Two passes
/// rather than a sort, to keep the catalogue's order within each.
List<Sound> soundsIn(SoundCategory category) {
  final all = [
    for (final sound in soundLibrary)
      if (sound.category == category) sound,
  ];
  if (isPremiumUser()) return all;
  return [
    for (final sound in all)
      if (!sound.premium) sound,
    for (final sound in all)
      if (sound.premium) sound,
  ];
}

/// The group that suits the hour: something to work to by day, to settle
/// with in the evening, to fall asleep to at night.
SoundCategory soundCategoryFor(DateTime now) => switch (DayPart.of(now)) {
  DayPart.morning || DayPart.afternoon => SoundCategory.focus,
  DayPart.evening => SoundCategory.calm,
  DayPart.night => SoundCategory.sleep,
};

/// A few sounds for the hour: its group, less anything the catalogue tags
/// for another part of the day (a morning piece is not offered at night).
List<Sound> soundsForNow(DateTime now) {
  final part = DayPart.of(now);
  bool fits(Sound sound) {
    final parts = soundItem(sound)?.dayParts ?? const <DayPart>{};
    return parts.isEmpty || parts.contains(part);
  }

  return [
    for (final sound in soundsIn(soundCategoryFor(now)))
      if (fits(sound)) sound,
  ];
}

/// Opens [sound] in its player, or offers Premium when it needs a plan.
/// [source] names where the tap came from, as [openContent] counts it.
void openSound(BuildContext context, Sound sound, {required String source}) {
  final l10n = context.l10n;
  final item = soundItem(sound);
  if (item != null) {
    openContent(
      context,
      item,
      source: source,
      premiumTitle: l10n.soundsUpgradeTitle,
      premiumMessage: l10n.soundsUpgradeMessage(introOffer),
    );
    return;
  }
  // A sound the index doesn't hold: the same gate, by hand.
  if (sound.premium && !isPremiumUser()) {
    showUpgradeSheet(
      context,
      item: sound.title,
      source: source,
      title: l10n.soundsUpgradeTitle,
      message: l10n.soundsUpgradeMessage(introOffer),
    );
    return;
  }
  Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => PlayerScreen(sound: sound)));
}

/// One sound as a tile: its own wave on the pillar's wash, its name, and a
/// button that plays it without leaving the list. A tap anywhere else
/// opens its player. A sound that needs a plan shows a lock where the
/// button would be.
class SoundTile extends StatelessWidget {
  const SoundTile({super.key, required this.sound, required this.source});

  final Sound sound;

  /// Where the tile sits, for counting taps: "sounds:sleep".
  final String source;

  static const _band = 64.0;

  Future<void> _toggle(BuildContext context) async {
    try {
      await SoundPlayer.instance.toggle(sound.asset);
    } catch (e) {
      debugPrint('Sound playback failed for ${sound.asset}: $e');
      if (context.mounted) {
        showAppMessage(context, context.l10n.soundsPlayError);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final player = SoundPlayer.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([
        player.nowPlaying,
        player.paused,
        player.preparing,
      ]),
      builder: (context, _) => _tile(
        context,
        active: player.isActive(sound.asset),
        preparing: player.preparing.value == sound.asset,
      ),
    );
  }

  /// [preparing]: the sound is being fetched before it can play.
  Widget _tile(
    BuildContext context, {
    required bool active,
    required bool preparing,
  }) {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    final tone = context.tone(Pillar.wellbeing);
    final locked = sound.premium && !isPremiumUser();
    final isNew = soundItem(sound)?.isNewAt(clock.now()) ?? false;
    final category = sound.category.text(l10n);
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
        side: active
            ? BorderSide(color: tone.solid, width: 1.6)
            : BorderSide(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openSound(context, sound, source: source),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: _band,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(color: active ? tone.solid : tone.soft),
                  ),
                  // Between the icon and the button, so the line never
                  // runs behind either.
                  PositionedDirectional(
                    start: 62,
                    end: 56,
                    top: 0,
                    bottom: 0,
                    child: ExcludeSemantics(
                      child: CustomPaint(
                        painter: SoundWavePainter(
                          sound: sound,
                          color: (active ? tone.onSolid : tone.onSoft)
                              .withValues(alpha: 0.6),
                          stroke: 1.8,
                          minWidth: 36,
                        ),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: 10,
                    top: 10,
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.card,
                      ),
                      child: Icon(sound.icon, size: 22, color: tone.onSoft),
                    ),
                  ),
                  PositionedDirectional(
                    end: 4,
                    top: 8,
                    child: locked
                        ? Padding(
                            padding: const EdgeInsets.all(9),
                            child: LockMark(
                              size: 30,
                              label: l10n.homeUiPremiumChip,
                            ),
                          )
                        : _PlayDot(
                            playing: active,
                            preparing: preparing,
                            tooltip: active
                                ? l10n.soundsPauseTooltip(sound.title)
                                : l10n.soundsPlayTooltip(sound.title),
                            onTap: () => _toggle(context),
                          ),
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
                    sound.title,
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
                        Flexible(
                          child: Text(
                            active
                                ? l10n.soundsPlayingCategory(category)
                                : category,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.caption.copyWith(
                              fontSize: 13,
                              color: active ? tone.onSoft : null,
                              fontWeight: active ? FontWeight.w600 : null,
                            ),
                          ),
                        ),
                        if (isNew && !active) ...[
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

/// The round play and pause button on a tile: 40 across, with a 48 target.
class _PlayDot extends StatelessWidget {
  const _PlayDot({
    required this.playing,
    required this.preparing,
    required this.tooltip,
    required this.onTap,
  });

  final bool playing;
  final bool preparing;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    return Semantics(
      button: true,
      label: tooltip,
      child: InkResponse(
        onTap: onTap,
        radius: 26,
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(shape: BoxShape.circle, color: c.ink),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Still a pause button while it's fetched: a tap keeps
                  // it from starting when it arrives.
                  if (preparing)
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: AppSpinner(strokeWidth: 2, color: c.onInk),
                      ),
                    ),
                  Icon(
                    playing ? SysIcons.pause : SysIcons.play,
                    size: 22,
                    color: c.onInk,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tiles side by side, two to a row on a phone and up to four where there
/// is room.
class SoundGrid extends StatelessWidget {
  const SoundGrid({super.key, required this.sounds, required this.source});

  final List<Sound> sounds;
  final String source;

  @override
  Widget build(BuildContext context) => CardGrid(
    minTileWidth: 130,
    maxColumns: 4,
    spacing: Space.m,
    children: [
      for (final sound in sounds)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.m),
          child: SoundTile(sound: sound, source: source),
        ),
    ],
  );
}

/// What is playing, floating over the foot of the library: its name, pause
/// and stop, and a tap back to its player. Nothing when nothing is loaded.
class NowPlayingBar extends StatelessWidget {
  const NowPlayingBar({super.key});

  /// The room to leave under a list this floats over.
  static const clearance = 88.0;

  @override
  Widget build(BuildContext context) {
    final player = SoundPlayer.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([player.nowPlaying, player.paused]),
      builder: (context, _) {
        final asset = player.nowPlaying.value;
        Sound? sound;
        for (final s in soundLibrary) {
          if (s.asset == asset) sound = s;
        }
        if (sound == null) return const SizedBox.shrink();
        return _bar(context, sound, paused: player.paused.value);
      },
    );
  }

  Widget _bar(BuildContext context, Sound sound, {required bool paused}) {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    final player = SoundPlayer.instance;
    return GlassSurface(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.hero),
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => PlayerScreen(sound: sound))),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 4, 8),
            child: Row(
              children: [
                IconHolder(icon: sound.icon, pillar: Pillar.wellbeing),
                const SizedBox(width: Space.m),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sound.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.heading.copyWith(fontSize: 15),
                      ),
                      Text(
                        paused
                            ? l10n.soundsPaused
                            : l10n.soundsPlayingCategory(
                                sound.category.text(l10n),
                              ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.caption.copyWith(fontSize: 13),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: paused
                      ? l10n.soundsPlayTooltip(sound.title)
                      : l10n.soundsPauseTooltip(sound.title),
                  onPressed: paused ? player.resume : player.pause,
                  icon: Icon(
                    paused ? SysIcons.play : SysIcons.pause,
                    color: c.ink,
                  ),
                ),
                IconButton(
                  tooltip: l10n.soundsStop,
                  onPressed: player.stop,
                  icon: Icon(SysIcons.close, color: c.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The sounds on the Wellbeing page: three doors, one per mood, each
/// opening the library on it, then rows to pick from at once: what they
/// played last, once they have played something, and a few that suit the
/// hour.
class SoundsShelf extends StatefulWidget {
  const SoundsShelf({super.key, required this.source, this.skipId});

  /// Where the shelf sits, for counting taps.
  final String source;

  /// A sound the page already shows above, not to be repeated here.
  final String? skipId;

  /// How many tiles the row holds.
  static const rowLength = 6;

  @override
  State<SoundsShelf> createState() => _SoundsShelfState();
}

class _SoundsShelfState extends State<SoundsShelf> {
  /// What had been played when the page was opened. Not followed after
  /// that: a row that reshuffled as a sound started would move the tile
  /// out from under the finger that started it.
  List<String> _recent = RecentSounds.instance.value;

  @override
  void initState() {
    super.initState();
    RecentSounds.instance.load().then((_) {
      if (mounted) setState(() => _recent = RecentSounds.instance.value);
    });
  }

  String _forNow(AppLocalizations l10n, DateTime now) =>
      switch (DayPart.of(now)) {
        DayPart.morning => l10n.soundsForMorning,
        DayPart.afternoon => l10n.soundsForAfternoon,
        DayPart.evening => l10n.soundsForEvening,
        DayPart.night => l10n.soundsForNight,
      };

  /// A labelled row of tiles to scroll sideways, all of one height
  /// however long their names run.
  List<Widget> _row(BuildContext context, String label, List<Sound> sounds) => [
    const SizedBox(height: Space.l),
    Text(
      label,
      style: context.type.label.copyWith(color: context.brand.textMuted),
    ),
    const SizedBox(height: Space.s),
    SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, sound) in sounds.indexed)
              Padding(
                padding: EdgeInsetsDirectional.only(
                  start: i == 0 ? 0 : Space.m,
                ),
                child: SizedBox(
                  width: 156,
                  child: SoundTile(sound: sound, source: widget.source),
                ),
              ),
          ],
        ),
      ),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final library = soundLibrary;
    final played = [
      for (final id in _recent)
        for (final sound in library)
          if (sound.id == id && id != widget.skipId) sound,
    ];
    final now = clock.now();
    final suited = [
      for (final sound in soundsForNow(now))
        if (sound.id != widget.skipId && !played.contains(sound)) sound,
    ].take(SoundsShelf.rowLength).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, category) in SoundCategory.inOrder.indexed) ...[
              if (i > 0) const SizedBox(width: Space.s),
              Expanded(
                child: _MoodDoor(
                  category: category,
                  count: library
                      .where((sound) => sound.category == category)
                      .length,
                ),
              ),
            ],
          ],
        ),
        if (played.isNotEmpty) ..._row(context, l10n.soundsRecent, played),
        if (suited.isNotEmpty) ..._row(context, _forNow(l10n, now), suited),
      ],
    );
  }
}

/// One mood as a door on the pillar's wash: what it is, and how many
/// sounds are behind it.
class _MoodDoor extends StatelessWidget {
  const _MoodDoor({required this.category, required this.count});

  final SoundCategory category;
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final l10n = context.l10n;
    final tone = context.tone(Pillar.wellbeing);
    return Semantics(
      container: true,
      button: true,
      child: Material(
        color: tone.soft,
        borderRadius: BorderRadius.circular(Radii.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => SoundsScreen(category: category)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(Space.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(category.icon, size: 24, color: tone.onSoft),
                const SizedBox(height: 10),
                // One line, shrunk to fit: a long word in another
                // language, or large text, on a third of a small phone.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    category.text(l10n),
                    maxLines: 1,
                    style: t.heading.copyWith(fontSize: 15),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    l10n.soundsCount(count),
                    maxLines: 1,
                    style: t.caption.copyWith(fontSize: 13, color: tone.onSoft),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
