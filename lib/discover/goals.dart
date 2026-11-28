import 'package:supabase_flutter/supabase_flutter.dart';

import 'content_index.dart';

/// The needs a person picked as their reasons for using the app (at
/// onboarding, or later in Settings), stored on their profile as
/// `goals: ['sleep', 'anxious']`.
const goalKey = 'goals';

/// What onboarding and Settings offer as reasons, in that order: every
/// need the content is tagged for. The first one picked leads the plan.
const goalChoices = [
  Need.sleep,
  Need.anxious,
  Need.stressed,
  Need.low,
  Need.motivation,
  Need.panic,
  Need.angry,
  Need.urges,
  Need.focus,
  Need.reflect,
  Need.good,
];

/// [user] is only for tests; the app always reads the signed-in user.
Set<Need> userGoals([User? user]) {
  final account = user ?? Supabase.instance.client.auth.currentUser;
  final raw = account?.userMetadata?[goalKey];
  if (raw is! List) return const {};
  final byName = Need.values.asNameMap();
  return {
    for (final name in raw)
      if (byName[name] != null) byName[name]!,
  };
}

/// Saves the goals on the profile. Never throws: they only shape what's
/// suggested.
Future<void> saveGoals(Set<Need> goals) async {
  try {
    await Supabase.instance.client.auth.updateUser(
      UserAttributes(
        data: {
          goalKey: [for (final g in goals) g.name],
        },
      ),
    );
  } catch (_) {
    // Suggestions just fall back to the defaults.
  }
}

/// Whether there's anything in the catalogue for [need]. A need added to
/// the app before content is published for it (or a catalogue that has
/// dropped it) isn't offered: a goal or a chip with nothing behind it
/// would be a promise the app can't keep. [items] is only for tests.
bool needOffered(Need need, [List<ContentItem>? items]) =>
    (items ?? contentIndex).any((i) => i.needs.contains(need));

/// [goalChoices] that have content: what onboarding and Settings offer.
List<Need> get offeredGoalChoices => [
  for (final n in goalChoices)
    if (needOffered(n)) n,
];

/// [Need.values] that have content, with the person's goals first, keeping
/// the usual order otherwise.
List<Need> needsInGoalOrder(Set<Need> goals) => [
  for (final n in Need.values)
    if (goals.contains(n) && needOffered(n)) n,
  for (final n in Need.values)
    if (!goals.contains(n) && needOffered(n)) n,
];
