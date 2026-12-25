import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yournotalone/account/local_data.dart';
import 'package:yournotalone/brand.dart';
import 'package:yournotalone/design/pillars_mark.dart';
import 'package:yournotalone/privacy/app_lock.dart';
import 'package:yournotalone/privacy/lock_screens.dart';

/// A phone whose owner check answers [answer], counting the asks.
class FakeOwnerCheck {
  FakeOwnerCheck(this.answer);

  LockCheck answer;
  final reasons = <String>[];

  Future<LockCheck> call(String reason) async {
    reasons.add(reason);
    return answer;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('shouldRelock', () {
    final left = DateTime(2026, 12, 11, 9);

    test('never without having left', () {
      expect(
        shouldRelock(
          backgroundedAt: null,
          now: left,
          after: RelockAfter.immediately,
        ),
        isFalse,
      );
    });

    test('immediately means any time away', () {
      expect(
        shouldRelock(
          backgroundedAt: left,
          now: left,
          after: RelockAfter.immediately,
        ),
        isTrue,
      );
    });

    test('a minute means a minute', () {
      expect(
        shouldRelock(
          backgroundedAt: left,
          now: left.add(const Duration(seconds: 59)),
          after: RelockAfter.oneMinute,
        ),
        isFalse,
      );
      expect(
        shouldRelock(
          backgroundedAt: left,
          now: left.add(const Duration(minutes: 1)),
          after: RelockAfter.oneMinute,
        ),
        isTrue,
      );
    });

    test('a clock moved back does not lock', () {
      expect(
        shouldRelock(
          backgroundedAt: left,
          now: left.subtract(const Duration(hours: 1)),
          after: RelockAfter.fifteenMinutes,
        ),
        isFalse,
      );
    });
  });

  group('AppLock', () {
    late FakeOwnerCheck owner;
    late DateTime now;
    late AppLock lock;

    setUp(() async {
      owner = FakeOwnerCheck(LockCheck.passed);
      now = DateTime(2026, 12, 11, 9);
      lock = AppLock.forTest(authenticator: owner.call, now: () => now);
      await lock.load();
    });

    test('is off until turned on', () {
      expect(lock.enabled, isFalse);
      expect(lock.locked, isFalse);
    });

    test('turning it on asks the phone first, and starts unlocked',
        () async {
      expect(await lock.enable('on'), LockCheck.passed);
      expect(owner.reasons, ['on']);
      expect(lock.enabled, isTrue);
      expect(lock.locked, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AppLock.enabledKey), isTrue);
    });

    test('a phone with no screen lock cannot turn it on', () async {
      owner.answer = LockCheck.unavailable;
      expect(await lock.enable('on'), LockCheck.unavailable);
      expect(lock.enabled, isFalse);
    });

    test('a cancelled check leaves it off', () async {
      owner.answer = LockCheck.failed;
      expect(await lock.enable('on'), LockCheck.failed);
      expect(lock.enabled, isFalse);
    });

    test('it is locked again at the next launch', () async {
      await lock.enable('on');
      await lock.load();
      expect(lock.locked, isTrue);
    });

    test('unlocking needs the owner', () async {
      await lock.enable('on');
      await lock.load();
      owner.answer = LockCheck.failed;
      expect(await lock.unlock('in'), LockCheck.failed);
      expect(lock.locked, isTrue);
      owner.answer = LockCheck.passed;
      expect(await lock.unlock('in'), LockCheck.passed);
      expect(lock.locked, isFalse);
    });

    test('turning it off needs the owner too', () async {
      await lock.enable('on');
      owner.answer = LockCheck.failed;
      expect(await lock.disable('off'), LockCheck.failed);
      expect(lock.enabled, isTrue);
      owner.answer = LockCheck.passed;
      expect(await lock.disable('off'), LockCheck.passed);
      expect(lock.enabled, isFalse);
    });

    test('a screen lock removed later does not shut someone out for good',
        () async {
      await lock.enable('on');
      await lock.load();
      owner.answer = LockCheck.unavailable;
      expect(await lock.unlock('in'), LockCheck.unavailable);
      expect(lock.locked, isFalse);
      expect(lock.enabled, isFalse);
    });

    test('locks again after the chosen time away, not before', () async {
      await lock.enable('on');
      await lock.setRelockAfter(RelockAfter.oneMinute);

      lock.didChangeAppLifecycleState(AppLifecycleState.inactive);
      expect(lock.obscured, isTrue, reason: 'covered for the app switcher');
      lock.didChangeAppLifecycleState(AppLifecycleState.hidden);
      lock.didChangeAppLifecycleState(AppLifecycleState.paused);
      now = now.add(const Duration(seconds: 30));
      lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(lock.locked, isFalse);
      expect(lock.obscured, isFalse);

      lock.didChangeAppLifecycleState(AppLifecycleState.hidden);
      now = now.add(const Duration(minutes: 2));
      lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(lock.locked, isTrue);
    });

    test('nothing is covered while the lock is off', () {
      lock.didChangeAppLifecycleState(AppLifecycleState.inactive);
      expect(lock.obscured, isFalse);
    });

    test('signing out forgets the unlock', () async {
      await lock.enable('on');
      lock.signedOut();
      expect(lock.enabled, isFalse);
      expect(lock.locked, isFalse);
    });
  });

