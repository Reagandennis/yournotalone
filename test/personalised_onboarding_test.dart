import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yournotalone/courses/course_catalog.dart';
import 'package:yournotalone/courses/course_progress.dart';
import 'package:yournotalone/discover/content_index.dart';
import 'package:yournotalone/discover/content_tags.dart';
import 'package:yournotalone/discover/taste_store.dart';
import 'package:yournotalone/engagement/next_step.dart';
import 'package:yournotalone/engagement/nudge_plan.dart';
import 'package:yournotalone/onboarding/first_week_plan.dart';
import 'package:yournotalone/onboarding/plan_answers.dart';
import 'package:yournotalone/onboarding/recheck_card.dart';
import 'package:yournotalone/reminders/reminders_service.dart';

void main() {
  // A Wednesday afternoon.
  final now = DateTime(2026, 11, 25, 15);

  FirstWeekPlan plan(PlanAnswers answers) =>
      buildFirstWeekPlan(answers, now: now, taste: Taste.empty);

  group('answers', () {
    test('read back from the profile, goals in the order picked', () {
      final a = PlanAnswers.fromMetadata({
        'wellbeing_checkin': 'struggling',
        'checkin_at': '2026-11-18T09:00:00.000Z',
        'checkin_count': 2,
        'goals': ['focus', 'sleep', 'not-a-need'],
        'time_budget': 5,
        'practice_time': 'bedtime',
        'practice_reminder': true,
        'experience': 'new',
      });
      expect(a.checkin, 'struggling');
      expect(a.hardTime, isTrue);
      expect(a.checkinCount, 2);
      expect(a.goals, [Need.focus, Need.sleep]);
      expect(a.topGoal, Need.focus);
      expect(a.time, TimeBudget.five);
      expect(a.practiceTime, PracticeTime.bedtime);
      expect(a.practiceReminder, isTrue);
      expect(a.experience, Experience.newcomer);
    });

    test('a profile from before the routine questions reads as unanswered', () {
      final a = PlanAnswers.fromMetadata({'wellbeing_checkin': 'steady'});
      expect(a.time, isNull);
      expect(a.practiceTime, isNull);
      expect(a.experience, isNull);
      expect(a.practiceReminder, isFalse);
      // Answered once, at onboarding, before the count was kept.
      expect(a.checkinCount, 1);
      expect(PlanAnswers.fromMetadata(null).checkinCount, 0);
    });

    test('routine answers round-trip through the profile', () {
      const a = PlanAnswers(
        time: TimeBudget.ten,
        practiceTime: PracticeTime.midday,
        practiceReminder: true,
        experience: Experience.practised,
      );
      final back = PlanAnswers.fromMetadata(a.routineMetadata());
      expect(back.time, TimeBudget.ten);
      expect(back.practiceTime, PracticeTime.midday);
      expect(back.practiceReminder, isTrue);
      expect(back.experience, Experience.practised);
    });

    test('each check-in is timed, counted and kept in a short history', () {
      final first = checkinMetadata('dark_place', now);
      expect(first['wellbeing_checkin'], 'dark_place');
      expect(first['checkin_count'], 1);
      expect(first['checkin_at'], now.toUtc().toIso8601String());

      var meta = first;
      for (var i = 0; i < 12; i++) {
        meta = checkinMetadata(
          'steady',
          now.add(Duration(days: i + 1)),
          previous: meta,
        );
      }
      expect(meta['checkin_count'], 13);
      final history = meta['checkin_history'] as List;
      expect(history, hasLength(10));
      expect((history.first as Map)['c'], 'steady');
    });

    test('the time budget keeps long sessions out, and open-ended ones in', () {
      ContentItem item(int? minutes) => ContentItem(
        kind: ContentKind.lesson,
        title: 'x$minutes',
        blurb: '',
        icon: Icons.abc,
        accent: Colors.black,
        premium: false,
        open: (_) {},
        minutes: minutes,
      );
      expect(TimeBudget.two.fits(item(3)), isTrue);
      expect(TimeBudget.two.fits(item(5)), isFalse);
      expect(TimeBudget.five.fits(item(6)), isTrue);
      expect(TimeBudget.five.fits(item(12)), isFalse);
      expect(TimeBudget.ten.fits(item(30)), isTrue);
      expect(TimeBudget.two.fits(item(null)), isTrue);
    });

    test('practice times map to reminders and nudge hours', () {
      expect(PracticeTime.bedtime.reminder, ReminderKind.windDown);
      expect(PracticeTime.morning.reminder, ReminderKind.checkin);
      expect(
        PracticeTime.midday.reminderTime,
        const TimeOfDay(hour: 12, minute: 30),
      );
      for (final p in PracticeTime.values) {
        expect(p.nudgeHour, inInclusiveRange(9, 20));
      }
    });
  });

  group('first week plan', () {
    test('built around the top goal, with its course started', () {
      final p = plan(
        const PlanAnswers(
          checkin: 'steady',
          goals: [Need.sleep, Need.focus],
          time: TimeBudget.ten,
        ),
      );
      expect(p.focus, Need.sleep);
      expect(p.course?.id, 'sleep7');
      expect(p.courseItems, hasLength(7));
      expect(p.sessions, hasLength(3));
      // Nothing twice.
      final ids = p.all.map((i) => i.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
    });

    test('the goal picked first wins over the others', () {
      final p = plan(
        const PlanAnswers(
          checkin: 'steady',
          goals: [Need.stressed, Need.sleep],
          time: TimeBudget.ten,
        ),
      );
      expect(p.course?.id, 'stress7');
    });

    test('no course and five sessions when no goal has one', () {
      final p = plan(const PlanAnswers(checkin: 'steady', goals: [Need.focus]));
      expect(p.course, isNull);
      expect(p.sessions, hasLength(5));
      expect(p.toMetadata()['plan_id'], 'sessions');
    });

    test('two minutes a day: everything fits, and no long course', () {
      final p = plan(
        const PlanAnswers(
          checkin: 'stressed',
          goals: [Need.anxious],
          time: TimeBudget.two,
        ),
      );
      for (final i in p.sessions) {
        expect(TimeBudget.two.fits(i), isTrue, reason: i.id);
      }
      if (p.course case final course?) {
        final twoMinutes = const PlanAnswers(time: TimeBudget.two);
        expect(courseFits(course, twoMinutes, contentIndex), isTrue);
      }
    });

    test(
      'a hard time is kept gentle: nothing deep, no course with deep days',
      () {
        for (final checkin in ['struggling', 'dark_place']) {
          final p = plan(
            PlanAnswers(
              checkin: checkin,
              goals: const [Need.anxious, Need.low],
              time: TimeBudget.ten,
              experience: Experience.practised,
            ),
          );
          for (final i in p.all) {
            expect(deepContent.contains(i.id), isFalse, reason: i.id);
          }
          // The anxiety course has a thought record in it.
          expect(p.course?.id, isNot('anxiety7'));
        }
      },
    );

    test('someone new gets nothing deep either', () {
      final p = plan(
        const PlanAnswers(
          checkin: 'steady',
          goals: [Need.anxious],
          experience: Experience.newcomer,
        ),
      );
      for (final i in p.all) {
        expect(deepContent.contains(i.id), isFalse, reason: i.id);
      }
    });

    test('with no goals, the check-in says what to build around', () {
      expect(plan(const PlanAnswers(checkin: 'stressed')).focus, Need.stressed);
      expect(plan(const PlanAnswers(checkin: 'dark_place')).focus, Need.low);
    });

    test('what it starts with never needs Premium', () {
      for (final goals in [
        const [Need.sleep],
        const [Need.anxious],
        const [Need.stressed],
        const [Need.focus],
        const [Need.urges],
        const [Need.angry],
        const [Need.panic],
        const [Need.good],
      ]) {
        for (final time in TimeBudget.values) {
          final p = plan(
            PlanAnswers(checkin: 'steady', goals: goals, time: time),
          );
          expect(p.first, isNotNull, reason: '$goals $time');
          expect(p.first!.premium, isFalse, reason: '$goals $time');
        }
      }
    });

    test('counts what Premium would open', () {
      final p = plan(const PlanAnswers(checkin: 'steady', goals: [Need.sleep]));
      expect(p.lockedCount, p.all.where((i) => i.premium).length);
    });
  });

  group('re-check', () {
    final created = DateTime(2026, 11, 1);

    test('a week after the onboarding answer, then monthly', () {
      final answered = PlanAnswers(
        checkin: 'steady',
        checkinAt: DateTime(2026, 11, 10),
        checkinCount: 1,
      );
      bool due(PlanAnswers a, DateTime at, {DateTime? snoozed}) => recheckDue(
        a,
        accountCreated: created,
        now: at,
        snoozedUntil: snoozed,
      );
      expect(due(answered, DateTime(2026, 11, 16)), isFalse);
      expect(due(answered, DateTime(2026, 11, 17)), isTrue);
      expect(
        due(answered, DateTime(2026, 11, 17), snoozed: DateTime(2026, 11, 19)),
        isFalse,
      );

      final again = PlanAnswers(
        checkin: 'stressed',
        checkinAt: DateTime(2026, 11, 17),
        checkinCount: 2,
      );
      expect(due(again, DateTime(2026, 12, 1)), isFalse);
      expect(due(again, DateTime(2026, 12, 17)), isTrue);
    });

    test('onboarded before answers were timed: counts from sign-up', () {
      const old = PlanAnswers(checkin: 'steady', checkinCount: 1);
      expect(
        recheckDue(old, accountCreated: created, now: DateTime(2026, 11, 5)),
        isFalse,
      );
      expect(
        recheckDue(old, accountCreated: created, now: DateTime(2026, 11, 8)),
        isTrue,
      );
    });
  });

  group('courses set up by the plan', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      CourseStore.instance.reset();
    });

    test('an enrolled course is the one in progress, open on day 1', () async {
      await CourseStore.instance.load();
      final sleep = courses.firstWhere((c) => c.id == 'sleep7');
      await CourseStore.instance.enroll(sleep, now: now);
      expect(CourseStore.instance.active?.id, 'sleep7');
      final progress = CourseStore.instance.of(sleep);
      expect(progress.started, isFalse);
      expect(progress.underway, isTrue);
      expect(progress.isOpen(sleep, 0, now), isTrue);
      expect(openCourseDay(now)?.day, 1);

      final back = CourseProgress.fromJson(progress.toJson());
      expect(back.enrolledAt, progress.enrolledAt);
    });

    test(
      'a new plan replaces a course never begun, not one under way',
      () async {
        await CourseStore.instance.load();
        final sleep = courses.firstWhere((c) => c.id == 'sleep7');
        final stress = courses.firstWhere((c) => c.id == 'stress7');
        final anxiety = courses.firstWhere((c) => c.id == 'anxiety7');
        await CourseStore.instance.enroll(sleep, now: now);
        await CourseStore.instance.enroll(stress, now: now);
        expect(CourseStore.instance.of(sleep).underway, isFalse);

        await CourseStore.instance.completeDay(stress, 0, now: now);
        await CourseStore.instance.enroll(anxiety, now: now);
        expect(CourseStore.instance.of(stress).started, isTrue);
        expect(CourseStore.instance.of(anxiety).underway, isTrue);
      },
    );
  });

  group('every day after onboarding', () {
    test('nudges go out at the practice time until opens say otherwise', () {
      expect(nudgeHour(const [], preferred: 9), 9);
      expect(nudgeHour(const [15], preferred: 20), 20);
      expect(nudgeHour(const [7], preferred: 6), 9);
      // Enough opens to go on: those win.
      expect(nudgeHour(const [12, 13, 14], preferred: 9), 13);
    });

    test('the next step fits the time they have', () {
      final step = chooseNextStep(
        now: now,
        premium: true,
        goals: const {Need.stressed},
        taste: Taste.empty,
        answers: const PlanAnswers(time: TimeBudget.two),
      );
      expect(step, isNotNull);
      expect(TimeBudget.two.fits(step!.item), isTrue, reason: step.item.id);
    });

    test('the next step leaves deep work out on a hard time', () {
      for (final goals in [
        {Need.anxious},
        {Need.angry},
        {Need.panic},
        {Need.reflect},
      ]) {
        final step = chooseNextStep(
          now: now,
          premium: true,
          goals: goals,
          taste: Taste.empty,
          answers: const PlanAnswers(checkin: 'dark_place'),
        );
        if (step == null) continue;
        expect(deepContent.contains(step.item.id), isFalse, reason: '$goals');
      }
    });

    test('a practice reminder only goes on when they asked for one', () async {
      SharedPreferences.setMockInitialValues({});
      final reminders = RemindersService.instance;
      await applyPracticeReminder(
        const PlanAnswers(practiceTime: PracticeTime.evening),
      );
      expect(await reminders.isEnabled(ReminderKind.checkin), isFalse);

      await applyPracticeReminder(
        const PlanAnswers(
          practiceTime: PracticeTime.evening,
          practiceReminder: true,
        ),
      );
      expect(await reminders.isEnabled(ReminderKind.checkin), isTrue);
      expect(
        await reminders.timeOf(ReminderKind.checkin),
        const TimeOfDay(hour: 19, minute: 0),
      );

      // One they set themselves is left alone.
      await reminders.enable(
        ReminderKind.checkin,
        const TimeOfDay(hour: 7, minute: 15),
      );
      await applyPracticeReminder(
        const PlanAnswers(
          practiceTime: PracticeTime.midday,
          practiceReminder: true,
        ),
      );
      expect(
        await reminders.timeOf(ReminderKind.checkin),
        const TimeOfDay(hour: 7, minute: 15),
      );
    });
  });
}
