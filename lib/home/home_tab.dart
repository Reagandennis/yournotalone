import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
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
import '../design/components.dart';
import '../design/content_look.dart';
import '../design/pillar_figure.dart';
import '../design/tokens.dart';
import '../discover/content_index.dart';
import '../discover/content_tags.dart';
import '../discover/content_widgets.dart';
import '../discover/goals.dart';
import '../discover/mood_trend.dart';
import '../discover/recommendations.dart';
import '../discover/recs_cohort.dart';
import '../discover/taste_store.dart';
import '../discover/usage_store.dart';
import '../engagement/review_prompt.dart';
import '../engagement/engagement_service.dart';
import '../engagement/night_card.dart';
import '../journal/new_entry.dart';
import '../onboarding/first_week_plan.dart';
import '../onboarding/plan_answers.dart';
import '../onboarding/recheck_card.dart';
import '../practice/feeling_store.dart';
import '../practice/practice_repository.dart';
import '../rhythm/rhythm.dart';
import '../rhythm/rhythm_screen.dart';
import '../support/crisis_screen.dart';
import '../support/heavy_day_sheet.dart';
import '../therapy/session_format.dart';
import '../therapy/therapy_repository.dart';
import '../therapy/therapy_screen.dart';
import '../l10n/l10n.dart';
import 'home_shell.dart';
import 'home_ui.dart';
import 'keep_going_card.dart';
import 'mood_face.dart';
import 'mood_repository.dart';
import 'mood_scale.dart';

/// The hour Today goes by in a debug build made with
/// `--dart-define=TODAY_HOUR=10`: for looking at the day's layout late at
/// night, or the night's by day. Release builds never read it.
const _pinnedHour = int.fromEnvironment('TODAY_HOUR', defaultValue: -1);

/// Now, as far as what Today shows goes.
DateTime _todayNow() {
  final now = clock.now();
  if (!kDebugMode || _pinnedHour < 0 || _pinnedHour > 23) return now;
  return DateTime(now.year, now.month, now.day, _pinnedHour, now.minute);
}

