import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yournotalone/discover/content_index.dart';
import 'package:yournotalone/discover/content_tags.dart';
import 'package:yournotalone/discover/goals.dart';
import 'package:yournotalone/discover/mood_trend.dart';
import 'package:yournotalone/discover/recommendations.dart';
import 'package:yournotalone/discover/recs_cohort.dart';
import 'package:yournotalone/discover/taste_store.dart';
import 'package:yournotalone/discover/usage_store.dart';
import 'package:yournotalone/engagement/engagement.dart';
import 'package:yournotalone/engagement/next_step.dart';
import 'package:yournotalone/home/mood_repository.dart';
import 'package:yournotalone/onboarding/first_week_plan.dart';
import 'package:yournotalone/onboarding/plan_answers.dart';

ContentItem _item(
  String title, {
  ContentKind kind = ContentKind.meditation,
  Set<Need> needs = const {Need.stressed},
  bool premium = false,
  int? minutes = 5,
}) => ContentItem(
  kind: kind,
  title: title,
  blurb: '',
  icon: Icons.abc,
  accent: Colors.black,
  premium: premium,
  open: (_) {},
  minutes: minutes,
  needs: needs,
);

void main() {
  // A Wednesday afternoon.
  final now = DateTime(2026, 11, 25, 15);

  List<MoodEntry> week(List<int> newestFirst) => [
    for (final (i, mood) in newestFirst.indexed)
      MoodEntry(date: DateTime(now.year, now.month, now.day - i), index: mood),
  ];

  group('mood trend', () {
    test('needs three check-ins in the week', () {
      expect(moodTrend(week([0, 0]), now), isNull);
      expect(moodTrend(const [], now), isNull);
    });

    test('three awful or low in a row is a low week', () {
      expect(moodTrend(week([1, 0, 1, 4, 4]), now), MoodTrend.low);
      expect(MoodTrend.low.gentle, isTrue);
    });

    test('clearly worse than earlier in the week is falling', () {
      expect(moodTrend(week([2, 1, 2, 4, 4, 3]), now), MoodTrend.falling);
      expect(MoodTrend.falling.gentle, isTrue);
    });

    test('clearly better is rising, and small changes are steady', () {
      expect(moodTrend(week([4, 3, 4, 1, 2, 2]), now), MoodTrend.rising);
      expect(moodTrend(week([3, 2, 3, 3, 2]), now), MoodTrend.steady);
      expect(MoodTrend.rising.gentle, isFalse);
    });

    test('only the last seven days count', () {
      final old = [
        for (var i = 8; i < 12; i++)
          MoodEntry(date: DateTime(now.year, now.month, now.day - i), index: 0),
      ];
      expect(moodTrend(old, now), isNull);
      expect(
        moodTrend([
          ...week([3, 3, 3]),
          ...old,
        ], now),
        MoodTrend.steady,
      );
    });
  });

  group('recommendations holdout', () {
    final ids = [for (var i = 0; i < 20000; i++) 'user-$i'];

    test('is stable and about one in ten', () {
      expect(isRecommendationsHoldout('abc'), isRecommendationsHoldout('abc'));
      final share = ids.where(isRecommendationsHoldout).length / ids.length;
      expect(share, inInclusiveRange(0.08, 0.12));
    });

    test('is independent of the engagement holdout', () {
      final both = ids
          .where(
            (id) => isRecommendationsHoldout(id) && isEngagementHoldout(id),
          )
          .length;
      // Independent groups overlap about 1% (10% of 10%), not 10%.
      expect(both / ids.length, lessThan(0.03));
    });

    test('nobody signed in gets personal suggestions', () {
      expect(personaliseSuggestions(), isTrue);
    });
  });

  group('abandoned sessions', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));
    final store = UsageStore.instance;
    final calm = _item('Calm');

    test('a timed practice started and not finished counts', () async {
      await store.noteStarted(calm, now: now);
      expect(
        await store.abandoned(now: now.add(const Duration(hours: 1))),
        isEmpty,
      );
      expect(await store.abandoned(now: now.add(const Duration(hours: 3))), {
        'meditation:Calm': 1,
      });
    });

    test('finishing it clears it', () async {
      await store.noteStarted(calm, now: now);
      await store.noteFinished('meditation', 'Calm');
      expect(
        await store.abandoned(now: now.add(const Duration(hours: 3))),
        isEmpty,
      );
    });

    test('tools and lessons have no end, so they never count', () async {
      await store.noteStarted(_item('Plan', kind: ContentKind.tool), now: now);
      await store.noteStarted(
        _item('Read', kind: ContentKind.lesson),
        now: now,
      );
      expect(
        await store.abandoned(now: now.add(const Duration(hours: 3))),
        isEmpty,
      );
    });

    test('after two weeks it no longer counts', () async {
      await store.noteStarted(calm, now: now);
      expect(
        await store.abandoned(now: now.add(const Duration(days: 15))),
        isEmpty,
      );
    });

    test('puts the item further back', () {
      final a = _item('A');
      final b = _item('B');
      List<String> order(Map<String, int> abandoned) => [
        for (final i in recommend(
          needs: const {Need.stressed},
          count: 2,
          now: now,
          premium: true,
          from: [a, b],
          taste: Taste.empty,
          abandoned: abandoned,
        ))
          i.title,
      ];
      final plain = order(const {});
      final first = plain.first;
      expect(order({'meditation:$first': 2}).first, isNot(first));
    });
  });

  group('format and experience', () {
    test('listening lifts audio, doing lifts tools, a mix changes nothing', () {
      final listen = answerBoost(
        const PlanAnswers(format: PracticeFormat.listen),
      );
      expect(listen[ContentKind.meditation], greaterThan(0));
      expect(listen[ContentKind.tool], isNull);
      final doing = answerBoost(
        const PlanAnswers(format: PracticeFormat.doing),
      );
      expect(doing[ContentKind.tool], greaterThan(0));
      expect(doing[ContentKind.sound], isNull);
      expect(
        answerBoost(const PlanAnswers(format: PracticeFormat.mix)),
        isEmpty,
      );
    });

    test('the format round-trips through the profile', () {
      final back = PlanAnswers.fromMetadata(
        const PlanAnswers(format: PracticeFormat.doing).routineMetadata(),
      );
      expect(back.format, PracticeFormat.doing);
      expect(PracticeFormat.doing.key, 'do');
    });

    test('the holdout keeps only the check-in', () {
      const a = PlanAnswers(
        checkin: 'struggling',
        time: TimeBudget.two,
        format: PracticeFormat.listen,
        experience: Experience.practised,
      );
      final safe = a.safetyOnly;
      expect(safe.hardTime, isTrue);
      expect(safe.time, isNull);
      expect(safe.format, isNull);
      expect(safe.experience, isNull);
    });
  });

  group('next step', () {
    test('a low or falling week leaves deep work out', () {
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
          trend: MoodTrend.falling,
        );
        if (step == null) continue;
        expect(deepContent.contains(step.item.id), isFalse, reason: '$goals');
      }
    });

    test('the holdout is not steered by goals', () {
      final step = chooseNextStep(
        now: now,
        premium: true,
        goals: const {Need.sleep},
        taste: Taste.empty,
        personalise: false,
      );
      expect(step?.reason, isNot(NextStepReason.goals));
    });
  });

  group('Worker request', () {
    RecommendationRequest request({
      PlanAnswers answers = PlanAnswers.none,
      MoodTrend? trend,
      Map<String, int> abandoned = const {},
      bool personalise = true,
    }) => RecommendationRequest(
      now: now,
      answers: answers,
      trend: trend,
      abandoned: abandoned,
      personalise: personalise,
    );

    test('carries the answers, trend, abandoned sessions and cohort', () {
      final json = request(
        answers: const PlanAnswers(
          checkin: 'stressed',
          time: TimeBudget.five,
          experience: Experience.practised,
          format: PracticeFormat.listen,
        ),
        trend: MoodTrend.falling,
        abandoned: const {'meditation:Calm': 2},
        personalise: false,
      ).toJson();
      expect(json['timeBudget'], 5);
      expect(json['experience'], 'practised');
      expect(json['format'], 'listen');
      expect(json['checkin'], 'stressed');
      expect(json['moodTrend'], 'falling');
      expect(json['abandoned'], {'meditation:Calm': 2});
      expect(json['personalise'], isFalse);
    });

    test('is gentle on a hard week, a hard answer, or for someone new', () {
      expect(request().gentle, isFalse);
      expect(request(trend: MoodTrend.low).gentle, isTrue);
      expect(
        request(answers: const PlanAnswers(checkin: 'dark_place')).gentle,
        isTrue,
      );
      expect(
        request(
          answers: const PlanAnswers(experience: Experience.newcomer),
        ).gentle,
        isTrue,
      );
    });

    test('a new trend or cohort is a new answer, not a cached one', () {
      expect(request().cacheKey, isNot(request(trend: MoodTrend.low).cacheKey));
      expect(request().cacheKey, isNot(request(personalise: false).cacheKey));
    });
  });

  group('needs on offer', () {
    test('a need with no content is not offered', () {
      expect(needOffered(Need.motivation, const []), isFalse);
      expect(
        needOffered(Need.motivation, [
          _item('One small thing', needs: const {Need.motivation}),
        ]),
        isTrue,
      );
    });

    test('motivation is a goal people can pick once there is content', () {
      expect(goalChoices, contains(Need.motivation));
      expect(
        contentTags['tool:One small thing']?.needs,
        contains(Need.motivation),
      );
    });
  });

  group('first week plan', () {
    test('starts with a free session for the top need when there is one', () {
      final calmFree = _item('Panic calm', needs: const {Need.panic});
      final lockedPanic = _item(
        'Panic reset',
        needs: const {Need.panic},
        premium: true,
      );
      final focusFree = _item('Deep focus', needs: const {Need.focus});
      final plan = buildFirstWeekPlan(
        const PlanAnswers(checkin: 'steady', goals: [Need.panic, Need.focus]),
        now: now,
        from: [lockedPanic, focusFree, calmFree],
        courseList: const [],
      );
      expect(plan.first?.title, 'Panic calm');
    });
  });
}
