import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../adaptive/icons.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../care/care_dashboard_screen.dart';
import '../care/care_repository.dart';
import '../care/therapist_sessions_screen.dart';
import '../content/content_catalog.dart';
import '../design/components.dart';
import '../design/pillar_figure.dart';
import '../design/sky_header.dart';
import '../design/tokens.dart';
import '../discover/content_widgets.dart';
import '../discover/saved_store.dart';
import '../journal/journal_hub_screen.dart';
import '../l10n/l10n.dart';
import '../media/download_strings.dart';
import '../media/downloads_screen.dart';
import '../practice/practice_repository.dart';
import '../practice/practice_screen.dart';
import '../privacy/app_lock.dart';
import '../rhythm/rhythm.dart';
import '../rhythm/rhythm_card.dart';
import '../rhythm/rhythm_screen.dart';
import '../safety_plan/safety_plan_screen.dart';
import '../support/crisis_screen.dart';
import '../support/faq_screen.dart';
import '../health/health_card.dart';
import '../support/support_actions.dart';
import 'home_ui.dart';
import 'my_plan_screen.dart';
import 'mood_face.dart';
import 'mood_history_screen.dart';
import 'mood_insights_screen.dart';
import 'mood_repository.dart';
import 'mood_scale.dart';
import 'settings_tab.dart';

/// The You tab: who's signed in and on which plan, with Settings behind
/// the gear; how it's going (the week's sunrise, the week's moods,
/// practice so far, insights); their own things; their plan; where to
/// turn for support; and, for the care team only, their tools.
class YouTab extends StatefulWidget {
  const YouTab({
    super.key,
    this.practice,
    this.mood,
    this.roles,
    this.reselected,
  });

  /// Injectable so progress can be driven with known sessions.
  final PracticeRepository? practice;

  /// Injectable so the week can be driven with known moods.
  final MoodRepository? mood;

  /// Injectable so the care team's tools can be shown without a server.
  final Future<CareRoles> Function()? roles;

  /// Fires when the You tab is picked in the shell, so what's shown can
  /// catch up with what was done on the other tabs.
  final Listenable? reselected;

  @override
  State<YouTab> createState() => _YouTabState();
}

class _YouTabState extends State<YouTab> {
  late final _practiceRepo = widget.practice ?? PracticeRepository();
  late final _moodRepo = widget.mood ?? MoodRepository();
  late final _rhythmRepo = RhythmRepository(practice: _practiceRepo);

  /// Roles come from the server, so for everyone else the care team's
  /// section never appears.
  late final Future<CareRoles> _roles =
      (widget.roles ?? CareRepository().fetchRoles)();

  PracticeSummary? _practice;

  /// The week's sunrise; null until loaded.
  Rhythm? _rhythm;

  /// Check-ins from the last seven days; null until loaded.
  List<MoodEntry>? _week;

  @override
  void initState() {
    super.initState();
    widget.reselected?.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(YouTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reselected != widget.reselected) {
      oldWidget.reselected?.removeListener(_load);
      widget.reselected?.addListener(_load);
    }
  }

  @override
  void dispose() {
    widget.reselected?.removeListener(_load);
    super.dispose();
  }

  /// Each part fails on its own and keeps what it showed before.
  void _load() {
    _practiceRepo
        .fetchSummary()
        .then((summary) {
          if (mounted) setState(() => _practice = summary);
        })
        .catchError((_) {});
    _rhythmRepo
        .fetch()
        .then((rhythm) {
          if (mounted) setState(() => _rhythm = rhythm);
        })
        .catchError((_) {});
    _moodRepo
        .fetchHistory(days: 7)
        .then((entries) {
          if (mounted) setState(() => _week = entries);
        })
        .catchError((_) {});
  }

  /// Opens a page, and catches up when it closes: a name edited in
  /// Settings, a goal changed, something unsaved.
  Future<void> _open(Route<void> route) async {
    await Navigator.of(context).push(route);
    if (!mounted) return;
    setState(() {});
    _load();
  }

