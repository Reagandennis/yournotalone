// Renders the store-listing pictures: a flat colour with a sun in it, a
// short headline and a real app screen in a phone, one of the pillars never
// far away. In four sizes — the App Store's 6.9" iPhone (1290 × 2796) and
// 13" iPad (2064 × 2752), and Google Play's phone (1080 × 1920) and tablets
// (1620 × 2880) — plus Play's wide banner (1024 × 500).
// Not a test: the name keeps it out of `flutter test`'s default run.
// Run with:
//   flutter test test/preview_store_listing.dart
// (add --dart-define=ONLY=sleep for one picture). The pictures land in
// build/store_listing/app_store/ and build/store_listing/play/.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:yournotalone/billing/purchases_service.dart';
import 'package:yournotalone/brand.dart';
import 'package:yournotalone/brand_layout.dart';
import 'package:yournotalone/cbt/grounding_screen.dart';
import 'package:yournotalone/design/components.dart';
import 'package:yournotalone/design/pillar_figure.dart';
import 'package:yournotalone/design/tokens.dart';
import 'package:yournotalone/home/explore_tab.dart';
import 'package:yournotalone/home/home_tab.dart';
import 'package:yournotalone/home/mood_repository.dart';
import 'package:yournotalone/journal/journal_hub_screen.dart';
import 'package:yournotalone/meditation/meditations_screen.dart';
import 'package:yournotalone/practice/practice_repository.dart';
import 'package:yournotalone/sounds/player_screen.dart';
import 'package:yournotalone/sounds/sound_player.dart';
import 'package:yournotalone/sounds/sounds_catalog.dart';
import 'package:yournotalone/therapy/country_signals.dart';
import 'package:yournotalone/therapy/therapy_repository.dart';
import 'package:yournotalone/therapy/therapy_screen.dart';

const _only = String.fromEnvironment('ONLY');

// ── Sizes ──────────────────────────────────────────────────────────────
// Every picture is laid out 430 points wide; the height follows the store.
// The iPad's is squarer, and its screen is an iPad's own layout.

const _width = 430.0;

const _targets = [
  // App Store, 6.9" iPhone: the size every iPhone listing needs.
  ('app_store', 1290, 2796),
  // App Store, 13" iPad: needed because the app runs on iPads.
  ('app_store_ipad', 2064, 2752),
  // Google Play phone, 9:16 — the shape Play features.
  ('play', 1080, 1920),
  // Google Play tablets, 7" and 10": the same shape, a tablet's layout.
  ('play_tablet', 1620, 2880),
];

const _navy = Color(0xFF1A2238);
const _paper = Color(0xFFF8F5F0);

// ── A priced therapy screen, as in the other pictures ───────────────────

final _kenya = TherapyPriceQuote.fromJson(const {
  'country': 'KE',
  'source': 'zone',
  'locked': false,
  'can_change': false,
  'currency': 'KES',
  'price_minor': 260000,
  'charge_currency': 'KES',
  'charge_minor': 260000,
});

class _Kenya extends TherapyRepository {
  @override
  Future<TherapyPriceQuote> detectPriceCountry(CountrySignals signals) async =>
      _kenya;

  @override
  Future<TherapyPriceQuote> fetchPriceQuote() async => _kenya;

  @override
  Future<List<TherapyRequest>> fetchRequests() async => const [];

  @override
  Future<Map<String, TherapistProfile>> fetchTherapists(
    Iterable<String> ids,
  ) async => const {};

  @override
  Future<Map<String, int>> fetchMyRatings() async => const {};
}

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

// ── One picture ────────────────────────────────────────────────────────

class _Slide {
  const _Slide({
    required this.name,
    required this.sky,
    required this.headline,
    this.screen,
    this.darkScreen = false,
    this.statusInk = _navy,
    this.friend,
    this.asleep = false,
  });

  final String name;

  /// The colour behind it all, and the rings of the sun.
  final _Backdrop sky;
  final String headline;

