/// What someone told the app about themselves at onboarding (and since,
/// in Settings or a later check-in), read back from their profile.
///
/// Everything lives in the auth user's metadata, next to `goals`, so it
/// follows the account to a new phone and needs no migration:
///
/// | key                 | value                                          |
/// |---------------------|------------------------------------------------|
/// | `wellbeing_checkin` | `steady` · `stressed` · `struggling` · `dark_place` |
/// | `checkin_at`        | ISO time of the latest check-in answer          |
/// | `checkin_count`     | how many times it has been answered             |
/// | `checkin_history`   | the last few answers, `[{c, at}]`, newest first |
/// | `time_budget`       | 2 · 5 · 10 (minutes a day)                      |
/// | `practice_time`     | `morning` · `midday` · `evening` · `bedtime`    |
/// | `practice_reminder` | true when they asked to be reminded then        |
/// | `experience`        | `new` · `practised`                             |
/// | `format_pref`       | `listen` · `do` · `mix`                         |
/// | `plan_id`           | the course the plan started, or `sessions`      |
/// | `plan_items`        | the plan's other sessions, by content id        |
library;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../discover/content_index.dart';
import '../discover/goals.dart';
import '../l10n/l10n.dart';
import '../reminders/reminders_service.dart';

const checkinKey = 'wellbeing_checkin';
const checkinAtKey = 'checkin_at';
const checkinCountKey = 'checkin_count';
const checkinHistoryKey = 'checkin_history';
const timeBudgetKey = 'time_budget';
const practiceTimeKey = 'practice_time';
const practiceReminderKey = 'practice_reminder';
const experienceKey = 'experience';
const formatKey = 'format_pref';
const planIdKey = 'plan_id';
const planItemsKey = 'plan_items';

/// The four check-in answers, gentlest first.
const checkinAnswers = ['steady', 'stressed', 'struggling', 'dark_place'];

/// Answers that mean a hard time: gentler content, people offered sooner.
bool isHardCheckin(String? checkin) =>
    checkin == 'struggling' || checkin == 'dark_place';

/// How long someone has for practice on a normal day.
enum TimeBudget {
  two(2),
  five(5),
  ten(10);

  const TimeBudget(this.minutes);

  final int minutes;

  static TimeBudget? fromMinutes(Object? value) => switch (value) {
    2 => two,
    5 => five,
    10 => ten,
    _ => null,
  };

  String label(AppLocalizations l10n) => switch (this) {
    two => l10n.routineTimeTwo,
    five => l10n.routineTimeFive,
    ten => l10n.routineTimeTen,
  };

  String detail(AppLocalizations l10n) => switch (this) {
    two => l10n.routineTimeTwoDetail,
    five => l10n.routineTimeFiveDetail,
    ten => l10n.routineTimeTenDetail,
  };

  /// Whether [item] fits in a day of this budget. Things with no set length
  /// (a prompt, a looping sound) fit any budget: they're as long as you
  /// make them. A minute over is allowed; a 20-minute lesson for someone
  /// with two minutes isn't.
  bool fits(ContentItem item) {
    final m = item.minutes;
    if (m == null || this == ten) return true;
    return m <= minutes + 1;
  }
}

/// When someone would rather practise.
enum PracticeTime {
  morning(Icons.wb_twilight_rounded),
  midday(Icons.wb_sunny_rounded),
  evening(Icons.nights_stay_rounded),
  bedtime(Icons.bedtime_rounded);

  const PracticeTime(this.icon);

  final IconData icon;

  static PracticeTime? fromName(Object? value) =>
      value is String ? values.asNameMap()[value] : null;

  String label(AppLocalizations l10n) => switch (this) {
    morning => l10n.routinePracticeMorning,
    midday => l10n.routinePracticeMidday,
    evening => l10n.routinePracticeEvening,
    bedtime => l10n.routinePracticeBedtime,
  };

  /// The daily reminder that fits: the check-in during the day, the
  /// wind-down at bedtime.
  ReminderKind get reminder =>
      this == bedtime ? ReminderKind.windDown : ReminderKind.checkin;

  TimeOfDay get reminderTime => switch (this) {
    morning => const TimeOfDay(hour: 8, minute: 0),
    midday => const TimeOfDay(hour: 12, minute: 30),
    evening => const TimeOfDay(hour: 19, minute: 0),
    bedtime => ReminderKind.windDown.defaultTime,
  };

  /// The hour app-chosen nudges go out until the app has learnt when this
  /// person actually opens it. Inside the nudges' 9:00–20:00 window.
  int get nudgeHour => switch (this) {
    morning => 9,
    midday => 12,
    evening => 19,
    bedtime => 20,
  };
}

/// Whether someone has done meditation or CBT before.
enum Experience {
  newcomer('new'),
  practised('practised');

  const Experience(this.key);

  /// What's stored on the profile.
  final String key;

  static Experience? fromKey(Object? value) =>
      values.where((e) => e.key == value).firstOrNull;

  String label(AppLocalizations l10n) => switch (this) {
    newcomer => l10n.routineExperienceNew,
    practised => l10n.routineExperiencePractised,
  };

  String detail(AppLocalizations l10n) => switch (this) {
    newcomer => l10n.routineExperienceNewDetail,
    practised => l10n.routineExperiencePractisedDetail,
  };
}

/// How someone likes to practise: listening (guided audio, breathing,
/// sounds) or doing (tools, writing, exercises).
enum PracticeFormat {
  listen('listen', Icons.headphones_rounded),
  doing('do', Icons.edit_note_rounded),
  mix('mix', Icons.shuffle_rounded);

  const PracticeFormat(this.key, this.icon);

  /// What's stored on the profile and sent to the Worker.
  final String key;
  final IconData icon;