  void _page(Widget screen) =>
      _open(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _openRhythm(Rhythm rhythm) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => RhythmScreen(rhythm: rhythm)));
    // The goal may have changed there.
    final goal = await RhythmGoal.read();
    if (mounted) setState(() => _rhythm = _rhythm?.withGoal(goal));
  }

  /// Whose page it is, and the four of them along the foot of the sky.
  Widget _header(bool premium, {required bool banner}) {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    final sky = Sky.of(context.tone(Pillar.recovery), c);
    final meta = Supabase.instance.client.auth.currentUser?.userMetadata;
    final name = (meta?['full_name'] as String?)?.trim();
    final displayName = (name == null || name.isEmpty)
        ? l10n.settingsYourAccount
        : name;
    final avatarUrl = (meta?['avatar_url'] as String?) ?? '';
    final initial = Center(
      child: ExcludeSemantics(
        child: Text(
          displayName.characters.first.toUpperCase(),
          style: t.title.copyWith(color: c.ink),
        ),
      ),
    );
    return SkyHeader(
      sky: sky,
      banner: banner,
      stage: Pillar.values,
      stageWidth: 56,
      action: RoundIconButton(
        icon: SysIcons.settings,
        tooltip: l10n.settingsTitle,
        onPressed: () => _open(SettingsScreen.route()),
      ),
      words: Padding(
        // Clear of the settings button.
        padding: EdgeInsetsDirectional.only(top: banner ? Space.m : 0, end: 56),
        child: Row(
          children: [
            Container(
              width: 56,
              height: 56,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: c.card, shape: BoxShape.circle),
              child: avatarUrl.isEmpty
                  ? initial
                  : Image.network(
                      avatarUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => initial,
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.title.copyWith(color: sky.on),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    premium ? l10n.settingsPremiumPlan : l10n.settingsFreePlan,
                    style: t.body.copyWith(color: sky.on),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The last seven days as small faces, today on the right, and the way
  /// into the history. Behind the journal and mood lock, when that's on,
  /// only a line saying so; before the first check-in, the plain link.
  Widget _weekCard() => ListenableBuilder(
    listenable: AppLock.instance,
    builder: (context, _) {
      final l10n = context.l10n;
      final week = _week;
      void open() => _page(const MoodHistoryScreen());
      if (week == null || week.isEmpty) {
        return PlainTile(
          icon: Icons.calendar_month_outlined,
          title: l10n.moodHistoryTitle,
          subtitle: l10n.youMoodHistorySub,
          onTap: open,
        );
      }
      if (AppLock.instance.locked) {
        return PlainTile(
          icon: Icons.lock_outline_rounded,
          title: l10n.lockWeekLocked,
          onTap: open,
        );
      }
      return _openWeek(week, open);
    },
  );

  Widget _openWeek(List<MoodEntry> week, VoidCallback open) {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    final now = clock.now();
    final today = DateTime(now.year, now.month, now.day);
    final letters = l10n.rhythmWeekdayLetters.split(' ');
    return PlainCard(
      onTap: open,
      padding: const EdgeInsets.fromLTRB(Space.l, 14, Space.m, Space.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.homeYourWeek,
                  style: t.heading.copyWith(fontSize: 17),
                ),
              ),
              Text(l10n.homeHistory, style: t.label.copyWith(color: c.blue)),
              Icon(SysIcons.chevronRight, size: 22, color: c.textMuted),
            ],
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.only(right: Space.xs),
            child: Row(
              children: [
                for (var back = 6; back >= 0; back--)
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final day = DateTime(
                          today.year,
                          today.month,
                          today.day - back,
                        );
                        final entry = week
                            .where((e) => DateUtils.isSameDay(e.date, day))
                            .firstOrNull;
                        return Column(
                          children: [
                            SizedBox(
                              width: 26,
                              height: 26,
                              child: entry == null
                                  ? Center(
                                      child: Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: moodIdleColor(c),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    )
                                  : MoodFace(
                                      level: moodLevels[entry.index],
                                      size: 26,
                                    ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              letters[day.weekday - 1],
                              style: t.caption.copyWith(
                                fontSize: 12,
                                fontWeight: back == 0
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: back == 0 ? c.ink : c.textMuted,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _progress(bool premium) {
    final l10n = context.l10n;
    final summary = _practice;
    final week = _week;
    return _section(l10n.youProgress, [
      if (_rhythm case final rhythm?)
        RhythmCard(rhythm: rhythm, onTap: () => _openRhythm(rhythm)),
      _weekCard(),
      // What the app remembers about you. Hidden until there is something
      // to show, so a first-time user isn't greeted by a row of zeroes.
      if (summary != null && !summary.isEmpty)
        PlainTile(
          icon: Icons.self_improvement_rounded,
          title: l10n.homeYourPractice,
          subtitle: l10n.homePracticeSummary(
            summary.minutesThisWeek.round(),
            summary.sessions,
          ),
          onTap: () => _page(const PracticeScreen()),
        ),
      // Not worth showing before there's a check-in to talk about.
      if (week != null && week.isNotEmpty)
        PlainTile(
          icon: Icons.insights_rounded,
          title: l10n.homeYourInsights,
          subtitle: l10n.homeInsightsSub,
          locked: !premium,
          lockedLabel: l10n.homeUiPremiumChip,
          onTap: () => openMoodInsights(context, source: 'you:insights'),
        ),
      // Sleep and steps once linked; before that, one offer to link, after
      // the first week. Nothing when there is neither.
      const HealthCard(),
    ]);
  }

  List<Widget> _myThings() {
    final l10n = context.l10n;
    return _section(l10n.youMyThings, [
      PlainTile(
        icon: Icons.edit_note_rounded,
        pillar: Pillar.journal,
        title: l10n.journalTitle,
        subtitle: l10n.youJournalSub,
        onTap: () => _page(const JournalHubScreen()),
      ),
      // What they've hearted, newest first.
      ValueListenableBuilder<Set<String>>(
        valueListenable: SavedStore.instance,
        builder: (context, _, _) {
          final items = SavedStore.instance.items;
          return PlainTile(
            icon: Icons.favorite_border_rounded,
            title: l10n.homeSaved,
            subtitle: l10n.youSavedCount(items.length),
            onTap: () => _open(
              ContentListScreen.route(
                ContentListScreen(
                  title: l10n.homeSaved,
                  subtitle: l10n.youSavedSub,
                  items: items,
                  source: 'you:saved',
                ),
              ),
            ),
          );
        },
      ),
      // Only with the catalogue snapshot on: before that, all audio ships
      // inside the app and there's nothing to download.
      if (catalogSnapshotEnabled)
        PlainTile(
          icon: Icons.download_for_offline_outlined,
          title: DownloadStrings.settingsRow,
          subtitle: l10n.youDownloadsSub,
          onTap: () => _open(DownloadsScreen.route()),
        ),
    ]);
  }

  List<Widget> _myPlan() {
    final l10n = context.l10n;
    return _section(l10n.youMyPlan, [
      PlainTile(
        icon: Icons.event_note_rounded,
        title: l10n.youMyPlan,
        subtitle: l10n.youMyPlanSub,
        onTap: () => _open(MyPlanScreen.route()),
      ),
    ]);
  }

  List<Widget> _support() {
    final l10n = context.l10n;
    return _section(l10n.settingsSupport, [
      PlainTile(
        icon: Icons.health_and_safety_outlined,
        // Red, with its shield: the one colour that isn't a pillar's here.
        pillar: Pillar.journal,
        title: l10n.settingsCrisisResources,
        onTap: () => _page(const CrisisScreen()),
      ),
      PlainTile(
        icon: Icons.shield_outlined,
        title: l10n.safetyPlanTitle,
        onTap: () => _open(SafetyPlanScreen.route()),
      ),
      PlainTile(
        icon: SysIcons.help,
        title: l10n.settingsFaq,
        onTap: () => _page(const FaqScreen()),
      ),
      PlainTile(
        icon: Icons.mail_outline_rounded,
        title: l10n.settingsContactUs,
        onTap: () => contactSupport(context),
      ),
      PlainTile(
        icon: Icons.star_outline_rounded,
        title: l10n.settingsRateApp,
        onTap: () => rateApp(context),
      ),
    ]);
  }

  /// For the care team and therapists only.
  Widget _careTeam() => FutureBuilder<CareRoles>(
    future: _roles,
    builder: (context, snapshot) {
      final roles = snapshot.data ?? CareRoles.none;
      if (!roles.isAdmin && !roles.isTherapist) {
        return const SizedBox.shrink();
      }
      final l10n = context.l10n;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _section(l10n.settingsCareTeam, [
          if (roles.isAdmin)
            PlainTile(
              icon: Icons.space_dashboard_outlined,
              title: l10n.settingsCareDashboard,
              onTap: () => _page(const CareDashboardScreen()),
            ),
          if (roles.isTherapist)
            PlainTile(
              icon: Icons.video_call_outlined,
              title: l10n.settingsMyTherapySessions,
              onTap: () => _open(TherapistSessionsScreen.route()),
            ),
        ]),
      );
    },
  );

  /// A heading and its cards, with the gap above that sets it apart from
  /// what came before.
  List<Widget> _section(String title, List<Widget> cards) => [
    const SizedBox(height: 28),
    SectionTitle(title),
    const SizedBox(height: Space.m),
    for (final (i, card) in cards.indexed) ...[
      if (i > 0) const SizedBox(height: 10),
      card,
    ],
  ];

  @override
  Widget build(BuildContext context) => PremiumBuilder(
    builder: (context, premium) => SkyPage(
      maxWidth: kWideMaxWidth,
      header: (banner) => _header(premium, banner: banner),
      // The first heading brings its own gap.
      padding: const EdgeInsets.fromLTRB(
        Space.page,
        0,
        Space.page,
        Space.xl,
      ),
      children: [
        // Side by side where there's room: how it's going on the left,
        // everything else on the right.
        TwoColumns(
          first: _progress(premium),
          second: [..._myThings(), ..._myPlan(), ..._support(), _careTeam()],
        ),
      ],
    ),
  );
}
