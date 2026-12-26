// Renders the Wellbeing page and the sounds library, light and dark, to
// PNGs for looking at without a device. Not a test: the name keeps it out
// of flutter test's default run. Run with:
//   flutter test test/preview_wellbeing.dart
// The pictures land in build/wellbeing/.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yournotalone/billing/purchases_service.dart';
import 'package:yournotalone/design/components.dart';
import 'package:yournotalone/design/tokens.dart';
import 'package:yournotalone/explore/pillar_pages.dart';
import 'package:yournotalone/explore/pillar_screen.dart';
import 'package:yournotalone/sounds/recent_sounds.dart';
import 'package:yournotalone/sounds/sound_player.dart';
import 'package:yournotalone/sounds/sounds_catalog.dart';
import 'package:yournotalone/sounds/sounds_screen.dart';

import 'audio_fakes.dart';
import 'preview_kit.dart';

final _morning = DateTime(2026, 12, 26, 10);
final _night = DateTime(2026, 12, 26, 23);

Widget _wellbeing() => PillarScreen(page: pageOf(Pillar.wellbeing));

/// A free plan, a silent player, nothing played yet.
Future<void> _fresh() async {
  PurchasesService.instance.isPro.value = false;
  freshNowPlaying();
  resetSoundPlayer();
  await SoundPlayer.instance.stop();
  RecentSounds.instance.reset();
}

Future<void> _premium() async {
  await _fresh();
  PurchasesService.instance.isPro.value = true;
}

Future<void> _played() async {
  await _fresh();
  SharedPreferences.setMockInitialValues({
    RecentSounds.storageKey: [
      'sound:Rainfall',
      'sound-cafe-window',
      'sound:Deep focus',
    ],
  });
}

void main() {
  renderShots('wellbeing', {
    'page': Shot(_wellbeing, at: _morning, height: 1700, prepare: _fresh),
    'page_night': Shot(_wellbeing, at: _night, height: 900, prepare: _fresh),
    'page_played': Shot(
      _wellbeing,
      at: _morning,
      height: 900,
      prepare: _played,
    ),
    'page_premium': Shot(
      _wellbeing,
      at: _night,
      height: 900,
      prepare: _premium,
    ),
    'sounds': Shot(
      () => const SoundsScreen(),
      at: _morning,
      height: 2600,
      prepare: _fresh,
    ),
    'sounds_top': Shot(
      () => const SoundsScreen(),
      at: _morning,
      prepare: _played,
    ),
    'sounds_premium': Shot(
      () => const SoundsScreen(),
      at: _morning,
      prepare: _premium,
    ),
    'sounds_sleep': Shot(
      () => const SoundsScreen(category: SoundCategory.sleep),
      at: _morning,
      height: 1000,
      prepare: _fresh,
    ),
    'sounds_search': Shot(
      () => const SoundsScreen(),
      at: _morning,
      prepare: _fresh,
      act: (tester) async {
        await tester.enterText(find.byType(TextField), 'rain');
      },
    ),
    'sounds_no_match': Shot(
      () => const SoundsScreen(),
      at: _morning,
      prepare: _fresh,
      act: (tester) async {
        await tester.enterText(find.byType(TextField), 'whale');
      },
    ),
    'sounds_saved_empty': Shot(
      () => const SoundsScreen(),
      at: _morning,
      prepare: _fresh,
      act: (tester) async {
        await tester.tap(find.widgetWithText(TagPill, 'Saved'));
      },
    ),
    'sounds_playing': Shot(
      () => const SoundsScreen(),
      at: _morning,
      prepare: _fresh,
      act: (tester) async {
        await tester.tap(find.bySemanticsLabel('Play Deep focus').first);
      },
    ),
    // Where it is hardest to fit.
    'sounds_large_text_small_phone': Shot(
      () => const SoundsScreen(),
      at: _morning,
      width: 320,
      height: 900,
      textScale: 1.3,
      prepare: _fresh,
    ),
    'page_large_text_small_phone': Shot(
      _wellbeing,
      at: _morning,
      width: 320,
      height: 900,
      textScale: 1.3,
      prepare: _fresh,
    ),
    'sounds_ipad': Shot(
      () => const SoundsScreen(),
      at: _morning,
      width: 834,
      height: 1194,
      prepare: _fresh,
    ),
    'page_french': Shot(
      _wellbeing,
      at: _night,
      height: 900,
      locale: const Locale('fr'),
      prepare: _fresh,
    ),
    'sounds_german': Shot(
      () => const SoundsScreen(),
      at: _morning,
      locale: const Locale('de'),
      prepare: _fresh,
    ),
  });
}