/// The Today tab, and nothing else on it: the greeting with the way to
/// help in its corner, the check-in, one practice for the day with two
/// alternatives, the week's rhythm and the course in progress, and a
/// therapy session when one is coming up.
///
/// Late at night one quiet card replaces the practice and the progress.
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

  /// Injectable so the week's rhythm can be driven with known sessions.
  final PracticeRepository? practice;

  /// Injectable so the check-in can be driven with known moods.
  final MoodRepository? mood;

  /// Injectable so the session banner can be tested without a backend.
  final Future<List<TherapyRequest>> Function()? therapyRequests;

  /// Injectable so the therapy banner's price can be set; never fails.
  final Future<TherapyPriceQuote> Function()? therapyPrice;

  /// Injectable so the suggestions can come from a fake Worker.
  final RecommendationsClient? recommendations;

  /// Fires when the Today tab is picked in the shell, coming back from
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

  /// The faces are out again although today's check-in is made: "Change"
  /// was tapped on the folded line.
  bool _editingMood = false;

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
      // Answered: the card folds back to its one line.
      _editingMood = false;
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
      showAppMessage(context, errorMessage(e, context.l10n.homeMoodSaveFailed));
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

  String get _greeting {
    final hour = _todayNow().hour;
    final l10n = context.l10n;
    // The small hours still belong to the evening before.
    if (hour >= 5 && hour < 12) return l10n.homeGreetingMorning;
    if (hour >= 12 && hour < 18) return l10n.homeGreetingAfternoon;
    return l10n.homeGreetingEvening;
  }

  /// "Saturday 26 December": the day in full, in the app's language. In
  /// English, month first for a phone set to the United States.
  String _dateLine(DateTime now) {
    final name = context.l10n.localeName;
    if (name != 'en') {
      try {
        // "zh_Hans" has no date names of its own; its language ("zh") has.
        final locale = Intl.verifiedLocale(
          name,
          DateFormat.localeExists,
          onFailure: (_) => null,
        );
        if (locale != null) return DateFormat.MMMMEEEEd(locale).format(now);
      } catch (_) {
        // No date names loaded (a test): the English form below.
      }
    }
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final weekday = weekdays[now.weekday - 1];
    final month = months[now.month - 1];
    return PlatformDispatcher.instance.locale.countryCode == 'US'
        ? '$weekday, $month ${now.day}'
        : '$weekday ${now.day} $month';
  }

  void _openCrisis() {
    Sentry.metrics.count(
      'crisis.opened',
      1,
      attributes: {'source': SentryAttribute.string('home')},
    );
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const CrisisScreen()));
  }

  /// The Therapy tab when Today is inside the shell; the therapy screen as
  /// a page when it isn't.
  void _openTherapy() {
    if (!HomeShell.select(context, ShellTab.therapy)) {
      Navigator.of(context).push(TherapyScreen.route());
    }
  }

  /// How far the sky runs on behind the first card under it: more behind
  /// the five faces than behind the one line they fold into.
  static const _skyOverlap = 64.0, _skyOverlapFolded = 28.0;

  /// The top of the page: the day's sky with one of the pillars coming up
  /// in it, the date, the greeting, and help in the same corner every day.
  /// For someone having a hard time the way to help is also spelled out.
  ///
  /// [overlap] is how far the sky runs on below, behind what comes next;
  /// [banner] draws it as a card of its own, where the page has two
  /// columns under it.
  Widget _header(
    PlanAnswers answers, {
    required Pillar greeter,
    double overlap = 0,
    bool banner = false,
  }) {
    final c = context.brand;
    final t = context.type;
    final sky = Sky.at(_todayNow().hour, c);
    final size = MediaQuery.sizeOf(context);
    // On a narrow phone, or with large text, the words need the room.
    final roomy =
        size.width >= 360 && MediaQuery.textScalerOf(context).scale(1) <= 1.15;
    final figure = roomy ? 136.0 : 100.0;
    final top = MediaQuery.paddingOf(context).top;
    const red = Color(0xFFC8352B);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          // Level with the round button in the corner, and clear of it.
          padding: EdgeInsetsDirectional.only(top: banner ? 28 : 12, end: 56),
          child: Text(
            _dateLine(_todayNow()),
            style: t.label.copyWith(color: sky.on),
          ),
        ),
        const SizedBox(height: Space.s),
        Padding(
          padding: EdgeInsetsDirectional.only(end: figure),
          child: Semantics(
            header: true,
            child: WholeWords(
              '$_greeting ${firstNameOf()}',
              maxLines: 3,
              style: t.display.copyWith(
                fontSize: banner ? 40 : null,
                color: sky.on,
              ),
            ),
          ),
        ),
        if (answers.hardTime) ...[
          const SizedBox(height: Space.m),
          Padding(
            padding: EdgeInsetsDirectional.only(end: figure),
            child: PillButton(
              label: context.l10n.homeNeedHelpNow,
              icon: Icons.health_and_safety_outlined,
              kind: PillButtonKind.secondary,
              compact: true,
              fill: Colors.white,
              foreground: red,
              onPressed: _openCrisis,
            ),
          ),
        ],
      ],
    );
    final header = Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedPositioned(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
          // Far enough up that pulling the page down shows more sky.
          top: banner ? 0 : -600,
          left: 0,
          right: 0,
          bottom: -overlap,
          child: CustomPaint(
            painter: SkyPainter(
              sky,
              centre: banner ? 0.86 : 0.74,
              drop: overlap + 40,
              radius: 270,
            ),
          ),
        ),
        PositionedDirectional(
          end: banner ? Space.xxl : Space.l,
          bottom: 0,
          width: figure,
          height: figure * 1.26,
          child: PillarPeek(greeter, width: figure),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            Space.page,
            top + Space.m,
            Space.page,
            Space.xl,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              // Room for the round button, then the pillar under it.
              minHeight: 44 + Space.s + figure * 1.26 - Space.xl,
            ),
            child: SizedBox(width: double.infinity, child: words),
          ),
        ),
        PositionedDirectional(
          top: top + Space.m,
          end: Space.page,
          child: IconButton(
            onPressed: _openCrisis,
            tooltip: context.l10n.homeNeedHelpNow,
            icon: const Icon(Icons.health_and_safety_outlined, size: 22),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: red,
              fixedSize: const Size.square(44),
              padding: EdgeInsets.zero,
            ),
          ),
        ),
      ],
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: c.systemOverlayStyle.copyWith(
        statusBarBrightness: sky.isDark ? Brightness.dark : Brightness.light,
        statusBarIconBrightness: sky.isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: banner
          ? ClipRRect(
              borderRadius: BorderRadius.circular(Radii.hero),
              child: header,
            )
          : header,
    );
  }

  /// What fits the mood just picked: one thing, and after an awful or low
  /// check-in something gentle to do rather than deep work or a background
  /// loop (a low day was once answered with "Deep focus", which is for
  /// concentrating). A sound only if nothing else fits.
  ContentItem? _moodPick(int index) {
    final hard = index <= 1;
    List<ContentItem> pick({List<ContentItem>? from}) => recommend(
      needs: Need.forMood(index),
      from: from,
      exclude: hard ? deepContent : const {},
      count: 1,
      now: DateTime.now(),
      premium: isPremiumUser(),
      goals: personaliseSuggestions() ? userGoals() : const {},
      kindBoost: personaliseSuggestions() ? _kindBoost : const {},
      abandoned: personaliseSuggestions() ? _abandoned : const {},
    );
    var picks = hard
        ? pick(
            from: [
              for (final item in contentIndex)
                if (item.kind != ContentKind.sound) item,
            ],
          )
        : pick();
    if (picks.isEmpty && hard) picks = pick();
    return picks.firstOrNull;
  }

  /// The check-in: five faces, and once one is picked a single line that
  /// says so, with a way to change it.
  Widget _checkIn() {
    final mood = _todaysMood;
    return PlainCard(
      padding: EdgeInsets.zero,
      child: AnimatedSize(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
        alignment: Alignment.topCenter,
        child: mood != null && !_editingMood ? _checkedIn(mood) : _faces(mood),
      ),
    );
  }

  Widget _checkedIn(int mood) {
    final c = context.brand;
    final l10n = context.l10n;
    final level = moodLevels[mood];
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, 10, Space.s, 10),
      child: Row(
        children: [
          MoodFace(level: level, size: 36),
          const SizedBox(width: Space.m),
          Expanded(
            child: Text(
              l10n.todayFeeling(l10n.midSentence(level.name(l10n))),
              style: context.type.heading,
            ),
          ),
          PillButton(
            label: l10n.commonChange,
            kind: PillButtonKind.quiet,
            compact: true,
            foreground: c.blue,
            onPressed: () => setState(() => _editingMood = true),
          ),
        ],
      ),
    );
  }

  Widget _faces(int? mood) {
    final c = context.brand;
    // Five faces have to fit the width, whatever the phone: work out the
    // per-face budget and cap it at the size the design wants.
    final width = MediaQuery.sizeOf(context).width;
    final faceSize = ((width - 2 * Space.page - 2 * Space.l - 8) / 5).clamp(
      30.0,
      48.0,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.l, Space.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.homeHowAreYouFeeling, style: context.type.heading),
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
                    borderRadius: BorderRadius.circular(16),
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
                              fontSize: 12,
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
        ],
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
        PlainTile(
          icon: Icons.edit_note_rounded,
          title: context.l10n.homeBeforeSessionTitle,
          subtitle: context.l10n.homeBeforeSessionSub,
          onTap: () => openNewJournalEntry(
            context,
            title: context.l10n.homeBeforeSessionJournalTitle,
            content: context.l10n.homeBeforeSessionJournalSeed,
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
            color: c.card,
            border: Border.all(color: c.border),
            borderRadius: BorderRadius.circular(Radii.card),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.homeFromLastSession,
                style: TextStyle(
                  fontSize: 12,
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
                style: TextStyle(fontSize: 13, color: c.ink, height: 1.5),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _openTherapy,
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

  /// The therapy card: the next booked session when there is one, a
  /// request being matched, or (for someone having a hard time) the
  /// invitation to book.
  Widget _therapyBanner() {
    final c = context.brand;
    final t = context.type;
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
          (_therapyPrice ?? TherapyPriceQuote.fallback).priceLabel,
        ),
        _therapyPrice == null,
      ),
    };
    return PlainCard(
      onTap: _openTherapy,
      padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: 14),
      child: MergeSemantics(
        child: Row(
          children: [
            IconHolder(
              icon: session?.isConfirmed == true
                  ? Icons.videocam_rounded
                  : Icons.favorite_rounded,
              // Red only while the room is open: the one moment to act.
              pillar: open ? Pillar.journal : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: t.heading.copyWith(fontSize: 17)),
                  const SizedBox(height: 2),
                  AnimatedOpacity(
                    opacity: waiting ? 0 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: Text(sub, style: t.caption.copyWith(fontSize: 13)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.s),
            Icon(SysIcons.chevronRight, size: 22, color: c.textMuted),
          ],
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
      ...pick(null, {
        ...exclude,
        for (final i in fitting) i.id,
      }, 5 - fitting.length),
    ];
  }

  @override
  Widget build(BuildContext context) =>
      PremiumBuilder(builder: (context, premium) => _page(context, premium));

  /// [child] at the page's own margins.
  static Widget _inset(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.page),
    child: child,
  );

  Widget _page(BuildContext context, bool premium) {
    final l10n = context.l10n;
    final now = _todayNow();
    final daily = dailyPick(now: now, premium: premium);
    final dayPart = DayPart.of(now);
    final goals = userGoals();
    final answers = PlanAnswers.current();
    final personalise = personaliseSuggestions();
    final trend = _week == null ? null : moodTrend(_week!, now);
    final night = dayPart == DayPart.night;
    final mood = _todaysMood;
    // After an awful or low check-in, or while their latest onboarding
    // answer says it's a hard time, nothing deep, whoever ordered it. And
    // not what they turned down here, which the server doesn't know about.
    final hard =
        (mood ?? 2) <= 1 ||
        answers.hardTime ||
        answers.experience == Experience.newcomer ||
        (trend?.gentle ?? false);
    final exclude = {
      ?daily?.id,
      if (hard) ...deepContent,
      ...TasteStore.instance.current.dismissed,
    };
    final fromWorker = itemsForRecommendations(_suggested, exclude: exclude);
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
    // Only the Worker says why; the on-device order doesn't.
    final reasons = fromWorker == null
        ? const <String, String>{}
        : _reasons(l10n);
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

    // The next day of the course they're in. It is Today's only once it
    // has opened (a day finished today opens the next one tomorrow), and
    // wherever it is started from here, it is ticked off.
    ContentItem? courseDay;
    var courseDayOpen = false;
    var courseDayNumber = 0;
    VoidCallback? startCourseDay;
    if (active != null) {
      final progress = CourseStore.instance.of(active);
      final next = progress.nextDay(active);
      if (next != null) {
        final id = active.days[next].itemId;
        final item = contentIndex.where((i) => i.id == id).firstOrNull;
        courseDay = item;
        courseDayOpen = progress.isOpen(active, next, now);
        courseDayNumber = next + 1;
        if (item != null) {
          startCourseDay = () {
            // Only a day that was actually started counts as done.
            if (openContent(context, item, source: 'course:${active.id}')) {
              CourseStore.instance.completeDay(active, next);
            }
          };
        }
      }
    }

    // Tomorrow's course day isn't offered a day early, whoever suggests it.
    final forToday = courseDay != null && !courseDayOpen
        ? [
            for (final item in forNow)
              if (item.id != courseDay.id) item,
          ]
        : forNow;

    // The one practice for today, by what matters most.
    ContentItem? hero;
    var eyebrow = '';
    var source = 'home:${dayPart.name}';
    VoidCallback? start;
    // A hard check-in first: something gentle, whatever was planned.
    if (mood != null && mood <= 1) {
      hero = _moodPick(mood);
      eyebrow = l10n.homeSuggestionLow;
      source = 'home:mood';
    }
    // Then today's step of the course they're in, once it has opened.
    if (hero == null &&
        courseDay != null &&
        courseDayOpen &&
        (premium || !courseDay.premium)) {
      hero = courseDay;
      eyebrow = l10n.todayCourseDay(courseDayNumber, active!.title);
      source = 'course:${active.id}';
      start = startCourseDay;
    }
    // Then what fits how they said they feel.
    if (hero == null && mood != null) {
      hero = _moodPick(mood);
      eyebrow = mood == 2 ? l10n.homeSuggestionOkay : l10n.homeSuggestionGood;
      source = 'home:mood';
    }
    // Then the time of day: the Worker's order when it has answered,
    // Today's own otherwise.
    if (hero == null && forToday.isNotEmpty) {
      hero = forToday.first;
      eyebrow = reasons[hero.id] ?? dayPart.heading(l10n);
    }
    // A catalogue with nothing for now still has the day's prompt or read.
    if (hero == null && daily != null) {
      hero = daily;
      eyebrow = dayPart.heading(l10n);
      source = 'home:today';
    }
    // Two more to choose from: the day's prompt or read, then what else
    // fits the time of day.
    final alternatives = <(ContentItem, String)>[];
    void offer(ContentItem? item, String from) {
      if (item == null ||
          item.id == hero?.id ||
          alternatives.length >= 2 ||
          alternatives.any((a) => a.$1.id == item.id)) {
        return;
      }
      // Nor is tomorrow's course day when it is the day's read.
      if (item.id == courseDay?.id && !courseDayOpen) return;
      alternatives.add((item, from));
    }

    if (!(hard && deepContent.contains(daily?.id))) offer(daily, 'home:today');
    for (final item in forToday) {
      offer(item, 'home:${dayPart.name}');
    }

    // Where there's room for two columns (an iPad, an open iPhone Duo),
    // how you're doing on the left and what to do next on the right.
    // Narrower, one column in the phone order.
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide =
            constraints.maxWidth - 2 * Space.page >= 2 * 380 + Space.xl;
        final checkIn = <Widget>[
          if (_recheck) ...[
            RecheckCard(
              onDone: () {
                setState(() => _recheck = false);
                _load();
              },
            ),
            const SizedBox(height: Space.m),
          ],
          _checkIn(),
          // A hard time: people first, before any practice.
          if (answers.hardTime) ...[
            const SizedBox(height: Space.m),
            _therapyBanner(),
          ],
        ];
        final practice = <Widget>[
          // In the middle of the night, one quiet thing instead of the
          // day's practice and progress.
          if (night)
            NightCard(now: now, premium: premium)
          else if (hero != null)
            TodayPractice(
              hero: hero,
              eyebrow: eyebrow,
              heroSource: source,
              onStart: start,
              alternatives: alternatives,
              reasons: reasons,
              gentle:
                  (mood ?? 2) <= 1 ||
                  answers.hardTime ||
                  (trend?.gentle ?? false),
              opens: {
                if (courseDay != null && courseDayOpen)
                  courseDay.id: ?startCourseDay,
              },
            ),
        ];
        final keepGoing = <Widget>[
          if (!night && (_rhythm != null || course != null)) ...[
            SectionTitle(l10n.todayKeepGoing),
            const SizedBox(height: Space.m),
            KeepGoingCard(
              rhythm: _rhythm,
              onRhythm: _rhythm == null ? null : () => _openRhythm(_rhythm!),
              course: course,
              courseSuggested: active == null,
            ),
          ],
        ];
        // Only when a session is coming up, or one has just been.
        final session = <Widget>[
          if (_session != null && !answers.hardTime) ...[
            _therapyBanner(),
            const SizedBox(height: Space.m),
          ],
          ..._therapyNotes(),
        ];
        List<Widget> block(List<Widget> children) => children.isEmpty
            ? const []
            : [const SizedBox(height: 28), ...children];
        // The pillar of today's practice says hello. On a yellow sky the
        // yellow one would be lost, and at night it is the calm one.
        final practicePillar = night || hero == null
            ? Pillar.meditate
            : pillarOf(hero);
        final greeter = practicePillar == Pillar.wellbeing
            ? Pillar.meditate
            : practicePillar;
        final folded = !_recheck && mood != null && !_editingMood;
        return ListView(
          // The bottom padding is the tab bar's height: the page runs on
          // under it. The sky runs to the edges, so each block below it
          // keeps its own margin.
          padding: EdgeInsets.only(
            top: wide ? Space.l : 0,
            bottom: Space.xl + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            if (wide) ...[
              _inset(_header(answers, greeter: greeter, banner: true)),
              const SizedBox(height: Space.xl),
            ] else
              // One child, so the first card is drawn over the sky.
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(
                    answers,
                    greeter: greeter,
                    overlap: folded ? _skyOverlapFolded : _skyOverlap,
                  ),
                  for (final child in checkIn) _inset(child),
                ],
              ),
            if (wide)
              _inset(
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ...checkIn,
                          ...block(keepGoing),
                          ...block(session),
                        ],
                      ),
                    ),
                    const SizedBox(width: Space.xl),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: practice,
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final child in [
                ...block(practice),
                ...block(keepGoing),
                ...block(session),
              ])
                _inset(child),
          ],
        );
      },
    );
  }
}

