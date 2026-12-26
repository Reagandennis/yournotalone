// Renders the Meditate page and the meditations library, light and dark,
// to PNGs for looking at without a device. Not a test: the name keeps it
// out of flutter test's default run. Run with:
//   flutter test test/preview_meditate.dart
// The pictures land in build/meditate/.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yournotalone/billing/purchases_service.dart';
import 'package:yournotalone/design/components.dart';
import 'package:yournotalone/design/tokens.dart';
import 'package:yournotalone/discover/content_index.dart';
import 'package:yournotalone/discover/saved_store.dart';
import 'package:yournotalone/explore/pillar_pages.dart';
import 'package:yournotalone/explore/pillar_screen.dart';
import 'package:yournotalone/meditation/meditations_screen.dart';

import 'preview_kit.dart';

final _morning = DateTime(2026, 12, 26, 10);
final _night = DateTime(2026, 12, 26, 23);

Widget _meditate() => PillarScreen(page: pageOf(Pillar.meditate));

/// A free plan, nothing opened or saved yet.
Future<void> _fresh() async {
  PurchasesService.instance.isPro.value = false;
  SharedPreferences.setMockInitialValues({});
  SavedStore.instance.reset();
}

Future<void> _premium() async {
  await _fresh();
  PurchasesService.instance.isPro.value = true;
}

/// Three sessions opened the evening before.
Future<void> _practised() async {
  await _fresh();
  SharedPreferences.setMockInitialValues({
    'discover.starts': jsonEncode([
      {'id': 'meditation:Body scan', 's': '2026-12-25T21:40:00.000', 'f': true},
      {'id': 'breathing:Box breathing', 's': '2026-12-25T21:30:00.000'},
      {'id': 'meditation:Gratitude', 's': '2026-12-25T08:00:00.000', 'f': true},
    ]),
  });
}

void main() {
  renderShots('meditate', {
    'page': Shot(_meditate, at: _morning, height: 1000, prepare: _fresh),
    'page_night': Shot(_meditate, at: _night, height: 1000, prepare: _fresh),
    'page_recent': Shot(
      _meditate,
      at: _morning,
      height: 1200,
      prepare: _practised,
    ),
    'page_premium': Shot(
      _meditate,
      at: _night,
      height: 1000,
      prepare: _premium,
    ),
    'library': Shot(
      () => const MeditationsScreen(),
      at: _morning,
      height: 2600,
      prepare: _fresh,
    ),
    'library_top': Shot(
      () => const MeditationsScreen(),
      at: _morning,
      prepare: _practised,
    ),
    'library_premium': Shot(
      () => const MeditationsScreen(),
      at: _morning,
      height: 2200,
      prepare: _premium,
    ),
    'library_sleep': Shot(
      () => const MeditationsScreen(need: Need.sleep),
      at: _night,
      height: 1100,
      prepare: _fresh,
    ),
    'library_search': Shot(
      () => const MeditationsScreen(),
      at: _morning,
      prepare: _fresh,
      act: (tester) async {
        await tester.enterText(find.byType(TextField), 'angry');
      },
    ),
    'library_no_match': Shot(
      () => const MeditationsScreen(),
      at: _morning,
      prepare: _fresh,
      act: (tester) async {
        await tester.enterText(find.byType(TextField), 'whale');
      },
    ),
    'library_saved_empty': Shot(
      () => const MeditationsScreen(),
      at: _morning,
      prepare: _fresh,
      act: (tester) async {
        await tester.ensureVisible(find.widgetWithText(TagPill, 'Saved'));
        await tester.tap(find.widgetWithText(TagPill, 'Saved'));
      },
    ),
    // Where it is hardest to fit.
    'library_large_text_small_phone': Shot(
      () => const MeditationsScreen(),
      at: _morning,
      width: 320,
      height: 1100,
      textScale: 1.3,
      prepare: _fresh,
    ),
    'page_large_text_small_phone': Shot(
      _meditate,
      at: _morning,
      width: 320,
      height: 1300,
      textScale: 1.3,
      prepare: _fresh,
    ),
    'library_ipad': Shot(
      () => const MeditationsScreen(),
      at: _morning,
      width: 834,
      height: 1194,
      prepare: _fresh,
    ),
    'page_ipad': Shot(
      _meditate,
      at: _morning,
      width: 834,
      height: 1194,
      prepare: _practised,
    ),
    'page_french': Shot(
      _meditate,
      at: _night,
      height: 1000,
      locale: const Locale('fr'),
      prepare: _fresh,
    ),
    'library_german': Shot(
      () => const MeditationsScreen(),
      at: _morning,
      locale: const Locale('de'),
      prepare: _fresh,
    ),
  });
}
