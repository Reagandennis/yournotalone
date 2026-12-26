// What the preview_*.dart tools share: real fonts, the tab bar a tab sits
// under, and a loop that draws each screen, light and dark, to a PNG.
// Not a test: nothing here runs on its own.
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
import 'package:yournotalone/courses/course_progress.dart';
import 'package:yournotalone/design/components.dart';
import 'package:yournotalone/design/pillar_figure.dart';
import 'package:yournotalone/discover/saved_store.dart';
import 'package:yournotalone/l10n/l10n.dart';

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
Widget inShell(Widget tab, int index) => Scaffold(
  extendBody: true,
  body: SafeArea(bottom: false, child: tab),
  bottomNavigationBar: Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
    child: GlassTabBar(tabs: _tabs, index: index, onSelect: (_) {}),
  ),
);

/// One picture: how tall, what to set up first, and the screen.
class Shot {
  const Shot(
    this.screen, {
    this.height = 844,
    this.width = 390,
    this.at,
    this.prepare,
    this.textScale = 1,
    this.locale,
    this.act,
    this.settle,
  });

  final Widget Function() screen;
  final double height;
  final double width;

  /// The time the screen believes it is; now otherwise.
  final DateTime? at;
  final Future<void> Function()? prepare;
  final double textScale;
  final Locale? locale;

  /// Taps to make once the screen is up, before the picture is taken.
  final Future<void> Function(WidgetTester tester)? act;

  /// How long after it opens the picture is taken, for one of a screen on
  /// its way in; long enough for everything to arrive otherwise.
  final Duration? settle;
}

/// Draws every one of [shots], light and dark, into build/[folder]/.
void renderShots(String folder, Map<String, Shot> shots) {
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

  for (final brightness in Brightness.values) {
    for (final MapEntry(key: name, value: shot) in shots.entries) {
      testWidgets('$name, ${brightness.name}', (tester) async {
        await tester.runAsync(_fonts);
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = Size(shot.width * 2, shot.height * 2);
        addTearDown(tester.view.reset);
        await shot.prepare?.call();
        final key = GlobalKey();
        await withClock(Clock.fixed(shot.at ?? DateTime.now()), () async {
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: MaterialApp(
                theme: buildAppTheme(brightness),
                debugShowCheckedModeBanner: false,
                locale: shot.locale,
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(shot.textScale)),
                  child: child!,
                ),
                home: shot.screen(),
              ),
            ),
          );
          await tester.runAsync(
            () => PillarFigure.precache(tester.element(find.byType(Navigator))),
          );
          if (shot.settle case final settle?) {
            await tester.pump(settle);
          } else {
            await tester.pump(const Duration(seconds: 2));
            await tester.pump(const Duration(seconds: 1));
          }
          if (shot.act case final act?) {
            await act(tester);
            await tester.pump(const Duration(seconds: 1));
          }
        });
        final error = tester.takeException();
        if (error != null) debugPrint('$name: $error');
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final out = Directory('build/$folder')..createSync(recursive: true);
          File(
            '${out.path}/${name}_${brightness.name}.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
        });
        // Off the screen, with its timers run out.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }
}
