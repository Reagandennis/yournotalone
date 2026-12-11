import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_navigation.dart';
import '../therapy/call_screen.dart';
import 'store_review.dart';

/// The good moments that may lead to the store's own "Enjoying the app?"
/// sheet.
enum GoodMoment {
  /// A Good or Great check-in. Counted, but never itself the moment to
  /// ask: the check-in has its own thank-you and, for some, an offer.
  goodCheckIn,

  /// "Better" after a meditation, breathing or a sound.
  feltBetter,

  /// Four or five stars for a therapy session.
  goodSession,
}

/// How long after the first open before the app may ask, how many good
/// moments first, how long a hard moment keeps it quiet, and how long
/// between asks.
const reviewMinAge = Duration(days: 4);
const reviewMinGoodMoments = 3;
const reviewQuietAfterHard = Duration(days: 3);
const reviewMinGap = Duration(days: 120);
const reviewMaxAsks = 3;

/// Whether now is a fair moment to show the review sheet.
///
/// Only after something went well, never in someone's first days, never
/// within days of a hard check-in, the crisis page or a session that left
/// them worse, and rarely: once every four months at most, three times in
/// all. Apple and Google cap it too, and may not show it even when asked.
bool shouldAskForReview({
  required DateTime now,
  required DateTime firstSeen,
  required int goodMoments,
  required int asks,
  DateTime? lastAsked,
  DateTime? lastHard,
}) {
  if (now.difference(firstSeen) < reviewMinAge) return false;
  if (goodMoments < reviewMinGoodMoments) return false;
  if (asks >= reviewMaxAsks) return false;
  if (lastAsked != null && now.difference(lastAsked) < reviewMinGap) {
    return false;
  }
  if (lastHard != null && now.difference(lastHard) < reviewQuietAfterHard) {
    return false;
  }
  return true;
}

/// Asks for a store rating at a good moment, and at no other.
///
/// The counts are the phone's, not the account's: the store review belongs
/// to whoever's signed in to the store on this phone.
class ReviewPrompt {
  ReviewPrompt._({
    Future<void> Function()? request,
    Future<bool> Function()? available,
    DateTime Function()? now,
    Duration? delay,
  }) : _request = request ?? StoreReview.request,
       _available = available ?? StoreReview.isAvailable,
       _now = now ?? DateTime.now,
       _delay = delay ?? const Duration(milliseconds: 1400);

  static final instance = ReviewPrompt._();

  @visibleForTesting
  factory ReviewPrompt.forTest({
    required Future<void> Function() request,
    Future<bool> Function()? available,
    DateTime Function()? now,
  }) => ReviewPrompt._(
    request: request,
    available: available ?? () async => true,
    now: now,
    delay: Duration.zero,
  );

  static const _firstSeenKey = 'review.first_seen';
  static const _goodKey = 'review.good_moments';
  static const _asksKey = 'review.asks';
  static const _lastAskedKey = 'review.last_asked';
  static const _lastHardKey = 'review.last_hard';

  final Future<void> Function() _request;
  final Future<bool> Function() _available;
  final DateTime Function() _now;
  final Duration _delay;

  /// Starts the clock on first launch. Cheap; called once at start-up.
  Future<void> noteOpened() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey(_firstSeenKey)) {
        await prefs.setString(_firstSeenKey, _now().toIso8601String());
      }
    } catch (e) {
      debugPrint('Review prompt state unavailable: $e');
    }
  }

  /// A hard check-in, the crisis page, or a session that left someone
  /// worse: the app keeps quiet about ratings for a few days.
  Future<void> noteHardMoment() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastHardKey, _now().toIso8601String());
    } catch (e) {
      debugPrint('Review prompt state unavailable: $e');
    }
  }

  /// Something went well. Counts it, and asks for a rating if it's time.
  /// Returns whether the store sheet was requested.
  Future<bool> goodMoment(GoodMoment moment) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = _now();
      final firstSeen =
          DateTime.tryParse(prefs.getString(_firstSeenKey) ?? '') ?? now;
      if (!prefs.containsKey(_firstSeenKey)) {
        await prefs.setString(_firstSeenKey, now.toIso8601String());
      }
      final good = (prefs.getInt(_goodKey) ?? 0) + 1;
      await prefs.setInt(_goodKey, good);
      final asks = prefs.getInt(_asksKey) ?? 0;
      final ask = shouldAskForReview(
        now: now,
        firstSeen: firstSeen,
        goodMoments: good,
        asks: asks,
        lastAsked: DateTime.tryParse(prefs.getString(_lastAskedKey) ?? ''),
        lastHard: DateTime.tryParse(prefs.getString(_lastHardKey) ?? ''),
      );
      if (!ask || moment == GoodMoment.goodCheckIn) return false;
      if (!await _available()) return false;
      // Let the moment land first: the thank-you, the closing sheet.
      if (_delay > Duration.zero) await Future<void>.delayed(_delay);
      // Never over a therapy call.
      if (appRoutes.isOpen(CallScreen.routeName)) return false;
      await prefs.setInt(_asksKey, asks + 1);
      await prefs.setString(_lastAskedKey, now.toIso8601String());
      await _request();
      return true;
    } catch (e) {
      debugPrint('Review prompt skipped: $e');
      return false;
    }
  }

  /// "Rate the app" in Settings: the store page, where a review can be
  /// written whenever someone likes.
  Future<void> openStorePage() => StoreReview.openStorePage();
}
