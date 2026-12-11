// The iPhone push words (supabase/functions/_shared/session_push_strings.json,
// docs/IOS_PUSH.md) are a copy of the app's own notification strings, so a
// push reads exactly like the notification the app would show. This fails
// when the copy has fallen behind: run `python3 tools/push_strings.py`.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _json = 'supabase/functions/_shared/session_push_strings.json';
const _languages = ['en', 'fr', 'de', 'es', 'zh'];

Map<String, dynamic> _read(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

void main() {
  final pushed = _read(_json);
  final english = _read('lib/l10n/app_en.arb');

  test('the push strings are the ARB files’ current words', () {
    for (final language in _languages) {
      final arb = _read('lib/l10n/app_$language.arb');
      final copy = Map<String, dynamic>.from(pushed[language] as Map);
      for (final key in copy.keys) {
        expect(
          copy[key],
          arb[key] ?? english[key],
          reason: '$language $key changed in lib/l10n: '
              'run python3 tools/push_strings.py',
        );
      }
    }
  });

  test('every string the app’s session notifications use is copied', () {
    // The words of describeSessionNotification, which session-push mirrors.
    final source = File(
      'lib/notifications/session_notifications.dart',
    ).readAsStringSync();
    final start = source.indexOf('describeSessionNotification(');
    final end = source.indexOf('bool isStaleSessionNotification(');
    expect(start, isNonNegative);
    expect(end, greaterThan(start));
    final used = RegExp(r'l10n\.(notification\w+)')
        .allMatches(source.substring(start, end))
        .map((m) => m.group(1)!)
        .toSet();
    expect(used, isNotEmpty);
    for (final language in _languages) {
      final copy = (pushed[language] as Map).keys.toSet();
      expect(
        copy.containsAll(used),
        isTrue,
        reason: '$language is missing ${used.difference(copy)}: add them to '
            'KEYS in tools/push_strings.py and to session_push_text.ts',
      );
    }
  });
}
