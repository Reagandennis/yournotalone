/// "Your first week": what onboarding builds from someone's answers, and
/// what the paywall then offers to open.
///
/// Pure: the answers, the content and the courses come in as arguments, so
/// tests can check the rules.
///
/// - **Built around the top goal.** The first need picked leads; the others
///   fill in.
/// - **Fits the time they have.** Nothing much longer than their daily
///   budget, and no 7-day course whose days don't fit in it.
/// - **Gentle on a hard time.** After a "struggling" or "dark place"
///   check-in, and for anyone new to this, nothing that digs into what's
///   hard ([deepContent]), and no course with such a day in it.
/// - **Day one is free.** The first session never needs Premium, so the
///   plan can be started whatever they decide at the paywall.
library;

import 'package:flutter/foundation.dart';

import '../courses/course_catalog.dart';
import '../discover/content_index.dart';
import '../discover/content_tags.dart';
import '../discover/taste_store.dart';
import 'plan_answers.dart';

@immutable
class FirstWeekPlan {
  const FirstWeekPlan({
    required this.focus,
    required this.sessions,
    this.course,
    this.courseItems = const [],
  });

  /// What it's built around; null when nothing was picked and the
  /// check-in didn't say.
  final Need? focus;

  /// The 7-day course it starts, if one fits.
  final Course? course;

  /// The course's days as content, in order (days whose item this build
  /// doesn't have are left out).
  final List<ContentItem> courseItems;

  /// Sessions for the week besides the course: five without a course,
  /// three alongside one. The first is free.
  final List<ContentItem> sessions;

  /// Everything in the plan, course days first.
  List<ContentItem> get all => [...courseItems, ...sessions];

  /// What to start with: day one of the course, unless that needs Premium
  /// and a session doesn't.
  ContentItem? get first {
    final day1 = courseItems.firstOrNull;
    if (day1 != null && !day1.premium) return day1;
    return sessions.where((s) => !s.premium).firstOrNull ??
        day1 ??
        sessions.firstOrNull;
  }

  /// How many of the plan's sessions need Premium.
  int get lockedCount => all.where((i) => i.premium).length;

  /// Stored on the profile, for Settings and the funnel.
  Map<String, dynamic> toMetadata() => {
    planIdKey: course?.id ?? 'sessions',
    planItemsKey: [for (final s in sessions) s.id],
  };
}

/// The needs a plan is built from, top first: the goals picked, or what
/// the check-in suggests when none were.
List<Need> planNeeds(PlanAnswers answers) {
  if (answers.goals.isNotEmpty) return answers.goals;
  return switch (answers.checkin) {
    'stressed' => const [Need.stressed, Need.low],
    'struggling' || 'dark_place' => const [Need.low, Need.anxious],
    _ => const [Need.stressed, Need.reflect],
  };
}

/// Whether the plan should leave out deep work: a hard time, or someone
/// new to all this.
bool planIsGentle(PlanAnswers answers) =>
    answers.hardTime || answers.experience == Experience.newcomer;

/// Whether [course] fits [answers]: no deep day when the plan is gentle,
/// and at most two days longer than their daily budget.
bool courseFits(Course course, PlanAnswers answers, List<ContentItem> items) {
  final byId = {for (final i in items) i.id: i};
  final days = [for (final d in course.days) ?byId[d.itemId]];
  if (days.isEmpty) return false;
  if (planIsGentle(answers) && days.any((i) => deepContent.contains(i.id))) {
    return false;
  }
  final budget = answers.time;
  if (budget == null) return true;
  return days.where((i) => !budget.fits(i)).length <= 2;
}

/// How much each kind of practice is lifted for someone, from their
/// answers: the basics (lessons, breathing, guided meditation) for someone
/// new, the hands-on tools for someone who has done this before; audio for
/// someone who'd rather listen, tools and writing for someone who'd rather
/// do. The same numbers as the Worker's `style` and `format` terms.
Map<ContentKind, double> answerBoost(PlanAnswers answers) {
  final out = <ContentKind, double>{};
  void add(ContentKind kind, double by) => out[kind] = (out[kind] ?? 0) + by;
  switch (answers.experience) {
    case Experience.newcomer:
      add(ContentKind.lesson, 0.3);
      add(ContentKind.breathing, 0.3);
      add(ContentKind.meditation, 0.2);
    case Experience.practised:
      add(ContentKind.tool, 0.3);
      add(ContentKind.prompt, 0.2);
    case null:
  }
  switch (answers.format) {
    case PracticeFormat.listen:
      for (final k in [
        ContentKind.meditation,
        ContentKind.sound,
        ContentKind.breathing,
      ]) {
        add(k, 0.5);
      }
    case PracticeFormat.doing:
      for (final k in [ContentKind.tool, ContentKind.prompt, ContentKind.recovery]) {
        add(k, 0.5);
      }
    case PracticeFormat.mix || null:
  }
  return out;
}

