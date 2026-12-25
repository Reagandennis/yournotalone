// Renders the Phase 1 screens (Today in its states, and You), light and
// dark, to PNGs for looking at without a device. Not a test: the name
// keeps it out of flutter test's default run. Run with:
//   flutter test test/preview_phase1.dart
// The pictures land in build/phase1/.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:yournotalone/brand.dart';
import 'package:yournotalone/care/care_repository.dart';
import 'package:yournotalone/courses/course_catalog.dart';
import 'package:yournotalone/courses/course_progress.dart';
import 'package:yournotalone/design/components.dart';
import 'package:yournotalone/discover/content_index.dart';
import 'package:yournotalone/discover/saved_store.dart';
import 'package:yournotalone/home/home_tab.dart';
import 'package:yournotalone/home/mood_repository.dart';
import 'package:yournotalone/home/you_tab.dart';
import 'package:yournotalone/practice/practice_repository.dart';
import 'package:yournotalone/therapy/therapy_repository.dart';

Future<void> _fonts() async {
  final poppins = FontLoader('Poppins');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    poppins.addFont(rootBundle.load('assets/fonts/Poppins-$weight.ttf'));
  }
  await poppins.load();
  final root =
      Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final icons = File(
    '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  await (FontLoader('MaterialIcons')
        ..addFont(Future.value(ByteData.view(icons.readAsBytesSync().buffer))))
      .load();
}

class _Practice extends PracticeRepository {
  _Practice(this.at);

  final DateTime at;

  @override
  Future<List<PracticeSession>> fetchRecent({int days = 120}) async => [
    for (final (ago, minutes) in [(0, 10.0), (1, 8.0), (3, 5.0)])
      PracticeSession(
        kind: PracticeKind.meditation,
        slug: 'Body scan',
        title: 'Body scan',
        minutes: minutes,
        completedAt: at.subtract(Duration(days: ago)),
      ),
  ];
}

class _Moods extends MoodRepository {
  _Moods(this.at, {this.today});

  final DateTime at;
  final int? today;

  @override
  Future<int?> fetchTodayMoodIndex() async => today;

  @override
  Future<List<MoodEntry>> fetchHistory({int days = 90}) async => [
    if (today != null) MoodEntry(date: at, index: today!),
    for (final (ago, mood) in [(1, 3), (2, 2), (4, 1), (5, 3)])
      MoodEntry(date: at.subtract(Duration(days: ago)), index: mood),
  ];

  @override
  Future<void> saveMood(int index) async {}
}

const _tabs = [
  GlassTab(
    icon: Icons.wb_sunny_outlined,
    selectedIcon: Icons.wb_sunny_rounded,
    label: 'Today',
  ),
  GlassTab(
    icon: Icons.explore_outlined,
    selectedIcon: Icons.explore_rounded,
    label: 'Explore',
  ),
  GlassTab(
    icon: Icons.forum_outlined,
    selectedIcon: Icons.forum_rounded,
    label: 'Therapy',
  ),
  GlassTab(
    icon: Icons.person_outline_rounded,
    selectedIcon: Icons.person_rounded,
    label: 'You',
  ),
];

/// A tab as it sits in the shell, the glass bar floating over its foot.
Widget _inShell(Widget tab, int index) => Scaffold(
  extendBody: true,
  body: SafeArea(bottom: false, child: tab),
  bottomNavigationBar: Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
    child: GlassTabBar(tabs: _tabs, index: index, onSelect: (_) {}),
  ),
);

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://test.supabase.co',
      publishableKey: 'test-publishable-key',
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        detectSessionInUri: false,
      ),
    );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SavedStore.instance.reset();
    CourseStore.instance.reset();
  });

  final today = DateTime.now();
  final noon = DateTime(today.year, today.month, today.day, 12);
  final threeAm = DateTime(today.year, today.month, today.day, 3);
  final session = TherapyRequest(
    id: 'r1',
    topic: 'Low mood',
    availability: const [],
    note: null,
    status: 'confirmed',
    isFreeSession: false,
    scheduledAt: noon.add(const Duration(days: 2, hours: 5)),
    createdAt: DateTime(2026, 10, 1),
    paymentStatus: 'paid',
  );

  final shots = <String, (DateTime, double, Future<void> Function(), Widget Function())>{
    'today': (
      noon,
      1500,
      () async {},
      () => _inShell(
        HomeTab(
          practice: _Practice(noon),
          mood: _Moods(noon),
          therapyRequests: () async => const [],
        ),
        0,
      ),
    ),
    'today_phone': (
      noon,
      844,
      () async {},
      () => _inShell(
        HomeTab(
          practice: _Practice(noon),
          mood: _Moods(noon),
          therapyRequests: () async => const [],
        ),
        0,
      ),
    ),
    'today_low': (
      noon,
      1500,
      () async {},
      () => _inShell(
        HomeTab(
          practice: _Practice(noon),
          mood: _Moods(noon, today: 1),
          therapyRequests: () async => const [],
        ),
        0,
      ),
    ),
    'today_course_session': (
      noon,
      1700,
      () async {
        final course = courses.firstWhere(
          (c) => !c.days[1].item.premium,
          orElse: () => courses.first,
        );
        await CourseStore.instance.completeDay(
          course,
          0,
          now: noon.subtract(const Duration(days: 1)),
        );
      },
      () => _inShell(
        HomeTab(
          practice: _Practice(noon),
          mood: _Moods(noon, today: 3),
          therapyRequests: () async => [session],
        ),
        0,
      ),
    ),
    'today_night': (
      threeAm,
      844,
      () async {},
      () => _inShell(
        HomeTab(
          practice: _Practice(noon),
          mood: _Moods(noon),
          therapyRequests: () async => const [],
        ),
        0,
      ),
    ),
    'you': (
      noon,
      1900,
      () async {
        await SavedStore.instance.toggle(
          contentIndex.firstWhere((i) => i.title == 'Box breathing'),
        );
      },
      () => _inShell(
        YouTab(
          practice: _Practice(noon),
          mood: _Moods(noon, today: 3),
          roles: () async =>
              const CareRoles(isAdmin: true, therapistId: 't1'),
        ),
        3,
      ),
    ),
  };

  for (final brightness in Brightness.values) {
    for (final MapEntry(key: name, value: (at, height, prepare, screen))
        in shots.entries) {
      testWidgets('$name, ${brightness.name}', (tester) async {
        await tester.runAsync(_fonts);
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = Size(780, height * 2);
        addTearDown(tester.view.reset);
        await prepare();
        final key = GlobalKey();
        await withClock(Clock.fixed(at), () async {
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: MaterialApp(
                theme: buildAppTheme(brightness),
                debugShowCheckedModeBanner: false,
                home: screen(),
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 2));
          await tester.pump(const Duration(seconds: 1));
        });
        final error = tester.takeException();
        if (error != null) debugPrint('$name: $error');
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final out = Directory('build/phase1')..createSync(recursive: true);
          File(
            '${out.path}/${name}_${brightness.name}.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      });
    }
  }
}
