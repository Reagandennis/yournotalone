// Renders the Phase 2 screens (Explore, the pillar pages, the players), light
// and dark, to PNGs for looking at without a device. Not a test: the name
// keeps it out of flutter test's default run. Run with:
//   flutter test test/preview_phase2.dart
// The pictures land in build/phase2/.
import 'package:yournotalone/courses/course_catalog.dart';
import 'package:yournotalone/courses/course_progress.dart';
import 'package:yournotalone/design/tokens.dart';
import 'package:yournotalone/discover/content_index.dart';
import 'package:yournotalone/discover/content_widgets.dart';
import 'package:yournotalone/explore/pillar_pages.dart';
import 'package:yournotalone/explore/pillar_screen.dart';
import 'package:yournotalone/home/explore_tab.dart';
import 'package:yournotalone/meditation/meditation_catalog.dart';
import 'package:yournotalone/meditation/meditation_screen.dart';
import 'package:yournotalone/sounds/player_screen.dart';
import 'package:yournotalone/sounds/sounds_catalog.dart';

import 'preview_kit.dart';

void main() {
  renderShots('phase2', {
    'explore': Shot(
      () => inShell(const ExploreTab(), 1),
      height: 1500,
      prepare: () async {
        final course = courses.first;
        await CourseStore.instance.completeDay(
          course,
          0,
          now: DateTime.now().subtract(const Duration(days: 1)),
        );
      },
    ),
    'explore_phone': Shot(() => inShell(const ExploreTab(), 1)),
    'explore_large_text': Shot(
      () => inShell(const ExploreTab(), 1),
      height: 1700,
      textScale: 1.3,
    ),
    'explore_tablet': Shot(
      () => inShell(const ExploreTab(), 1),
      width: 1024,
      height: 1100,
    ),
    for (final page in pillarPages)
      'pillar_${page.pillar.name}': Shot(
        () => PillarScreen(page: page),
        height: page.pillar == Pillar.recovery ? 1000 : 1700,
      ),
    // The players' controls sit on glass over the session's background.
    'sound_player': Shot(() => PlayerScreen(sound: soundsCatalog.first)),
    'meditation': Shot(() => MeditationScreen(meditation: meditations.first)),
    'need_list': Shot(
      () => ContentListScreen.forNeed(Need.sleep),
      height: 1200,
    ),
  });
}