FirstWeekPlan buildFirstWeekPlan(
  PlanAnswers answers, {
  required DateTime now,
  List<ContentItem>? from,
  List<Course>? courseList,
  Taste taste = Taste.empty,
}) {
  final items = from ?? contentIndex;
  final needs = planNeeds(answers);
  final gentle = planIsGentle(answers);

  // The course for the first goal that has one and fits.
  Course? course;
  for (final need in needs) {
    final match = (courseList ?? courses).where(
      (c) => c.need == need && courseFits(c, answers, items),
    );
    if (match.isNotEmpty) {
      course = match.first;
      break;
    }
  }
  final byId = {for (final i in items) i.id: i};
  final courseItems = [
    if (course != null)
      for (final d in course.days) ?byId[d.itemId],
  ];

  final budget = answers.time;
  final pool = [
    for (final i in items)
      if ((budget == null || budget.fits(i)) &&
          !(gentle && deepContent.contains(i.id)))
        i,
  ];
  final exclude = {for (final i in courseItems) i.id};
  final count = course == null ? 5 : 3;
  final boost = answerBoost(answers);

  List<ContentItem> pick(
    Set<Need> forNeeds,
    int n, {
    bool free = false,
    bool anyLength = false,
  }) {
    final source = anyLength
        ? [
            for (final i in items)
              if (!(gentle && deepContent.contains(i.id))) i,
          ]
        : pool;
    return recommend(
      needs: forNeeds,
      count: n,
      now: now,
      // Ordered as for Premium, so the plan shows the best fits; the
      // free first session is made sure of below.
      premium: !free,
      exclude: exclude,
      from: free
          ? [
              for (final i in source)
                if (!i.premium) i,
            ]
          : source,
      goals: needs.toSet(),
      kindBoost: boost,
      taste: taste,
    );
  }

  // Most of the week for the top need, the rest for the others.
  final top = needs.isEmpty ? <Need>{} : {needs.first};
  final sessions = <ContentItem>[];
  void add(Iterable<ContentItem> more) {
    for (final i in more) {
      if (sessions.length >= count) return;
      if (sessions.any((s) => s.id == i.id)) continue;
      sessions.add(i);
      exclude.add(i.id);
    }
  }

  final rest = needs.skip(1).toSet();
  add(pick(top, rest.isEmpty ? count : count - 1));
  if (rest.isNotEmpty) add(pick(rest, count - sessions.length));
  if (sessions.length < count) add(pick(needs.toSet(), count));
  // Too little fits their time: the best of the rest makes up the week.
  if (sessions.length < count) {
    add(pick(needs.toSet(), count, anyLength: true));
  }

  // Day one free: when what would open first needs Premium (the course's
  // first day, or the best session), a free session goes first instead —
  // the best free one for their top need, not just any free one.
  final opening = courseItems.firstOrNull ?? sessions.firstOrNull;
  if (opening != null && opening.premium) {
    bool forTop(ContentItem i) => top.isEmpty || i.needs.any(top.contains);
    var free = sessions.where((s) => !s.premium && forTop(s)).firstOrNull;
    if (free != null) {
      sessions.remove(free);
    } else {
      free =
          pick(top, 1, free: true).firstOrNull ??
          pick(top, 1, free: true, anyLength: true).firstOrNull ??
          sessions.where((s) => !s.premium).firstOrNull ??
          pick(needs.toSet(), 1, free: true).firstOrNull ??
          pick(needs.toSet(), 1, free: true, anyLength: true).firstOrNull;
      if (free != null) sessions.remove(free);
    }
    if (free != null) {
      sessions.insert(0, free);
      if (sessions.length > count) sessions.removeLast();
    }
  }

  return FirstWeekPlan(
    focus: needs.firstOrNull,
    course: course,
    courseItems: courseItems,
    sessions: sessions,
  );
}
