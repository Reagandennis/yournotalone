import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yournotalone/account/local_data.dart';
import 'package:yournotalone/engagement/review_prompt.dart';
import 'package:yournotalone/engagement/store_review.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('shouldAskForReview', () {
    final firstSeen = DateTime(2026, 12, 1, 9);
    final later = firstSeen.add(const Duration(days: 10));

    bool ask({
      DateTime? now,
      int good = 3,
      int asks = 0,
      DateTime? lastAsked,
      DateTime? lastHard,
    }) => shouldAskForReview(
      now: now ?? later,
      firstSeen: firstSeen,
      goodMoments: good,
      asks: asks,
      lastAsked: lastAsked,
      lastHard: lastHard,
    );

    test('after a few good moments, once settled in', () {
      expect(ask(), isTrue);
    });

    test('not in the first days', () {
      expect(ask(now: firstSeen.add(const Duration(days: 3))), isFalse);
    });

    test('not before enough has gone well', () {
      expect(ask(good: 2), isFalse);
    });

    test('not within days of a hard moment', () {
      expect(ask(lastHard: later.subtract(const Duration(days: 1))), isFalse);
      expect(ask(lastHard: later.subtract(const Duration(days: 4))), isTrue);
    });

    test('at most every four months, and three times in all', () {
      expect(ask(lastAsked: later.subtract(const Duration(days: 30))), isFalse);
      expect(ask(lastAsked: later.subtract(const Duration(days: 121))), isTrue);
      expect(ask(asks: 3), isFalse);
    });
  });

  group('ReviewPrompt', () {
    late DateTime now;
    late int requests;
    late ReviewPrompt prompt;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      now = DateTime(2026, 12, 1, 9);
      requests = 0;
      prompt = ReviewPrompt.forTest(
        request: () async => requests++,
        now: () => now,
      );
      await prompt.noteOpened();
    });

    test(
      'asks at the third good moment once settled in, then not again',
      () async {
        now = now.add(const Duration(days: 5));
        expect(await prompt.goodMoment(GoodMoment.feltBetter), isFalse);
        expect(await prompt.goodMoment(GoodMoment.feltBetter), isFalse);
        expect(await prompt.goodMoment(GoodMoment.goodSession), isTrue);
        expect(requests, 1);
        expect(await prompt.goodMoment(GoodMoment.feltBetter), isFalse);
        expect(requests, 1);
      },
    );

    test('a good check-in counts but is never itself the moment', () async {
      now = now.add(const Duration(days: 5));
      for (var i = 0; i < 5; i++) {
        expect(await prompt.goodMoment(GoodMoment.goodCheckIn), isFalse);
      }
      expect(requests, 0);
      expect(await prompt.goodMoment(GoodMoment.feltBetter), isTrue);
    });

    test('a hard moment keeps it quiet', () async {
      now = now.add(const Duration(days: 5));
      await prompt.goodMoment(GoodMoment.goodCheckIn);
      await prompt.goodMoment(GoodMoment.goodCheckIn);
      await prompt.noteHardMoment();
      expect(await prompt.goodMoment(GoodMoment.feltBetter), isFalse);
      now = now.add(const Duration(days: 4));
      expect(await prompt.goodMoment(GoodMoment.feltBetter), isTrue);
    });

    test('nothing happens where the store has no sheet', () async {
      final unavailable = ReviewPrompt.forTest(
        request: () async => requests++,
        available: () async => false,
        now: () => now.add(const Duration(days: 30)),
      );
      for (var i = 0; i < 4; i++) {
        await unavailable.goodMoment(GoodMoment.feltBetter);
      }
      expect(requests, 0);
    });
  });

  test('"Rate the app" goes to the write-a-review page, or Play', () {
    expect(
      StoreReview.storePages(ios: true).single.toString(),
      'https://apps.apple.com/app/id6817309694?action=write-review',
    );
    expect(StoreReview.storePages(ios: false).map((u) => u.scheme), [
      'market',
      'https',
    ]);
    expect(
      StoreReview.storePages(ios: false).first.queryParameters['id'],
      'com.techgetafrica.yournotalone',
    );
  });

  test('the counts belong to the phone, not an account', () {
    expect(LocalData.isPersonal('review.good_moments'), isFalse);
  });
}
