// Renders the Phase 3 screens (Therapy in its states, You, My plan and
// Settings), light and dark, to PNGs for looking at without a device. Not
// a test: the name keeps it out of flutter test's default run. Run with:
//   flutter test test/preview_phase3.dart
// The pictures land in build/phase3/.
import 'package:flutter/material.dart';

import 'package:yournotalone/care/care_repository.dart';
import 'package:yournotalone/home/mood_repository.dart';
import 'package:yournotalone/home/my_plan_screen.dart';
import 'package:yournotalone/home/settings_tab.dart';
import 'package:yournotalone/home/you_tab.dart';
import 'package:yournotalone/practice/practice_repository.dart';
import 'package:yournotalone/therapy/country_signals.dart';
import 'package:yournotalone/therapy/therapy_repository.dart';
import 'package:yournotalone/therapy/therapy_screen.dart';

import 'preview_kit.dart';

final _now = DateTime(2026, 12, 26, 12);
final _start = _now.add(const Duration(days: 2, hours: 3));

TherapyRequest _request({
  String id = 'r1',
  String status = 'confirmed',
  String payment = 'unpaid',
  String? summary,
}) {
  final draft = status == 'awaiting_payment';
  final matched = !draft && status != 'pending';
  final done = status == 'completed';
  return TherapyRequest(
    id: id,
    topic: 'Anxiety & stress',
    availability: const ['Weekday evenings', 'Weekends'],
    note: null,
    status: status,
    isFreeSession: false,
    scheduledAt: matched
        ? (done ? _now.subtract(const Duration(days: 9)) : _start)
        : null,
    createdAt: _now.subtract(Duration(days: done ? 12 : 1)),
    submittedAt: draft ? null : _now.subtract(Duration(days: done ? 12 : 1)),
    therapistId: matched ? 't1' : null,
    priceCents: 2000,
    paymentStatus: payment,
    clientSummary: summary,
  );
}

const _therapist = TherapistProfile(
  id: 't1',
  fullName: 'Tess Mwangi',
  title: 'Counselling psychologist',
  specialties: ['Anxiety & stress'],
  ratingAverage: 4.5,
  ratingCount: 6,
);

class _Therapy extends TherapyRepository {
  _Therapy(this.requests, {this.country = 'KE', this.asked = false});

  final List<TherapyRequest> requests;
  final String country;
  final bool asked;

  @override
  bool get wantsCardNotice => asked;

  @override
  Future<void> askForCardNotice(String? country) async {}

  @override
  Future<List<TherapyRequest>> fetchRequests() async => requests;

  TherapyPriceQuote get _quote => switch (country) {
    'GB' => const TherapyPriceQuote(
      country: 'GB',
      canChange: false,
      currency: 'GBP',
      priceMinor: 4500,
      chargeCurrency: 'KES',
      chargeMinor: 760000,
      source: 'zone',
    ),
    _ => const TherapyPriceQuote(
      country: 'KE',
      canChange: false,
      currency: 'KES',
      priceMinor: 260000,
      chargeCurrency: 'KES',
      chargeMinor: 260000,
      source: 'sim',
    ),
  };

  @override
  Future<TherapyPriceQuote> fetchPriceQuote() async => _quote;

  @override
  Future<TherapyPriceQuote> detectPriceCountry(CountrySignals signals) async =>
      _quote;

  @override
  Future<Map<String, TherapistProfile>> fetchTherapists(
    Iterable<String> ids,
  ) async => const {'t1': _therapist};

  @override
  Future<Map<String, int>> fetchMyRatings() async => const {'old': 5};
}

class _Practice extends PracticeRepository {
  @override
  Future<List<PracticeSession>> fetchRecent({int days = 120}) async => [
    for (final (ago, minutes) in [(0, 10.0), (1, 8.0), (3, 5.0)])
      PracticeSession(
        kind: PracticeKind.meditation,
        slug: 'Body scan',
        title: 'Body scan',
        minutes: minutes,
        completedAt: _now.subtract(Duration(days: ago)),
      ),
  ];
}

class _Moods extends MoodRepository {
  @override
  Future<int?> fetchTodayMoodIndex() async => 3;

  @override
  Future<List<MoodEntry>> fetchHistory({int days = 90}) async => [
    for (final (ago, mood) in [(0, 3), (1, 3), (2, 2), (4, 1), (5, 3)])
      MoodEntry(date: _now.subtract(Duration(days: ago)), index: mood),
  ];

  @override
  Future<void> saveMood(int index) async {}
}

Widget _therapy(_Therapy repository) => inShell(
  TherapyScreen(
    embedded: true,
    repository: repository,
    clock: () => _now,
    readCountrySignals: () async =>
        const CountrySignals(region: 'KE', platform: 'ios'),
  ),
  2,
);

void main() {
  final past = _request(
    id: 'old',
    status: 'completed',
    payment: 'paid',
    summary: 'We talked through the week.',
  );
  renderShots('phase3', {
    'therapy_first': Shot(() => _therapy(_Therapy([])), height: 1650, at: _now),
    'therapy_card_soon': Shot(
      () => _therapy(_Therapy([], country: 'GB')),
      height: 1750,
      at: _now,
    ),
    'therapy_card_asked': Shot(
      () => _therapy(_Therapy([], country: 'GB', asked: true)),
      height: 1000,
      at: _now,
    ),
    'therapy_requested': Shot(
      () => _therapy(_Therapy([_request(status: 'pending', payment: 'paid')])),
      height: 1000,
      at: _now,
    ),
    'therapy_matched': Shot(
      () => _therapy(_Therapy([_request()])),
      height: 1250,
      at: _now,
    ),
    'therapy_scheduled': Shot(
      () => _therapy(_Therapy([_request(payment: 'paid'), past])),
      height: 1350,
      at: _now,
    ),
    'therapy_returning': Shot(
      () => _therapy(_Therapy([past])),
      height: 1400,
      at: _now,
    ),
    'you': Shot(
      () => inShell(
        YouTab(
          practice: _Practice(),
          mood: _Moods(),
          roles: () async => const CareRoles(isAdmin: true, therapistId: 't1'),
        ),
        3,
      ),
      height: 2000,
      at: _now,
    ),
    'my_plan': Shot(() => const MyPlanScreen(), height: 1000),
    'settings': Shot(() => const SettingsScreen(), height: 1300),
  });
}
