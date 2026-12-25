import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../adaptive/haptics.dart';
import '../adaptive/icons.dart';
import '../adaptive/message.dart';
import '../app_navigation.dart';
import '../billing/nudges.dart';
import '../billing/pricing_copy.dart';
import '../brand.dart';
import '../calendar_days.dart';
import '../courses/course_catalog.dart';
import '../courses/course_progress.dart';
import '../courses/course_screen.dart';
import '../discover/content_index.dart';
import '../discover/content_tags.dart';
import '../discover/content_widgets.dart';
import '../discover/goals.dart';
import '../discover/mood_trend.dart';
import '../discover/recommendations.dart';
import '../discover/recs_cohort.dart';
import '../discover/saved_store.dart';
import '../discover/taste_store.dart';
import '../discover/usage_store.dart';
import '../engagement/review_prompt.dart';
import '../engagement/engagement_service.dart';
import '../engagement/night_card.dart';
import '../health/health_card.dart';
import '../journal/journal_screen.dart';
import '../journal/new_entry.dart';
import '../meditation/meditations_screen.dart';
import '../onboarding/first_week_plan.dart';
import '../onboarding/plan_answers.dart';
import '../onboarding/recheck_card.dart';
import '../privacy/app_lock.dart';
import '../practice/feeling_store.dart';
import '../practice/practice_repository.dart';
import '../practice/practice_screen.dart';
import '../recovery/recovery_screen.dart';
import '../rhythm/rhythm.dart';
import '../rhythm/rhythm_card.dart';
import '../rhythm/rhythm_screen.dart';
import '../sounds/sounds_screen.dart';
import '../support/crisis_screen.dart';
import '../support/heavy_day_sheet.dart';
import '../therapy/session_format.dart';
import '../therapy/therapy_repository.dart';
import '../therapy/therapy_screen.dart';
import '../l10n/l10n.dart';
import 'home_ui.dart';
import 'mood_face.dart';
import 'mood_history_screen.dart';
import 'mood_insights_screen.dart';
import 'mood_repository.dart';
import 'mood_scale.dart';

enum _QuickAction { comingSoon, journal, sounds, meditate, recovery }

class _QuickItem {
  const _QuickItem(
    this.icon,
    this.accent,
    this.title,
    this.sub, {
    this.action = _QuickAction.comingSoon,
    this.kinds = const {},
  });

  final IconData icon;
  final Color accent;
  final String Function(AppLocalizations) title;
  final String Function(AppLocalizations) sub;
  final _QuickAction action;

  /// What opening content of these kinds counts towards, so the tiles
  /// people use most move to the front.
  final Set<ContentKind> kinds;
}

final _quickItems = [
  _QuickItem(
    Icons.self_improvement_rounded,
    Pillars.blue,
    (l) => l.homeQuickMeditate,
    (l) => l.homeQuickMeditateSub,
    action: _QuickAction.meditate,
    kinds: {ContentKind.meditation, ContentKind.breathing},
  ),
  _QuickItem(
    Icons.edit_note_rounded,
    Pillars.red,
    (l) => l.homeQuickJournal,
    (l) => l.homeQuickJournalSub,
    action: _QuickAction.journal,
    kinds: {ContentKind.prompt},
  ),
  _QuickItem(
    Icons.graphic_eq_rounded,
    Pillars.yellow,
    (l) => l.homeQuickSounds,
    (l) => l.homeQuickSoundsSub,
    action: _QuickAction.sounds,
    kinds: {ContentKind.sound},
  ),
  _QuickItem(
    Icons.healing_rounded,
    Pillars.black,
    (l) => l.homeQuickRecovery,
    (l) => l.homeQuickRecoverySub,
    action: _QuickAction.recovery,
    kinds: {ContentKind.recovery},
  ),
];

/// Home tab: greeting, a one-tap mood check-in that answers with
/// something to try, the week's moods, the week's sunrise, today's prompt,
/// suggestions for the time of day, practice so far, quick access ordered by use, and the
/// therapy banner (or the next booked session).
class HomeTab extends StatefulWidget {
  const HomeTab({
    super.key,
    this.practice,
    this.mood,
    this.therapyRequests,
    this.therapyPrice,
    this.recommendations,
    this.reselected,
  });

  /// Injectable so the practice strip can be driven with known sessions.
  final PracticeRepository? practice;

  /// Injectable so the check-in can be driven with known moods.
  final MoodRepository? mood;

  /// Injectable so the session banner can be tested without a backend.
  final Future<List<TherapyRequest>> Function()? therapyRequests;

  /// Injectable so the therapy banner's price can be set; never fails.
  final Future<TherapyPriceQuote> Function()? therapyPrice;

  /// Injectable so the suggestions can come from a fake Worker.
  final RecommendationsClient? recommendations;