  static PracticeFormat? fromKey(Object? value) =>
      values.where((f) => f.key == value).firstOrNull;

  String label(AppLocalizations l10n) => switch (this) {
    listen => l10n.routineFormatListen,
    doing => l10n.routineFormatDo,
    mix => l10n.routineFormatMix,
  };

  String detail(AppLocalizations l10n) => switch (this) {
    listen => l10n.routineFormatListenDetail,
    doing => l10n.routineFormatDoDetail,
    mix => l10n.routineFormatMixDetail,
  };
}

@immutable
class PlanAnswers {
  const PlanAnswers({
    this.checkin,
    this.checkinAt,
    this.checkinCount = 0,
    this.goals = const [],
    this.time,
    this.practiceTime,
    this.practiceReminder = false,
    this.experience,
    this.format,
    this.planId,
  });

  static const none = PlanAnswers();

  factory PlanAnswers.fromMetadata(
    Map<String, dynamic>? meta, {
    List<Need>? goals,
  }) {
    final m = meta ?? const {};
    final checkin = m[checkinKey];
    final count = m[checkinCountKey];
    return PlanAnswers(
      checkin: checkinAnswers.contains(checkin) ? checkin as String : null,
      checkinAt: m[checkinAtKey] is String
          ? DateTime.tryParse(m[checkinAtKey] as String)
          : null,
      // Answered at onboarding before the count was kept: once.
      checkinCount: count is int ? count : (checkin == null ? 0 : 1),
      goals: goals ?? _goalsFrom(m),
      time: TimeBudget.fromMinutes(m[timeBudgetKey]),
      practiceTime: PracticeTime.fromName(m[practiceTimeKey]),
      practiceReminder: m[practiceReminderKey] == true,
      experience: Experience.fromKey(m[experienceKey]),
      format: PracticeFormat.fromKey(m[formatKey]),
      planId: m[planIdKey] is String ? m[planIdKey] as String : null,
    );
  }

  /// The signed-in person's answers. [user] is only for tests.
  static PlanAnswers current([User? user]) {
    final account = user ?? Supabase.instance.client.auth.currentUser;
    return PlanAnswers.fromMetadata(
      account?.userMetadata,
      goals: userGoals(account).toList(),
    );
  }

  static List<Need> _goalsFrom(Map<String, dynamic> m) {
    final raw = m[goalKey];
    if (raw is! List) return const [];
    final byName = Need.values.asNameMap();
    return [
      for (final name in raw)
        if (byName[name] != null) byName[name]!,
    ];
  }

  final String? checkin;
  final DateTime? checkinAt;
  final int checkinCount;

  /// In the order picked: the first is what the plan is built around.
  final List<Need> goals;
  final TimeBudget? time;
  final PracticeTime? practiceTime;

  /// They switched on "Remind me at this time". Nothing is reminded
  /// without it: no reminder is on until someone says.
  final bool practiceReminder;
  final Experience? experience;
  final PracticeFormat? format;
  final String? planId;

  bool get hardTime => isHardCheckin(checkin);

  Need? get topGoal => goals.firstOrNull;

  PlanAnswers copyWith({
    String? checkin,
    List<Need>? goals,
    TimeBudget? time,
    PracticeTime? practiceTime,
    bool? practiceReminder,
    Experience? experience,
    PracticeFormat? format,
  }) => PlanAnswers(
    checkin: checkin ?? this.checkin,
    checkinAt: checkinAt,
    checkinCount: checkinCount,
    goals: goals ?? this.goals,
    time: time ?? this.time,
    practiceTime: practiceTime ?? this.practiceTime,
    practiceReminder: practiceReminder ?? this.practiceReminder,
    experience: experience ?? this.experience,
    format: format ?? this.format,
    planId: planId,
  );

  /// The routine answers as profile metadata (the check-in is saved on its
  /// own, with its time, by [checkinMetadata]).
  Map<String, dynamic> routineMetadata() => {
    if (time != null) timeBudgetKey: time!.minutes,
    if (practiceTime != null) practiceTimeKey: practiceTime!.name,
    practiceReminderKey: practiceReminder,
    if (experience != null) experienceKey: experience!.key,
    if (format != null) formatKey: format!.key,
  };

  /// What a holdout account's suggestions may still use: only what keeps
  /// them safe (the check-in), none of what personalises them.
  PlanAnswers get safetyOnly => PlanAnswers(checkin: checkin);
}

/// What to save when [checkin] is answered at [now], on top of [previous]
/// (the profile as it was).
Map<String, dynamic> checkinMetadata(
  String checkin,
  DateTime now, {
  Map<String, dynamic>? previous,
}) {
  final before = PlanAnswers.fromMetadata(previous, goals: const []);
  final history = previous?[checkinHistoryKey];
  return {
    checkinKey: checkin,
    checkinAtKey: now.toUtc().toIso8601String(),
    checkinCountKey: before.checkinCount + 1,
    checkinHistoryKey: [
      {'c': checkin, 'at': now.toUtc().toIso8601String()},
      if (history is List) ...history.take(9),
    ],
  };
}

/// Turns on the daily reminder that fits the practice time they chose, at
/// its time, when they asked to be reminded — unless that reminder is
/// already on, at a time they chose themselves. Called once notifications
/// are allowed. Never throws.
Future<void> applyPracticeReminder(
  PlanAnswers answers, {
  RemindersService? service,
}) async {
  final time = answers.practiceTime;
  if (time == null || !answers.practiceReminder) return;
  final reminders = service ?? RemindersService.instance;
  try {
    if (await reminders.isEnabled(time.reminder)) return;
    await reminders.enable(time.reminder, time.reminderTime);
  } catch (e) {
    debugPrint('Practice reminder not set: ${e.runtimeType}');
  }
}