  /// The app screen in the phone; the four pillars without one.
  final Widget Function()? screen;
  final bool darkScreen;
  final Color statusInk;

  /// Looks over the top of the phone, where the screen itself has none.
  final Pillar? friend;
  final bool asleep;
}

class _Backdrop {
  const _Backdrop(this.ground, this.on, this.bands);

  final Color ground;
  final Color on;
  final List<Color> bands;

  static const _suns = [
    Color(0xFFFFC62B),
    Color(0xFFFFD250),
    Color(0xFFFFDE7C),
  ];
  static const yellow = _Backdrop(Color(0xFFFFC62B), _navy, [
    Color(0xFFFFD250),
    Color(0xFFFFDE7C),
    Color(0xFFFFEBAE),
  ]);
  static const blue = _Backdrop(Color(0xFF2B6BEA), Colors.white, [
    Color(0xFF3F7CF2),
    Color(0xFF5C91F7),
    Color(0xFF7EA9FB),
  ]);
  static const red = _Backdrop(Color(0xFFD63A25), Colors.white, [
    Color(0xFFE35340),
    Color(0xFFEC6F5E),
    Color(0xFFF38F81),
  ]);
  static const coral = _Backdrop(Color(0xFFFF9D87), _navy, [
    Color(0xFFFFB09D),
    Color(0xFFFFC4B5),
    Color(0xFFFFD8CD),
  ]);
  static const sky = _Backdrop(Color(0xFFA9C8FF), _navy, [
    Color(0xFFBED5FF),
    Color(0xFFD2E2FF),
    Color(0xFFE6EFFF),
  ]);
  static const lavender = _Backdrop(Color(0xFFB9C2EE), _navy, [
    Color(0xFFCAD1F3),
    Color(0xFFD9DEF7),
    Color(0xFFE8EBFB),
  ]);
  static const night = _Backdrop(Color(0xFF0C2C66), Colors.white, [
    Color(0xFF14387C),
    Color(0xFF1E4692),
    Color(0xFF2A56AA),
  ]);
  static const redSunrise = _Backdrop(Color(0xFFD63A25), Colors.white, _suns);
}

class _SunPainter extends CustomPainter {
  const _SunPainter(this.sky, {required this.centre, required this.radius});

  final _Backdrop sky;
  final Offset centre;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = sky.ground);
    for (final (i, colour) in sky.bands.indexed) {
      canvas.drawCircle(
        centre,
        radius * (1 - i * 0.24),
        Paint()..color = colour,
      );
    }
  }

  @override
  bool shouldRepaint(_SunPainter old) => false;
}

TextStyle _words(double size, Color colour, {double height = 1.08}) =>
    TextStyle(
      fontFamily: 'Poppins',
      fontWeight: FontWeight.w700,
      fontSize: size,
      height: height,
      letterSpacing: -size * 0.02,
      color: colour,
      decoration: TextDecoration.none,
    );

/// A phone or an iPad: a dark edge round a real app screen, scaled to fit.
class _Phone extends StatelessWidget {
  const _Phone({
    required this.width,
    required this.tablet,
    required this.screen,
    required this.child,
    required this.dark,
    required this.statusInk,
  });

  final double width;
  final bool tablet;

  /// The app's own size inside, in points.
  final Size screen;
  final Widget child;
  final bool dark;
  final Color statusInk;

  static const bezel = 9.0;