/// Today's one practice as a large card in its pillar's colour, and up to
/// two smaller alternatives under it.
class TodayPractice extends StatelessWidget {
  const TodayPractice({
    super.key,
    required this.hero,
    required this.eyebrow,
    required this.heroSource,
    this.onStart,
    this.alternatives = const [],
    this.reasons = const {},
    this.opens = const {},
    this.gentle = false,
  });

  /// They're having a hard day: nobody laughing on the card.
  final bool gentle;

  final ContentItem hero;

  /// Why this one: "Something that might help", "Day 3 of Sleep better",
  /// "For this evening".
  final String eyebrow;

  /// Where a tap on [hero] is counted as coming from.
  final String heroSource;

  /// In place of opening [hero] as it is: a course day ticks itself off.
  final VoidCallback? onStart;

  /// Each with where a tap on it is counted as coming from.
  final List<(ContentItem, String)> alternatives;

  /// Why an alternative is here, by item id, when the server said.
  final Map<String, String> reasons;

  /// In place of opening an alternative as it is, by item id: a course day
  /// ticks itself off from here too.
  final Map<String, VoidCallback> opens;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final premium = isPremiumUser();
    final pillar = pillarOf(hero);
    // A sound added with no description of its own repeats its name: say
    // what it is instead.
    final blurb = hero.blurb.trim();
    final body =
        blurb.isEmpty || blurb.toLowerCase() == hero.title.trim().toLowerCase()
        ? hero.meta(l10n)
        : blurb;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(l10n.todayPracticeTitle),
        const SizedBox(height: Space.m),
        HeroCard(
          pillar: pillar,
          eyebrow: eyebrow,
          title: hero.title,
          body: body,
          bodyLines: 3,
          action: hero.minutes == null
              ? l10n.todayStart
              : l10n.todayStartMinutes(hero.minutes!),
          actionIcon: hero.premium && !premium
              ? Icons.lock_rounded
              : SysIcons.play,
          friend: HeroCard.friendOf(pillar, gentle: gentle),
          minHeight: 208,
          onTap:
              onStart ?? () => openContent(context, hero, source: heroSource),
        ),
        // A course day isn't a suggestion to turn down.
        if (onStart == null)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: NotForMeButton(item: hero, source: heroSource),
          ),
        if (alternatives.isNotEmpty) ...[
          SizedBox(height: onStart == null ? Space.s : Space.xl),
          SectionTitle(l10n.todayOrTry),
          const SizedBox(height: Space.m),
          for (final (i, (item, from)) in alternatives.indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            PlainTile(
              title: item.title,
              subtitle: reasons[item.id] ?? item.meta(l10n),
              icon: item.icon,
              pillar: pillarOf(item),
              locked: item.premium && !premium,
              lockedLabel: l10n.homeUiPremiumChip,
              onTap:
                  opens[item.id] ??
                  () => openContent(context, item, source: from),
            ),
          ],
        ],
      ],
    );
  }
}
