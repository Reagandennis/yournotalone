/// Where someone's check-ins have been heading over the last week, not
/// just how the latest one went. Suggestions use it: a low or falling week
/// is kept gentle (nothing that digs into what's hard) on the phone and on
/// the Worker, which gets it as `moodTrend`.
library;

import '../home/mood_repository.dart';

enum MoodTrend {
  /// Clearly better than earlier in the week.
  rising,
  steady,

  /// Clearly worse than earlier in the week.
  falling,

  /// Awful or low most of the time.
  low;

  /// Kept gentle: no deep work suggested.
  bool get gentle => this == falling || this == low;
}

/// How far apart, on the 0 (awful) – 4 (great) scale, the latest three
/// check-ins and the ones before them have to be to count as a change.
const trendThreshold = 1.0;

/// The week's trend from [entries] (any order), or null with fewer than
/// three check-ins in the seven days up to [now]: too little to go on.
MoodTrend? moodTrend(List<MoodEntry> entries, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final since = today.subtract(const Duration(days: 6));
  final week = [
    for (final e in entries)
      if (!e.date.isBefore(since) && !e.date.isAfter(today)) e,
  ]..sort((a, b) => b.date.compareTo(a.date));
  if (week.length < 3) return null;

  double mean(Iterable<MoodEntry> xs) =>
      xs.map((e) => e.index).reduce((a, b) => a + b) / xs.length;

  final latest = week.take(3);
  if (latest.every((e) => e.index <= 1) || mean(week) <= 1.0) {
    return MoodTrend.low;
  }
  final earlier = week.skip(3);
  if (earlier.length < 2) return MoodTrend.steady;
  final change = mean(latest) - mean(earlier);
  if (change <= -trendThreshold) return MoodTrend.falling;
  if (change >= trendThreshold) return MoodTrend.rising;
  return MoodTrend.steady;
}