  test('the setting is one person\'s, kept apart per account', () {
    expect(LocalData.isPersonal(AppLock.enabledKey), isTrue);
    expect(LocalData.isPersonal(AppLock.relockKey), isTrue);
  });

  group('LockGate', () {
    Widget wrap(Widget child) =>
        MaterialApp(theme: buildAppTheme(), home: child);

    testWidgets('shows the page only once unlocked', (tester) async {
      final owner = FakeOwnerCheck(LockCheck.failed);
      final lock = AppLock.forTest(authenticator: owner.call);
      lock.debugSet(enabled: true, unlocked: false);

      await tester.pumpWidget(
        wrap(LockGate(lock: lock, child: const Text('Dear diary'))),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dear diary'), findsNothing);
      expect(find.text('Your journal and moods are locked'), findsOneWidget);
      // It asked on its own as soon as it appeared.
      expect(owner.reasons, ['Unlock your journal and mood history']);

      owner.answer = LockCheck.passed;
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();
      expect(find.text('Dear diary'), findsOneWidget);
    });

    testWidgets('lets everything through while the lock is off',
        (tester) async {
      final lock = AppLock.forTest(
        authenticator: FakeOwnerCheck(LockCheck.passed).call,
      );
      await tester.pumpWidget(
        wrap(LockGate(lock: lock, child: const Text('Dear diary'))),
      );
      expect(find.text('Dear diary'), findsOneWidget);
    });

    testWidgets('the app switcher sees the logo, not the page',
        (tester) async {
      final lock = AppLock.instance;
      lock.debugSet(enabled: true, unlocked: true);
      addTearDown(() => lock.debugSet(enabled: false, unlocked: false));
      await tester.pumpWidget(
        wrap(const PrivacyCover(child: Text('Dear diary'))),
      );
      expect(find.byType(PillarsMark), findsNothing);

      lock.didChangeAppLifecycleState(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.byType(PillarsMark), findsOneWidget);

      lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byType(PillarsMark), findsNothing);
    });

    testWidgets('settings: a phone without a screen lock is told why',
        (tester) async {
      final lock = AppLock.forTest(
        authenticator: FakeOwnerCheck(LockCheck.unavailable).call,
      );
      await tester.pumpWidget(wrap(AppLockScreen(lock: lock)));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('Set a screen lock first'), findsOneWidget);
      expect(lock.enabled, isFalse);
    });

    testWidgets('settings: on, then a choice of when to lock again',
        (tester) async {
      final lock = AppLock.forTest(
        authenticator: FakeOwnerCheck(LockCheck.passed).call,
      );
      await tester.pumpWidget(wrap(AppLockScreen(lock: lock)));
      expect(find.text('Lock again'), findsNothing);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(lock.enabled, isTrue);
      expect(find.text('Lock again'), findsOneWidget);
      await tester.tap(find.text('As soon as I leave the app'));
      await tester.pumpAndSettle();
      expect(lock.relockAfter, RelockAfter.immediately);
    });
  });
}