  /// Fires when the Home tab is picked in the shell, coming back from
  /// another tab or tapped again, so what's shown can catch up.
  final Listenable? reselected;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> with RouteAware {
  late final _moodRepo = widget.mood ?? MoodRepository();
  late final _practiceRepo = widget.practice ?? PracticeRepository();

  /// Today's check-in, picked here or loaded, and the day it was for.
  int? _mood;
  DateTime? _moodDay;

  /// [_mood], as long as it's still the day it was for: a check-in from
  /// before midnight isn't today's.
  int? get _todaysMood {
    final day = _moodDay;
    if (day == null || !DateUtils.isSameDay(day, clock.now())) return null;
    return _mood;
  }

  PracticeSummary? _practice;
  late final _rhythmRepo = RhythmRepository(practice: _practiceRepo);

  /// The week's sunrise; null until loaded.
  Rhythm? _rhythm;

  /// Check-ins from the last seven days; null until loaded.
  List<MoodEntry>? _week;
  TherapyRequest? _session;

  /// What a session costs them, by their country; null until loaded.
  TherapyPriceQuote? _therapyPrice;

  /// The most recent finished session with a note from the therapist,
  /// within the last fortnight.
  TherapyRequest? _lastSession;

  /// How much each kind of practice has helped, from the post-session
  /// answers; suggestions lean towards what works.
  Map<ContentKind, double> _kindBoost = const {};

  /// The Worker's suggestions for the time-of-day strip. Null until they
  /// arrive, or when the app is built without one: then Home orders them
  /// itself.
  List<Recommendation>? _suggested;

  /// Bumped for every suggestions request, and by a check-in, so an answer
  /// that arrives after a newer request (one asked before an awful check-in,
  /// say) is dropped instead of replacing the newer list.
  int _suggestionsGen = 0;
  List<_QuickItem> _quick = _quickItems;

  /// Bumped by every mood pick, so only a failed save of the latest pick
  /// rolls Home back.
  int _moodGen = 0;

  /// Mood saves still on their way, and what Home showed as last saved
  /// (before them, or after the latest one that went through): a failed
  /// save rolls back to that, never to another pick still unsaved.
  int _moodSaving = 0;
  (int?, DateTime?, List<MoodEntry>?, Rhythm?)? _moodConfirmed;

  /// A week (then a month) on from the last check-in answer: Home asks
  /// "How are things now?" so the plan can follow.
  bool _recheck = false;

  /// Timed practices started and not finished lately, by item id: they go
  /// further back in Home's own order.
  Map<String, int> _abandoned = const {};

  /// When Home last fetched what it shows. Home stays alive under the
  /// screens opened from it and behind the other tabs, so it fetches again
  /// when it's back in view; this keeps that from happening over and over.
  DateTime? _loadedAt;

  /// How long a load counts as fresh when coming back to Home.
  static const _fresh = Duration(seconds: 30);

  late final AppLifecycleListener _lifecycle;
  ModalRoute<dynamic>? _route;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    widget.reselected?.addListener(_refresh);
    // "Not for me" and close-out answers change what's suggested.
    TasteStore.instance.addListener(_tasteChanged);
    _load();
    (widget.therapyPrice ??
            () async => loadTherapyPriceQuote(TherapyRepository()))()
        .then((quote) {
          if (mounted) setState(() => _therapyPrice = quote);
        })
        .catchError((_) {
          if (mounted) {
            setState(() => _therapyPrice = TherapyPriceQuote.fallback);
          }
        });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != _route) {
      appRouteObserver.unsubscribe(this);
      _route = route;
      if (route is PageRoute) appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didUpdateWidget(HomeTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reselected != widget.reselected) {
      oldWidget.reselected?.removeListener(_refresh);
      widget.reselected?.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    appRouteObserver.unsubscribe(this);
    widget.reselected?.removeListener(_refresh);
    TasteStore.instance.removeListener(_tasteChanged);
    _lifecycle.dispose();
    super.dispose();
  }

  /// Back from a screen opened on top of Home, where a practice may have
  /// been finished or a session booked: always worth a fresh look.
  @override
  void didPopNext() => _load();

  /// Back from the background, or the Home tab picked: fetched again
  /// unless that was moments ago, and always on a new day, so yesterday's
  /// check-in doesn't stay lit.
  void _refresh() {
    final last = _loadedAt;
    final now = clock.now();
    if (last != null &&
        DateUtils.isSameDay(last, now) &&
        now.difference(last) < _fresh) {
      return;
    }
    _load();
  }

  /// Everything on Home that can change while it's out of view. Each part
  /// fails on its own and keeps what it showed before.
  void _load() {
    final asked = clock.now();
    _loadedAt = asked;
    // A check-in from before midnight goes dark at once, not when the
    // server has answered.
    if (_moodDay != null && _todaysMood == null) {
      setState(() {
        _mood = null;
        _moodDay = null;
      });
    }
    recheckDueNow(now: asked).then((due) {
      if (mounted && due != _recheck) setState(() => _recheck = due);
    });
    UsageStore.instance.abandoned(now: asked).then((ids) {
      if (mounted) setState(() => _abandoned = ids);
    });
    // Re-light today's mood if one was already saved.
    _moodRepo
        .fetchTodayMoodIndex()
        .then((index) {
          if (mounted && index != null) {
            setState(() {
              _mood = index;
              _moodDay = asked;
            });
          }
        })
        .catchError((_) {});
    _moodRepo
        .fetchHistory(days: 7)
        .then((entries) {
          if (!mounted) return;
          setState(() {
            _week = entries;
            // A pick still on its way to the server stays in the strip.
            if (_todaysMood case final mood?) _week = _withToday(mood);
          });
        })
        .catchError((_) {
          // The strip just stays hidden.
        });
    _practiceRepo
        .fetchSummary()
        .then((summary) {
          if (mounted) setState(() => _practice = summary);
        })
        .catchError((_) {
          // The strip just stays hidden; it's not worth an error here.
        });
    _loadRhythm();
    (widget.therapyRequests ?? () => TherapyRepository().fetchRequests())()
        .then((requests) {
          if (mounted) {
            final now = DateTime.now();
            setState(() {
              _session = _upcoming(requests, now);
              _lastSession = _recentSummary(requests, now);
            });
          }
        })
        .catchError((_) {
          // No session to show; the plain banner stays.
        });
    unawaited(_orderQuickAccess());
    unawaited(_loadSuggestions());
    FeelingStore.instance.recent().then((records) {
      if (mounted) {
        setState(
          () => _kindBoost = kindBoostFrom(FeelingStore.helpByKind(records)),
        );
      }
    });
  }

  /// The Worker's reasons in the app's language, by item id. A reason
  /// that only repeats the strip's heading ("For tonight") or says nothing
  /// ("Something to try") is left out.
  Map<String, String> _reasons(AppLocalizations l10n) => {
    for (final r in _suggested ?? const <Recommendation>[])
      if (r.reasonKey != 'dayPart' && r.reasonKey != 'fallback')
        r.id: ?r.reasonText(l10n),
  };

  void _tasteChanged() {
    if (mounted) setState(() {});
  }

  RecommendationsClient get _recommendations =>
      widget.recommendations ?? RecommendationsClient.instance;

  Future<void> _loadSuggestions() async {
    final client = _recommendations;
    if (!client.enabled) return;
    final gen = ++_suggestionsGen;
    try {
      final picks = await client.fetch(
        await RecommendationRequest.current(moods: _week),
      );
      if (gen != _suggestionsGen) return;
      if (mounted && picks != null) setState(() => _suggested = picks);
    } catch (e) {
      debugPrint('Suggestions stay on-device: $e');
    }
  }

  void _loadRhythm() {
    _rhythmRepo
        .fetch()
        .then((rhythm) {
          if (mounted) setState(() => _rhythm = rhythm);
        })
        .catchError((_) {
          // The card just stays hidden.
        });
  }

  Future<void> _openRhythm(Rhythm rhythm) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => RhythmScreen(rhythm: rhythm)));
    // The goal may have changed there.
    final goal = await RhythmGoal.read();
    if (mounted) setState(() => _rhythm = _rhythm?.withGoal(goal));
  }

  /// Puts the tiles people actually open first. A stable sort, so with no
  /// history (or a tie) the designed order stands.
  Future<void> _orderQuickAccess() async {
    final counts = await UsageStore.instance.openCounts();
    if (counts.isEmpty || !mounted) return;
    int uses(_QuickItem item) =>
        item.kinds.fold(0, (sum, k) => sum + (counts[k.name] ?? 0));
    final ordered = [..._quickItems]
      ..sort((a, b) {
        final byUse = uses(b).compareTo(uses(a));
        return byUse != 0
            ? byUse
            : _quickItems.indexOf(a).compareTo(_quickItems.indexOf(b));
      });
    setState(() => _quick = ordered);
  }

  /// The booked session still to come (or open now), else a paid request
  /// the care team is still matching.
  static TherapyRequest? _upcoming(
    List<TherapyRequest> requests,
    DateTime now,
  ) {
    final booked = [
      for (final r in requests)
        if (r.isConfirmed &&
            r.scheduledAt != null &&
            r.joinStateAt(now) != JoinState.over)
          r,
    ]..sort((a, b) => a.scheduledAt!.compareTo(b.scheduledAt!));
    if (booked.isNotEmpty) return booked.first;
    for (final r in requests) {
      if (r.isPending) return r;
    }
    return null;
  }

  static TherapyRequest? _recentSummary(
    List<TherapyRequest> requests,
    DateTime now,
  ) {
    TherapyRequest? best;
    for (final r in requests) {
      final at = r.completedAt;
      final note = r.clientSummary?.trim() ?? '';
      if (!r.isCompleted || at == null || note.isEmpty) continue;
      if (now.difference(at) > const Duration(days: 14)) continue;
      if (best == null || at.isAfter(best.completedAt!)) best = r;
    }
    return best;
  }

  Future<void> _selectMood(int index) async {
    Haptics.selection();
    final firstTime = _todaysMood == null;
    final gen = ++_moodGen;
    if (_moodSaving == 0) _moodConfirmed = (_mood, _moodDay, _week, _rhythm);
    _moodSaving++;
    // Whatever was asked for before this check-in is out of date now.
    _suggestionsGen++;
    setState(() {
      _mood = index;
      _moodDay = clock.now();
      _week = _withToday(index);
      // A check-in counts: today's sun lights as it's made.
      _rhythm = _rhythm?.withToday();
      // After an awful or low check-in, the Worker's list from before it
      // may hold deep work: Home's own gentle order shows until the new
      // answer is in.
      if (index <= 1) _suggested = null;
    });
    // An "Awful" day is the one moment the app knows someone is
    // struggling. Offer the door straight away — before the save, which
    // may be slow or fail offline — without forcing them through it.
    if (index == 0) unawaited(showHeavyDaySheet(context));
    // A hard check-in changes what's suggested; ask again with it.
    final suggestions = _recommendations;
    if (suggestions.enabled) {
      unawaited(suggestions.noteMood(index).then((_) => _loadSuggestions()));
    }
    // An outcome the recommendations holdout is compared on.
    countOutcome('mood.checkin', {'mood': '$index'});
    final after = (_mood, _moodDay, _week, _rhythm);
    try {
      try {
        await _moodRepo.saveMood(index);
      } finally {
        _moodSaving--;
      }
      _moodConfirmed = after;
      unawaited(EngagementService.instance.noteActivity());
      // A hard day keeps the rating question away for a while; a good one
      // counts towards it.
      if (index <= 1) {
        unawaited(ReviewPrompt.instance.noteHardMoment());
      } else if (index >= 3) {
        unawaited(ReviewPrompt.instance.goodMoment(GoodMoment.goodCheckIn));
      }
      if (!mounted) return;
      if (index != 0 && firstTime) {
        showAppMessage(context, context.l10n.homeThanksForCheckingIn);
        unawaited(_nudgeAfterCheckins());
      }
    } catch (e) {
      if (!mounted) return;
      // Not saved, so it mustn't look saved: back to what was last saved
      // — unless another pick has been made since (its own save decides).
      final saved = _moodConfirmed;
      if (gen == _moodGen && saved != null) {
        setState(() {
          _mood = saved.$1;
          _moodDay = saved.$2;
          _week = saved.$3;
          _rhythm = saved.$4;
        });
      }
      showAppMessage(context, errorMessage(
              e,
              context.l10n.homeMoodSaveFailed,
            ));
    }
  }

  /// The week strip with today's pick in it, before the save comes back.
  List<MoodEntry>? _withToday(int index) {
    final week = _week;
    if (week == null) return null;
    final now = clock.now();
    final today = DateTime(now.year, now.month, now.day);
    return [
      MoodEntry(date: today, index: index),
      for (final e in week)
        if (!DateUtils.isSameDay(e.date, today)) e,
    ];
  }

  /// The third check-in is the first sign of a habit — the one moment an
  /// offer to keep the record is about something they're already doing.
  /// Once per account, free users only.
  Future<void> _nudgeAfterCheckins() async {
    if (isPremiumUser()) return;
    try {
      final history = await _moodRepo.fetchHistory(days: 30);
      if (history.length < 3 || !mounted) return;
      if (!await Nudges.claim('mood3') || !mounted) return;
      showUpgradeSheet(
        context,
        source: 'nudge:mood3',
        title: context.l10n.homeNudgeCheckinsTitle,
        message: context.l10n.homeNudgeCheckinsMessage(introOffer),
      );
    } catch (e) {
      debugPrint('Check-in nudge skipped: $e');
    }
  }

  /// Open on every plan: free shows the last 30 days (see
  /// MoodHistoryScreen).
  void _openMoodHistory() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const MoodHistoryScreen()));
  }

  String get _greeting {
    final hour = DateTime.now().hour;
    final l10n = context.l10n;
    if (hour < 12) return l10n.homeGreetingMorning;
    if (hour < 18) return l10n.homeGreetingAfternoon;
    return l10n.homeGreetingEvening;
  }

  /// What the app remembers about you. Hidden until there is something to
  /// show, so a first-time user isn't greeted by a row of zeroes.
  Widget _practiceCard() {
    final c = context.brand;
    final summary = _practice;
    if (summary == null || summary.isEmpty) return const SizedBox.shrink();
    final last = summary.last!;
    final resume = contentForPractice(last);
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Material(
        color: c.tint(Pillars.blue, 0.06),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const PracticeScreen())),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        // The day-by-day count lives in the rhythm card,
                        // which doesn't break on a rest day.
                        context.l10n.homeYourPractice,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                    ),
                    Icon(
                      SysIcons.forward,
                      size: 14,
                      color: c.blue,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  context.l10n.homePracticeSummary(
                    summary.minutesThisWeek.round(),
                    summary.sessions,
                  ),
                  style: TextStyle(fontSize: 12.5, color: c.textMuted),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: c.chip,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        last.kind.icon,
                        size: 17,
                        color: c.accent(last.kind.color),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        context.l10n.homeLastTime(last.title),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: c.ink),
                      ),
                    ),
                    // One tap back into it, rather than finding it again.
                    if (resume != null)
                      TextButton.icon(
                        onPressed: () => openContent(
                          context,
                          resume,
                          source: 'home:continue',
                        ),
                        icon: Icon(SysIcons.play, size: 18),
                        label: Text(context.l10n.commonContinue),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// One suggestion for the mood just picked, and a way to see the rest.
  Widget _moodSuggestion(int index) {
    final c = context.brand;
    final needs = Need.forMood(index);
    final hard = index <= 1;
    List<ContentItem> pick({List<ContentItem>? from}) => recommend(
      needs: needs,
      from: from,
      // After an awful or low check-in, something gentle, not deep work.
      exclude: hard ? deepContent : const {},
      count: 1,
      now: DateTime.now(),
      premium: isPremiumUser(),
      goals: personaliseSuggestions() ? userGoals() : const {},
      kindBoost: personaliseSuggestions() ? _kindBoost : const {},
      abandoned: personaliseSuggestions() ? _abandoned : const {},
    );
    // And something to do rather than a background loop: a low day was
    // answered with "Deep focus", which is for concentrating. A sound only
    // if nothing else fits.
    var picks = hard
        ? pick(from: [
            for (final item in contentIndex)
              if (item.kind != ContentKind.sound) item,
          ])
        : pick();
    if (picks.isEmpty && hard) picks = pick();
    if (picks.isEmpty) return const SizedBox.shrink();
    final need = needs.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 14),
        Text(
          switch (index) {
            0 || 1 => context.l10n.homeSuggestionLow,
            2 => context.l10n.homeSuggestionOkay,
            _ => context.l10n.homeSuggestionGood,
          },
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: c.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        ContentRow(item: picks.first, source: 'home:mood', suggested: true),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            NotForMeButton(item: picks.first, source: 'home:mood'),
            Flexible(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  ContentListScreen.route(ContentListScreen.forNeed(need)),
                ),
                child: Text(
                  context.l10n.homeMoreForNeed(
                    context.l10n.midSentence(need.label(context.l10n)),
                  ),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// The last seven days as small faces, today on the right. Shown once
  /// there's at least one check-in to put in it. Behind the journal and
  /// mood lock, when that's on: then only a line saying it's locked.
  Widget _weekStrip() => ListenableBuilder(
    listenable: AppLock.instance,
    builder: (context, _) =>
        AppLock.instance.locked ? _lockedWeekStrip() : _openWeekStrip(),
  );

  Widget _lockedWeekStrip() {
    final c = context.brand;
    final week = _week;
    if (week == null || week.isEmpty) return const SizedBox.shrink();
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: _openMoodHistory,
      child: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Divider(color: c.border, height: 1),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.lock_outline_rounded, size: 16, color: c.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.l10n.lockWeekLocked,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.textMuted,
                    ),
                  ),
                ),
                Icon(SysIcons.chevronRight, size: 18, color: c.blue),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _openWeekStrip() {
    final c = context.brand;
    final week = _week;
    if (week == null || week.isEmpty) return const SizedBox.shrink();
    final now = clock.now();
    final today = DateTime(now.year, now.month, now.day);
    final letters = context.l10n.rhythmWeekdayLetters.split(' ');
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: _openMoodHistory,
      child: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Divider(color: c.border, height: 1),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.homeYourWeek,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.textMuted,
                    ),
                  ),
                ),
                Text(
                  context.l10n.homeHistory,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: c.blue,
                  ),
                ),
                Icon(SysIcons.chevronRight, size: 18, color: c.blue),
              ],
            ),
            const SizedBox(height: 10),
            Row(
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
                              width: 24,
                              height: 24,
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
                                      size: 24,
                                    ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              letters[day.weekday - 1],
                              style: TextStyle(
                                fontSize: 10.5,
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
          ],
        ),
      ),
    );
  }

  Widget _moodCard() {
    final c = context.brand;
    // Five faces have to fit the width, whatever the phone: work out the
    // per-face budget and cap it at the size the design wants.
    final width = MediaQuery.sizeOf(context).width;
    final faceSize = ((width - 56 - 36) / 5).clamp(30.0, 48.0);
    final mood = _todaysMood;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border, width: 1.2),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.homeHowAreYouFeeling,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final (i, level) in moodLevels.indexed)
                // Expanded, because five fixed-width faces run off a
                // 320px screen — and wider ones once system text is
                // scaled up.
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _selectMood(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 1,
                        vertical: 4,
                      ),
                      child: Column(
                        children: [
                          // All five in colour until one is picked; then
                          // the others step back and the pick grows.
                          AnimatedScale(
                            scale: mood == i ? 1.14 : 1.0,
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutBack,
                            child: MoodFace(
                              level: level,
                              size: faceSize,
                              dimmed: mood != null && mood != i,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            level.name(context.l10n),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: mood == i
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              color: mood == i
                                  ? c.accent(level.color)
                                  : c.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: mood == null
                ? const SizedBox(width: double.infinity)
                : _moodSuggestion(mood),
          ),
          _weekStrip(),
        ],
      ),
    );
  }

  /// Today's prompt or short read: changes at midnight, so there's always
  /// something new to open.
  Widget _todayCard(ContentItem item) {
    final c = context.brand;
    final locked = item.premium && !isPremiumUser();
    return Material(
      color: c.tint(item.accent, 0.07),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => openContent(context, item, source: 'home:today'),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.kind == ContentKind.prompt
                          ? context.l10n.homeTodaysPrompt
                          : context.l10n.homeTodaysRead,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                        color: c.accent(item.accent),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: c.ink,
                              height: 1.25,
                            ),
                          ),
                        ),
                        if (locked) ...[
                          const SizedBox(width: 8),
                          const PremiumChip(),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.blurb,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: c.textMuted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: c.chip,
                  shape: BoxShape.circle,
                ),
                child: Icon(item.icon, size: 22, color: c.accent(item.accent)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickCard(_QuickItem item) {
    final c = context.brand;
    return Material(
      color: c.tint(item.accent, 0.07),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          if (item.kinds.isNotEmpty) {
            unawaited(UsageStore.instance.recordOpen(item.kinds.first));
          }
          switch (item.action) {
            case _QuickAction.journal:
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const JournalScreen()));
            case _QuickAction.sounds:
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const SoundsScreen()));
            case _QuickAction.meditate:
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const MeditationsScreen()),
              );
            case _QuickAction.recovery:
              Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const RecoveryScreen()));
            case _QuickAction.comingSoon:
              showComingSoon(context, item.title(context.l10n));
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: c.chip,
                  shape: BoxShape.circle,
                ),
                child: Icon(item.icon, size: 20, color: c.accent(item.accent)),
              ),
              const Spacer(),
              Text(
                item.title(context.l10n),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                item.sub(context.l10n),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: c.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Help, one tap away, on the screen people open first. [prominent]
  /// while their check-in says it's a hard time: a tinted button rather
  /// than a link, so it can't be missed.
  Widget _crisisLink({bool prominent = false}) {
    final c = context.brand;
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: c.accent(Pillars.red),
          backgroundColor: prominent ? c.tint(Pillars.red, 0.10) : null,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.symmetric(horizontal: prominent ? 14 : 8),
        ),
        onPressed: () {
          Sentry.metrics.count(
            'crisis.opened',
            1,
            attributes: {'source': SentryAttribute.string('home')},
          );
          Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const CrisisScreen()));
        },
        icon: const Icon(Icons.health_and_safety_outlined, size: 18),
        label: Text(
          context.l10n.homeNeedHelpNow,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  /// What they've hearted, newest first. Hidden until there's something.
  Widget _savedStrip() => ValueListenableBuilder<Set<String>>(
    valueListenable: SavedStore.instance,
    builder: (context, _, _) {
      final items = SavedStore.instance.items;
      if (items.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: context.l10n.homeSaved),
          const SizedBox(height: 12),
          ContentStrip(items: items, source: 'home:saved'),
          const SizedBox(height: 28),
        ],
      );
    },
  );

  /// A way into the insights: an invitation for Premium members, a locked
  /// teaser for everyone else.
  Widget _insightsTeaser(bool premium) {
    final c = context.brand;
    final week = _week;
    // Not worth showing before there's a check-in to talk about.
    if (week == null || week.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Material(
        color: c.tint(Pillars.yellow, 0.08),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => openMoodInsights(context, source: 'home:insights'),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: c.chip,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.insights_rounded,
                    size: 22,
                    color: c.accent(Pillars.yellow),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              context.l10n.homeYourInsights,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: c.ink,
                              ),
                            ),
                          ),
                          if (!premium) ...[
                            const SizedBox(width: 8),
                            const PremiumChip(),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        context.l10n.homeInsightsSub,
                        style: TextStyle(fontSize: 13, color: c.textMuted),
                      ),
                    ],
                  ),
                ),
                Icon(
                  SysIcons.forward,
                  size: 14,
                  color: c.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// A suggestion that fits what the session was about.
  static Set<Need> _needsForTopic(String topic) => switch (topic) {
    'Anxiety & stress' => const {Need.anxious, Need.stressed},
    'Low mood' || 'Grief & loss' => const {Need.low},
    'Addiction & recovery' => const {Need.urges},
    _ => const {Need.reflect},
  };

  /// Before a booked session, a prompt to gather thoughts; after one, the
  /// therapist's note and something to practise until next time.
  List<Widget> _therapyNotes() {
    final c = context.brand;
    final upcoming = _session;
    final last = _lastSession;
    final cards = <Widget>[];
    if (upcoming != null && upcoming.isConfirmed) {
      cards.add(
        Material(
          color: c.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: c.border, width: 1.2),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => openNewJournalEntry(
              context,
              title: context.l10n.homeBeforeSessionJournalTitle,
              content: context.l10n.homeBeforeSessionJournalSeed,
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.edit_note_rounded, size: 24, color: c.blue),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.homeBeforeSessionTitle,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: c.ink,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          context.l10n.homeBeforeSessionSub,
                          style: TextStyle(
                            fontSize: 13,
                            color: c.textMuted,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (last != null) {
      final practise = recommend(
        needs: _needsForTopic(last.topic),
        count: 1,
        now: DateTime.now(),
        premium: isPremiumUser(),
        kindBoost: _kindBoost,
      );
      if (cards.isNotEmpty) cards.add(const SizedBox(height: 12));
      cards.add(
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.tint(Pillars.blue, 0.06),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.homeFromLastSession,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                  color: c.blue,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                last.clientSummary!.trim(),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13.5, color: c.ink, height: 1.5),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () =>
                      Navigator.of(context).push(TherapyScreen.route()),
                  child: Text(context.l10n.homeReadItAll),
                ),
              ),
              if (practise.isNotEmpty) ...[
                Text(
                  context.l10n.homePractiseUntilNext,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.textMuted,
                  ),
                ),
                const SizedBox(height: 8),
                ContentRow(
                  item: practise.first,
                  source: 'home:after_session',
                  suggested: true,
                ),
              ],
            ],
          ),
        ),
      );
    }
    if (cards.isNotEmpty) cards.add(const SizedBox(height: 12));
    return cards;
  }

  /// "Today, 17:00", "Tomorrow, 9:30", else "Thu 30 Oct, 17:00".
  static String _when(DateTime at, DateTime now) {
    return switch (calendarDaysBetween(now, at)) {
      0 => currentL10n().homeToday(formatTime(at)),
      1 => currentL10n().homeTomorrow(formatTime(at)),
      _ => formatDateTime(at),
    };
  }

  /// The therapy banner: the next booked session when there is one, a
  /// request being matched, or the invitation to book.
  Widget _therapyBanner() {
    final c = context.brand;
    final session = _session;
    final now = DateTime.now();
    final open = session != null && session.joinStateAt(now) == JoinState.open;
    final l10n = context.l10n;
    // The price line waits for the price for their country rather than
    // showing one price and then another.
    final (title, sub, waiting) = switch (session) {
      final s? when s.isConfirmed && s.scheduledAt != null => (
        l10n.homeYourSession(_when(s.scheduledAt!, now)),
        open ? l10n.homeSessionOpen : l10n.homeSessionDetails,
        false,
      ),
      final s? when s.isPending => (
        l10n.homeFindingTherapist,
        l10n.homeFindingTherapistSub,
        false,
      ),
      _ => (
        l10n.homeTalkToTherapist,
        l10n.homeTalkToTherapistSub(
            (_therapyPrice ?? TherapyPriceQuote.fallback).priceLabel),
        _therapyPrice == null,
      ),
    };
    return Material(
      color: open ? c.tint(Pillars.red, 0.10) : c.tint(Pillars.blue, 0.06),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(TherapyScreen.route()),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: c.chip,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  session?.isConfirmed == true
                      ? Icons.videocam_rounded
                      : Icons.favorite_rounded,
                  size: 22,
                  color: c.red,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    AnimatedOpacity(
                      opacity: waiting ? 0 : 1,
                      duration: const Duration(milliseconds: 200),
                      child: Text(
                        sub,
                        style: TextStyle(fontSize: 13, color: c.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                SysIcons.forward,
                size: 15,
                color: c.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The time-of-day strip in Home's own order: things that fit the time
  /// they said they have first, then (when that's too few) the rest.
  List<ContentItem> _forNow(
    PlanAnswers answers, {
    required DayPart dayPart,
    required DateTime now,
    required bool premium,
    required Set<String> exclude,
    required Set<Need> goals,
    required bool personalise,
  }) {
    final taste = TasteStore.instance.current;
    List<ContentItem> pick(List<ContentItem>? from, Set<String> skip, int n) =>
        recommend(
          dayPart: dayPart,
          count: n,
          now: now,
          premium: premium,
          exclude: skip,
          goals: personalise ? goals : const {},
          from: from,
          // The holdout keeps only what they turned down.
          taste: personalise
              ? taste
              : Taste(
                  dismissed: taste.dismissed,
                  dismissedKinds: taste.dismissedKinds,
                ),
          kindBoost: personalise
              ? {
                  ..._kindBoost,
                  for (final e in answerBoost(answers).entries)
                    e.key: (_kindBoost[e.key] ?? 0) + e.value,
                }
              : const {},
          abandoned: personalise ? _abandoned : const {},
        );
    final budget = personalise ? answers.time : null;
    if (budget == null) return pick(null, exclude, 5);
    final fitting = pick(contentIndex.where(budget.fits).toList(), exclude, 5);
    if (fitting.length >= 5) return fitting;
    return [
      ...fitting,
      ...pick(null, {...exclude, for (final i in fitting) i.id}, 5 - fitting.length),
    ];
  }

  @override
  Widget build(BuildContext context) =>
      PremiumBuilder(builder: (context, premium) => _page(context, premium));

  Widget _page(BuildContext context, bool premium) {
    final c = context.brand;
    final now = clock.now();
    final today = dailyPick(now: now, premium: premium);
    final dayPart = DayPart.of(now);
    final goals = userGoals();
    final answers = PlanAnswers.current();
    final personalise = personaliseSuggestions();
    final trend = _week == null ? null : moodTrend(_week!, now);
    final night = dayPart == DayPart.night;
    // After an awful or low check-in, or while their latest onboarding
    // answer says it's a hard time, nothing deep in the strip, whoever
    // ordered it — the same rule as the check-in's own suggestion. And not
    // what they turned down here, which the server doesn't know about.
    final hard =
        (_todaysMood ?? 2) <= 1 ||
        answers.hardTime ||
        answers.experience == Experience.newcomer ||
        (trend?.gentle ?? false);
    final exclude = {
      ?today?.id,
      if (hard) ...deepContent,
      ...TasteStore.instance.current.dismissed,
    };
    final fromWorker = itemsForRecommendations(
      _suggested,
      exclude: exclude,
    );
    final forNow =
        fromWorker ??
        _forNow(
          answers,
          dayPart: dayPart,
          now: now,
          premium: premium,
          exclude: exclude,
          goals: goals,
          personalise: personalise,
        );
    // The course they're in, else the one that fits their goals if they
    // haven't started it.
    final active = CourseStore.instance.active;
    // Not one the plan ruled out: too long for their day, or with deep work
    // in it while they're new or having a hard time.
    final forGoals = personalise ? courseForGoals(goals) : null;
    final suggested =
        forGoals != null && courseFits(forGoals, answers, contentIndex)
        ? forGoals
        : null;
    final course =
        active ??
        (suggested != null && !CourseStore.instance.of(suggested).underway
            ? suggested
            : null);
    // Where there's room for two columns (an iPad, an open iPhone Duo),
    // how you're doing on the left and what to do next on the right.
    // Narrower, one column in the phone order.
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth - 56 >= 2 * 380 + 28;
        final header = <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _greeting,
                      style: TextStyle(fontSize: 14, color: c.textMuted),
                    ),
                    Text(
                      firstNameOf(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
              Image.asset(c.pillarsAsset, height: 44),
            ],
          ),
          const SizedBox(height: 12),
          const PillarStripe(),
          _crisisLink(prominent: answers.hardTime),
        ];
        final mood = <Widget>[
          if (_recheck) ...[
            const SizedBox(height: 12),
            RecheckCard(
              onDone: () {
                setState(() => _recheck = false);
                _load();
              },
            ),
          ],
          // A hard time: people first, before any practice.
          if (answers.hardTime) ...[
            const SizedBox(height: 12),
            _therapyBanner(),
          ],
          const SizedBox(height: 12),
          _moodCard(),
          if (_rhythm case final rhythm?) ...[
            const SizedBox(height: 16),
            RhythmCard(rhythm: rhythm, onTap: () => _openRhythm(rhythm)),
          ],
        ];
        final todayBlock = <Widget>[
          const SizedBox(height: 20),
          // In the middle of the night, one quiet thing instead of the
          // day's data and reading.
          if (night)
            NightCard(now: now, premium: premium)
          else ...[
            const HealthCard(),
            if (today != null) _todayCard(today),
          ],
          if (course != null) ...[
            const SizedBox(height: 12),
            CourseCard(course: course, suggested: active == null),
          ],
        ];
        final forNowStrip = <Widget>[
          const SizedBox(height: 28),
          if (forNow.isNotEmpty) ...[
            SectionHeader(title: dayPart.heading(context.l10n)),
            const SizedBox(height: 12),
            ContentStrip(
              items: forNow,
              source: 'home:${dayPart.name}',
              suggested: true,
              // Only the Worker says why; the on-device order doesn't.
              reasons: fromWorker == null ? const {} : _reasons(context.l10n),
            ),
            const SizedBox(height: 28),
          ],
        ];
        final progress = <Widget>[
          _practiceCard(),
          _insightsTeaser(premium),
        ];
        final quickAccess = <Widget>[
          SectionHeader(title: context.l10n.homeQuickAccess),
          const SizedBox(height: 12),
          // A fixed aspect ratio ties tile height to screen width, so the
          // contents overflowed on narrow phones and clipped at larger text
          // sizes. An absolute extent that tracks the text scale doesn't.
          GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: 80 + 38 * MediaQuery.textScalerOf(context).scale(1),
            ),
            children: [for (final item in _quick) _quickCard(item)],
          ),
          const SizedBox(height: 24),
        ];
        final therapy = <Widget>[
          ..._therapyNotes(),
          if (!answers.hardTime) _therapyBanner(),
        ];
        return ListView(
          // The bottom padding is the iPhone tab bar's height (zero on
          // Android, where the bar isn't drawn over the page).
          padding: EdgeInsets.fromLTRB(
            28,
            24,
            28,
            28 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            ...header,
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [...mood, ...todayBlock, ...progress],
                    ),
                  ),
                  const SizedBox(width: 28),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      // The strip's own top gap dropped, to line up with
                      // the mood card opposite.
                      children: [
                        const SizedBox(height: 12),
                        ...forNowStrip.skip(1),
                        _savedStrip(),
                        ...quickAccess,
                        ...therapy,
                      ],
                    ),
                  ),
                ],
              )
            else ...[
              ...mood,
              ...todayBlock,
              ...forNowStrip,
              _savedStrip(),
              ...progress,
              ...quickAccess,
              ...therapy,
            ],
          ],
        );
      },
    );
  }
}
