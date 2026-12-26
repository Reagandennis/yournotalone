// Renders the screens the pillars live on, light and dark, to PNGs for
// looking at without a device. Not a test: the name keeps it out of flutter
// test's default run. Run with:
//   flutter test test/preview_headspace.dart
// The pictures land in build/headspace/.
import 'package:flutter/material.dart';

import 'package:yournotalone/auth/intro_screen.dart';
import 'package:yournotalone/auth/login_screen.dart';
import 'package:yournotalone/auth/signup_screen.dart';
import 'package:yournotalone/design/tokens.dart';
import 'package:yournotalone/explore/pillar_pages.dart';
import 'package:yournotalone/explore/pillar_screen.dart';
import 'package:yournotalone/home/explore_tab.dart';
import 'package:yournotalone/home/home_tab.dart';
import 'package:yournotalone/home/mood_history_screen.dart';
import 'package:yournotalone/home/mood_repository.dart';
import 'package:yournotalone/home/you_tab.dart';
import 'package:yournotalone/onboarding/checkin_screen.dart';
import 'package:yournotalone/practice/practice_repository.dart';
import 'package:yournotalone/practice/practice_screen.dart';
import 'package:yournotalone/privacy/app_lock.dart';
import 'package:yournotalone/privacy/lock_screens.dart';
import 'package:yournotalone/splash_screen.dart';

import 'preview_kit.dart';

class _Practice extends PracticeRepository {
  @override
  Future<List<PracticeSession>> fetchRecent({int days = 120}) async => const [];
}

class _Moods extends MoodRepository {
  _Moods([this.today]);

  final int? today;

  @override
  Future<int?> fetchTodayMoodIndex() async => today;

  @override
  Future<List<MoodEntry>> fetchHistory({int days = 90}) async => const [];

  @override
  Future<void> saveMood(int index) async {}
}

Widget _today([int? mood]) => inShell(
  HomeTab(
    practice: _Practice(),
    mood: _Moods(mood),
    therapyRequests: () async => const [],
  ),
  0,
);

Widget _splash() => const SplashScreen(next: SizedBox.shrink());

Widget _locked() => LockGate(
  lock: AppLock.forTest(authenticator: (_) async => LockCheck.failed)
    ..debugSet(enabled: true, unlocked: false),
  child: const SizedBox.shrink(),
);

void main() {
  final now = DateTime.now();
  DateTime at(int hour) => DateTime(now.year, now.month, now.day, hour);

  renderShots('headspace', {
    'welcome': const Shot(IntroScreen.new),
    'welcome_se': const Shot(IntroScreen.new, width: 375, height: 667),
    'welcome_small_large_text': const Shot(
      IntroScreen.new,
      width: 320,
      height: 568,
      textScale: 1.3,
    ),
    'welcome_german': const Shot(IntroScreen.new, locale: Locale('de')),
    'welcome_tablet': const Shot(IntroScreen.new, width: 1024, height: 1366),
    'today_morning': Shot(_today, at: at(9)),
    'today_checked_in': Shot(() => _today(3), at: at(9)),
    'today_low': Shot(() => _today(1), at: at(14)),
    'today_evening': Shot(_today, at: at(19)),
    'today_night': Shot(_today, at: at(3)),
    'today_small_large_text': Shot(
      _today,
      at: at(14),
      width: 320,
      height: 800,
      textScale: 1.3,
    ),
    'today_tablet': Shot(_today, at: at(9), width: 1024, height: 1100),
    'explore': Shot(() => inShell(const ExploreTab(), 1)),
    'explore_small_large_text': Shot(
      () => inShell(const ExploreTab(), 1),
      width: 320,
      height: 1100,
      textScale: 1.3,
    ),
    'explore_tablet': Shot(
      () => inShell(const ExploreTab(), 1),
      width: 1024,
      height: 900,
    ),
    // The rest of the app: each page top on a phone is in the phase
    // previews; here is where it is tight, or very wide.
    'splash_early': const Shot(_splash, settle: Duration(milliseconds: 750)),
    'splash_done': const Shot(_splash),
    'splash_tablet': const Shot(_splash, width: 1024, height: 1366),
    'pillar_small_large_text': Shot(
      () => PillarScreen(page: pageOf(Pillar.journal)),
      width: 320,
      height: 800,
      textScale: 1.3,
    ),
    'pillar_german': Shot(
      () => PillarScreen(page: pageOf(Pillar.wellbeing)),
      locale: const Locale('de'),
    ),
    'pillar_tablet': Shot(
      () => PillarScreen(page: pageOf(Pillar.meditate)),
      width: 1024,
      height: 1000,
    ),
    'you_small_large_text': Shot(
      () => inShell(YouTab(practice: _Practice(), mood: _Moods()), 3),
      width: 320,
      height: 700,
      textScale: 1.3,
    ),
    'you_tablet': Shot(
      () => inShell(YouTab(practice: _Practice(), mood: _Moods()), 3),
      width: 1024,
      height: 900,
    ),
    'signup_small_large_text': const Shot(
      SignupScreen.new,
      width: 320,
      height: 700,
      textScale: 1.3,
    ),
    'login_tablet': const Shot(LoginScreen.new, width: 1024, height: 1100),
    'checkin_small_large_text': const Shot(
      CheckinScreen.new,
      width: 320,
      height: 700,
      textScale: 1.3,
    ),
    'checkin_german': const Shot(CheckinScreen.new, locale: Locale('de')),
    'checkin_tablet': const Shot(CheckinScreen.new, width: 1024, height: 1100),
    'locked': const Shot(_locked),
    'empty_practice': Shot(() => PracticeScreen(repository: _Practice())),
    'empty_moods': Shot(() => MoodHistoryScreen(repository: _Moods())),
  });
}
