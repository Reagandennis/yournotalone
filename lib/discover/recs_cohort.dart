/// The recommendations holdout: one in ten accounts gets suggestions in a
/// sensible fixed order (time of day, the course they're in, what's new
/// and popular) instead of a personal one, so whether personalising helps
/// can be measured rather than assumed. Personalisation doesn't
/// automatically mean better outcomes; this is how we find out.
///
/// The safety rules apply to everyone: after an awful or low check-in, on
/// a hard week or a hard onboarding answer, nobody is offered deep work,
/// holdout or not. What the holdout loses is goals, what helped before,
/// time, format, experience, abandoned sessions and health signals.
///
/// Separate from the engagement holdout ([isEngagementHoldout]): a
/// different salt, so the two groups are independent and both effects can
/// be read without one hiding the other. The bucket is the first 8 hex
/// digits of md5("recs:" + account id), as a number, modulo 100; under 10
/// is the holdout. Analytics can work it out the same way.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 0–99, stable for an account across phones and reinstalls.
int recommendationsBucket(String userId) {
  final hex = md5
      .convert(utf8.encode('recs:$userId'))
      .toString()
      .substring(0, 8);
  return int.parse(hex, radix: 16) % 100;
}

bool isRecommendationsHoldout(String userId) =>
    recommendationsBucket(userId) < 10;

/// Whether the signed-in person gets personal suggestions. Signed out (or
/// in tests with nobody signed in): yes.
bool personaliseSuggestions() {
  String? id;
  try {
    id = Supabase.instance.client.auth.currentUser?.id;
  } catch (_) {
    // Supabase not started (a unit test): nobody is signed in.
  }
  return id == null || !isRecommendationsHoldout(id);
}

/// "personal" or "holdout", for metrics.
String recommendationsCohort() =>
    personaliseSuggestions() ? 'personal' : 'holdout';

/// The outcome metrics the two groups are compared on: practices started,
/// finished and abandoned, how people felt after, and their check-ins.
/// Every one carries the cohort, so Sentry can split them.
void countOutcome(String name, [Map<String, String> extra = const {}]) {
  try {
    Sentry.metrics.count(
      name,
      1,
      attributes: {
        'recs': SentryAttribute.string(recommendationsCohort()),
        for (final e in extra.entries) e.key: SentryAttribute.string(e.value),
      },
    );
  } catch (_) {
    // Metrics never get in the way.
  }
}
