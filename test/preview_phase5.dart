// Renders the inner screens the phase 5 sweep restyled, light and dark, to
// PNGs for looking at without a device. Not a test: the name keeps it out
// of flutter test's default run. Run with:
//   flutter test test/preview_phase5.dart
// The pictures land in build/phase5/.
import 'package:flutter/widgets.dart';

import 'package:yournotalone/auth/login_screen.dart';
import 'package:yournotalone/care/care_dashboard_screen.dart';
import 'package:yournotalone/care/care_repository.dart';
import 'package:yournotalone/cbt/cbt_screen.dart';
import 'package:yournotalone/cbt/thought_record_screen.dart';
import 'package:yournotalone/courses/course_catalog.dart';
import 'package:yournotalone/courses/course_screen.dart';
import 'package:yournotalone/home/mood_history_screen.dart';
import 'package:yournotalone/home/mood_insights_screen.dart';
import 'package:yournotalone/home/mood_repository.dart';
import 'package:yournotalone/journal/journal_hub_screen.dart';
import 'package:yournotalone/journal/journal_screen.dart';
import 'package:yournotalone/legal/legal_content.dart';
import 'package:yournotalone/legal/legal_screen.dart';
import 'package:yournotalone/meditation/breathing_screen.dart';
import 'package:yournotalone/meditation/meditation_catalog.dart';
import 'package:yournotalone/meditation/meditations_screen.dart';
import 'package:yournotalone/practice/practice_repository.dart';
import 'package:yournotalone/practice/practice_screen.dart';
import 'package:yournotalone/recovery/halt_screen.dart';
import 'package:yournotalone/recovery/milestones_screen.dart';
import 'package:yournotalone/recovery/recovery_repository.dart';
import 'package:yournotalone/recovery/recovery_screen.dart';
import 'package:yournotalone/reminders/reminders_screen.dart';
import 'package:yournotalone/safety_plan/safety_plan_screen.dart';
import 'package:yournotalone/sounds/sounds_screen.dart';
import 'package:yournotalone/support/crisis_screen.dart';
import 'package:yournotalone/support/faq_screen.dart';
import 'package:yournotalone/therapy/therapy_repository.dart';

import 'preview_kit.dart';

final _now = DateTime(2026, 12, 26, 12);

class _Practice extends PracticeRepository {
  @override
  Future<List<PracticeSession>> fetchRecent({int days = 120}) async => [
    for (var i = 0; i < 6; i++)
      PracticeSession(
        kind: i.isEven ? PracticeKind.meditation : PracticeKind.breathing,
        slug: 'Body scan',
        title: i.isEven ? 'Body scan' : 'Ocean breath',
        minutes: i.isEven ? 12 : 3,
        completedAt: _now.subtract(Duration(days: i)),
      ),
  ];
}

class _Moods extends MoodRepository {
  @override
  Future<List<MoodEntry>> fetchHistory({int days = 90}) async => [
    for (var i = 0; i < 21; i++)
      MoodEntry(date: _now.subtract(Duration(days: i)), index: (i * 3) % 5),
  ];
}

class _Recovery extends RecoveryRepository {
  @override
  Future<List<RecoveryHabit>> fetchHabits() async => [
    RecoveryHabit(
      id: 'h',
      name: 'Alcohol',
      dayOne: _now.subtract(const Duration(days: 9)),
      bestStreakDays: 14,
      pledgedToday: false,
    ),
  ];

  @override
  Future<List<CravingLog>> fetchCravings({int days = 90}) async => [
    CravingLog(
      id: 'c',
      intensity: 4,
      trigger: 'Social pressure',
      note: null,
      createdAt: _now,
    ),
  ];
}

const _therapist = TherapistProfile(
  id: 't',
  fullName: 'Tess Mwangi',
  title: 'Counselling psychologist',
  specialties: ['Grief & loss', 'Anxiety & stress'],
  ratingAverage: 4.8,
  ratingCount: 12,
);

final _pending = AdminTherapyRequest(
  request: TherapyRequest(
    id: 'p',
    topic: 'Grief & loss',
    availability: const ['Weekday mornings', 'Weekends'],
    note: 'I lost my father in June and I have not slept properly since.',
    status: 'pending',
    isFreeSession: false,
    scheduledAt: null,
    createdAt: DateTime(2026, 12, 24),
    priceCents: 2000,
    paymentStatus: 'unpaid',
  ),
  clientId: 'c',
  clientName: 'Sam Carter',
  clientEmail: 'sam@example.com',
);

class _Care extends CareRepository {
  @override
  Future<List<AdminTherapyRequest>> listRequests() async => [_pending];

  @override
  Future<List<AdminTherapist>> listTherapists() async => const [
    AdminTherapist(
      profile: _therapist,
      email: 'tess@example.com',
      hasAccount: true,
      upcomingSessions: 3,
      completedSessions: 18,
    ),
  ];
}

void main() {
  renderShots('phase5', {
    'journal_hub': Shot(() => const JournalHubScreen(), at: _now),
    'journal': Shot(() => const JournalScreen(), at: _now),
    'mood_history': Shot(
      () => MoodHistoryScreen(repository: _Moods()),
      at: _now,
      height: 1100,
    ),
    'mood_insights': Shot(
      () => MoodInsightsScreen(
        moods: _Moods(),
        practice: _Practice(),
      ),
      at: _now,
      height: 1100,
    ),
    'meditations': Shot(() => const MeditationsScreen(), height: 1100),
    'breathing': Shot(
      () => BreathingScreen(pattern: breathPatterns.first, practice: _Practice()),
    ),
    'sounds': Shot(() => const SoundsScreen(), height: 1100),
    'practice': Shot(() => PracticeScreen(repository: _Practice()), at: _now),
    'course': Shot(() => CourseScreen(course: courses.first), height: 1100),
    'recovery': Shot(() => const RecoveryScreen(), at: _now, height: 1100),
    'milestones': Shot(() => MilestonesScreen(repository: _Recovery()), at: _now),
    'halt': Shot(() => const HaltScreen()),
    'cbt': Shot(() => const CbtScreen(), height: 1100),
    'thought_record': Shot(() => const ThoughtRecordScreen()),
    'crisis': Shot(() => const CrisisScreen(), height: 1100),
    'safety_plan': Shot(() => const SafetyPlanScreen()),
    'faq': Shot(() => const FaqScreen(), height: 1100),
    'legal': Shot(() => LegalScreen(doc: privacyPolicy)),
    'reminders': Shot(() => const RemindersScreen(), height: 1100),
    'login': Shot(() => const LoginScreen()),
    'care_dashboard': Shot(() => CareDashboardScreen(repository: _Care()), at: _now),
    // The same screens where they are hardest to fit.
    'journal_hub_large_text_small_phone': Shot(
      () => const JournalHubScreen(),
      width: 360,
      height: 640,
      textScale: 1.3,
    ),
    'recovery_german': Shot(
      () => const RecoveryScreen(),
      at: _now,
      height: 1100,
      locale: const Locale('de'),
    ),
    'crisis_french': Shot(
      () => const CrisisScreen(),
      height: 1100,
      locale: const Locale('fr'),
    ),
    'meditations_ipad': Shot(
      () => const MeditationsScreen(),
      width: 834,
      height: 1194,
    ),
    'sounds_spanish': Shot(
      () => const SoundsScreen(),
      locale: const Locale('es'),
    ),
  });
}
