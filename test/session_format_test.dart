import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:yournotalone/l10n/l10n.dart';
import 'package:yournotalone/therapy/session_format.dart';

void main() {
  setUpAll(() => initializeDateFormatting());
  tearDown(() => LocaleSetting.instance.value = null);

  final at = DateTime(2026, 9, 14, 9, 5);

  test('English keeps its own short forms', () {
    LocaleSetting.instance.value = 'en';
    expect(formatDate(at), '14 Sep 2026');
    expect(formatDateTime(at), 'Mon 14 Sep, 9:05');
  });

  test('other languages get their own month names and order', () {
    LocaleSetting.instance.value = 'de';
    expect(formatDate(at), contains('Sept'));
    expect(formatDate(at), isNot('14 Sep 2026'));
  });

  // The app runs as zh_Hans on a Simplified Chinese phone, which has no
  // date names of its own: dates fell back to English.
  test('Simplified Chinese gets Chinese dates', () {
    LocaleSetting.instance.value = 'zh-Hans';
    expect(formatDate(at), '2026年9月14日');
    expect(formatDateTime(at), isNot(contains('Mon')));
    expect(formatDateTime(at), contains('9月14日'));
  });
}