  @override
  Widget build(BuildContext context) {
    final corner = tablet ? 26.0 : 52.0;
    final safe = tablet
        ? const EdgeInsets.only(top: 32, bottom: 20)
        : const EdgeInsets.only(top: 50, bottom: 30);
    final inner = width - bezel * 2;
    final height = inner * screen.height / screen.width + bezel * 2;
    final theme = buildAppTheme(dark ? Brightness.dark : Brightness.light);
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(bezel),
      decoration: BoxDecoration(
        color: _navy,
        borderRadius: BorderRadius.circular(corner),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(corner - bezel),
        child: FittedBox(
          fit: BoxFit.contain,
          alignment: Alignment.topCenter,
          child: SizedBox.fromSize(
            size: screen,
            child: MediaQuery(
              data: MediaQueryData(
                size: screen,
                devicePixelRatio: 3,
                padding: safe,
                viewPadding: safe,
              ),
              child: MaterialApp(
                theme: theme,
                debugShowCheckedModeBanner: false,
                home: Stack(
                  children: [
                    Positioned.fill(child: child),
                    Positioned(
                      left: 34,
                      right: 28,
                      top: tablet ? 7 : 17,
                      child: _StatusBar(color: statusInk),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          '9:41',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontWeight: FontWeight.w600,
            fontSize: 15,
            color: color,
            decoration: TextDecoration.none,
          ),
        ),
        const Spacer(),
        Icon(Icons.signal_cellular_alt_rounded, size: 17, color: color),
        const SizedBox(width: 5),
        Icon(Icons.wifi_rounded, size: 17, color: color),
        const SizedBox(width: 5),
        Icon(Icons.battery_full_rounded, size: 17, color: color),
      ],
    );
  }
}

/// The poster: all four in front of the sun, on a hill with the name on it.
Widget _four(_Slide slide, double height) {
  final row = _width - 44;
  final figures = PillarRow.heightOf(row);
  final hill = height * 0.135;
  final ipad = height < 600;
  return Stack(
    children: [
      Positioned.fill(
        child: CustomPaint(
          painter: _SunPainter(
            slide.sky,
            centre: Offset(_width / 2, height - hill - figures * 0.28),
            radius: figures * (ipad ? 1.3 : 1.62),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: hill,
        child: const ColoredBox(color: _paper),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: hill - 1,
        height: 44,
        child: const CustomPaint(painter: HillPainter(_paper, 44)),
      ),
      Positioned(
        left: 22,
        bottom: hill + 14,
        child: PillarRow(width: row),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: hill * 0.34,
        child: Text(
          appName,
          textAlign: TextAlign.center,
          style: _words(30, _navy),
        ),
      ),
      Positioned(
        left: 30,
        right: 20,
        top: ipad
            ? 32
            : height > 800
            ? 84
            : 56,
        child: Text(
          slide.headline,
          style: _words(ipad ? 48 : 56, slide.sky.on),
        ),
      ),
    ],
  );
}

/// A whole picture, [height] points tall.
class _Picture extends StatelessWidget {
  const _Picture(this.slide, {required this.height, required this.tablet});

  final _Slide slide;
  final double height;

  /// The phone is a tablet: an iPad, or Android's longer one.
  final bool tablet;

  @override
  Widget build(BuildContext context) {
    // Pictures for Play are shorter: the space above the phone shrinks a
    // little, the phone runs further off the bottom.
    final tall = height > 800;
    final ipad = height < 600;
    final phoneTop = ipad
        ? 128.0
        : tall
        ? 236.0
        : 188.0;
    final friendWidth = ipad ? 84.0 : 118.0;
    final screen = slide.screen;
    return SizedBox(
      width: _width,
      height: height,
      child: screen == null
          ? _four(slide, height)
          : Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _SunPainter(
                      slide.sky,
                      centre: Offset(_width * 0.72, phoneTop + 170),
                      radius: 330,
                    ),
                  ),
                ),
                Positioned(
                  top: ipad
                      ? 26
                      : tall
                      ? 74
                      : 44,
                  left: 30,
                  right: 24,
                  child: Text(
                    slide.headline,
                    style: _words(ipad ? 34 : 42, slide.sky.on),
                  ),
                ),
                if (slide.friend != null || slide.asleep)
                  Positioned(
                    right: 40,
                    top: phoneTop - friendWidth * 1.16,
                    child: slide.asleep
                        ? PillarFigure.asleep(width: friendWidth)
                        : PillarFigure(slide.friend!, width: friendWidth),
                  ),
                Positioned(
                  top: phoneTop,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _Phone(
                      width: tablet ? 374 : 352,
                      tablet: tablet,
                      screen: ipad
                          ? const Size(834, 1112)
                          : tablet
                          ? const Size(800, 1340)
                          : const Size(390, 844),
                      dark: slide.darkScreen,
                      statusInk: slide.statusInk,
                      child: screen(),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Google Play's banner across the top of the listing.
class _Banner extends StatelessWidget {
  const _Banner();

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      const Positioned.fill(
        child: CustomPaint(
          painter: _SunPainter(
            _Backdrop.redSunrise,
            centre: Offset(785, 440),
            radius: 345,
          ),
        ),
      ),
      const Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: 60,
        child: CustomPaint(painter: HillPainter(_paper, 60)),
      ),
      const Positioned(right: 62, bottom: 26, child: PillarRow(width: 464)),
      Positioned(
        left: 56,
        top: 120,
        child: Text('Something\nto lean on.', style: _words(66, Colors.white)),
      ),
      Positioned(
        left: 58,
        top: 290,
        child: Text(appName, style: _words(30, Colors.white)),
      ),
    ],
  );
}

// ── The set ────────────────────────────────────────────────────────────

class _NoPractice extends PracticeRepository {
  @override
  Future<List<PracticeSession>> fetchRecent({int days = 120}) async => const [];
}

class _NoMoods extends MoodRepository {
  @override
  Future<int?> fetchTodayMoodIndex() async => null;

  @override
  Future<List<MoodEntry>> fetchHistory({int days = 90}) async => const [];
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

/// A tab with the bar under it, on its first morning; on an iPad with the
/// tabs down the side. Laid out as HomeShell does it, which takes no
/// stand-ins for what the pages load.
Widget _tab(Widget tab, int index) => Builder(
  builder: (context) => isWideLayout(context)
      ? Scaffold(
          body: Row(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).navigationBarTheme.backgroundColor,
                  border: Border(
                    right: BorderSide(color: context.brand.border),
                  ),
                ),
                child: SafeArea(
                  right: false,
                  child: NavigationRail(
                    backgroundColor: Colors.transparent,
                    selectedIndex: index,
                    labelType: NavigationRailLabelType.all,
                    groupAlignment: -0.85,
                    destinations: [
                      for (final tab in _tabs)
                        NavigationRailDestination(
                          icon: Icon(tab.icon),
                          selectedIcon: Icon(tab.selectedIcon),
                          label: Text(tab.label),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(child: SafeArea(left: false, child: tab)),
            ],
          ),
        )
      : Scaffold(
          extendBody: true,
          body: tab,
          bottomNavigationBar: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
            child: GlassTabBar(index: index, onSelect: (_) {}, tabs: _tabs),
          ),
        ),
);

Sound _sound(String title) => soundsCatalog.firstWhere((s) => s.title == title);

final _slides = <_Slide>[
  const _Slide(
    name: '01_lean_on',
    sky: _Backdrop.redSunrise,
    headline: 'Something\nto lean on.',
  ),
  _Slide(
    name: '02_today',
    sky: _Backdrop.yellow,
    headline: 'Check in. Then\none practice.',
    screen: () => _tab(
      HomeTab(
        practice: _NoPractice(),
        mood: _NoMoods(),
        therapyRequests: () async => const [],
      ),
      0,
    ),
  ),
  _Slide(
    name: '03_explore',
    sky: _Backdrop.blue,
    headline: 'Four pillars\nto stand on.',
    screen: () => _tab(const SafeArea(bottom: false, child: ExploreTab()), 1),
  ),
  _Slide(
    name: '04_hard_days',
    sky: _Backdrop.coral,
    headline: 'Made for\nhard days.',
    screen: () => const GroundingScreen(),
    friend: Pillar.journal,
  ),
  _Slide(
    name: '05_meditate',
    sky: _Backdrop.sky,
    headline: 'Breathe.\nThen decide.',
    screen: () => const MeditationsScreen(),
  ),
  _Slide(
    name: '06_sleep',
    sky: _Backdrop.night,
    headline: 'Rest is\nallowed.',
    screen: () => PlayerScreen(sound: _sound('Rainfall')),
    darkScreen: true,
    statusInk: Colors.white,
    asleep: true,
  ),
  _Slide(
    name: '07_journal',
    sky: _Backdrop.red,
    headline: 'Write it down.\nPut it down.',
    screen: () => const JournalHubScreen(),
  ),
  _Slide(
    name: '08_therapy',
    sky: _Backdrop.lavender,
    headline: 'Talk to a licensed\ntherapist.',
    screen: () => _tab(
      TherapyScreen(
        embedded: true,
        repository: _Kenya(),
        readCountrySignals: () async => const CountrySignals(),
      ),
      2,
    ),
  ),
];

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
    await _fonts();
  });

  for (final (store, pxWide, pxHigh) in _targets) {
    for (final slide in _slides) {
      if (_only.isNotEmpty && !slide.name.contains(_only)) continue;
      testWidgets('store listing: $store ${slide.name}', (tester) async {
        final ratio = pxWide / _width;
        final height = pxHigh / ratio;
        tester.view.devicePixelRatio = ratio;
        tester.view.physicalSize = Size(pxWide.toDouble(), pxHigh.toDouble());
        addTearDown(tester.view.reset);
        // Each picture starts in silence: the sleep picture's sound would
        // otherwise carry into the meditation that follows.
        addTearDown(SoundPlayer.instance.stop);
        // Today as a new member sees it; the rest without padlocks.
        PurchasesService.instance.isPro.value = slide.name != '02_today';
        final key = GlobalKey();
        // The time on the phone's status bar, so that Today greets the
        // morning.
        final now = DateTime.now();
        await withClock(
          Clock.fixed(DateTime(now.year, now.month, now.day, 9, 41)),
          () async {
            await tester.pumpWidget(
              RepaintBoundary(
                key: key,
                child: MaterialApp(
                  theme: buildAppTheme(),
                  debugShowCheckedModeBanner: false,
                  home: Material(
                    type: MaterialType.transparency,
                    child: Stack(
                      children: [
                        _Picture(
                          slide,
                          height: height,
                          tablet: store.contains(RegExp('ipad|tablet')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            // Pictures (the logo, Home's sunrise) decode off the fake clock.
            await tester.runAsync(() async {
              final context = key.currentContext!;
              await precacheImage(
                const AssetImage('assets/rhythm/sunrise.jpg'),
                context,
              );
              for (final pillar in [null, ...Pillar.values]) {
                for (final dark in [false, true]) {
                  if (!context.mounted) return;
                  await precacheImage(
                    PillarFigure.image(pillar, dark: dark),
                    context,
                  );
                }
              }
              await Future<void>.delayed(const Duration(milliseconds: 400));
            });
            for (var i = 0; i < 8; i++) {
              await tester.pump(const Duration(milliseconds: 300));
            }
            // Some pictures are only asked for once their card's data is in
            // (Home's sunrise): a second real pause lets them decode.
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 600)),
            );
            for (var i = 0; i < 3; i++) {
              await tester.pump(const Duration(milliseconds: 300));
            }
          },
        );
        final error = tester.takeException();
        if (error != null) debugPrint('${slide.name}: $error');
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: ratio);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          final out = Directory('build/store_listing/$store')
            ..createSync(recursive: true);
          File(
            '${out.path}/${slide.name}.png',
          ).writeAsBytesSync(png!.buffer.asUint8List());
        });
      });
    }
  }

  testWidgets('store listing: play banner', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1024, 500);
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          theme: buildAppTheme(),
          debugShowCheckedModeBanner: false,
          home: const Material(child: _Banner()),
        ),
      ),
    );
    await tester.runAsync(
      () => PillarFigure.precache(tester.element(find.byType(_Banner))),
    );
    await tester.pump();
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final out = Directory('build/store_listing/play')
        ..createSync(recursive: true);
      File(
        '${out.path}/banner_1024x500.png',
      ).writeAsBytesSync(png!.buffer.asUint8List());
    });
  });
}
