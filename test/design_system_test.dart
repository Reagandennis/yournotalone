import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yournotalone/brand.dart';
import 'package:yournotalone/design/components.dart';
import 'package:yournotalone/design/gallery_screen.dart';
import 'package:yournotalone/design/pillar_figure.dart';
import 'package:yournotalone/design/sky_header.dart';
import 'package:yournotalone/design/pillars_mark.dart';
import 'package:yournotalone/design/tokens.dart';
import 'package:yournotalone/splash_screen.dart';

/// WCAG contrast between two opaque colours.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (hi, lo) = la > lb ? (la, lb) : (lb, la);
  return (hi + 0.05) / (lo + 0.05);
}

Widget _app(Widget child, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: buildAppTheme(brightness),
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  group('pillar tones', () {
    for (final (mode, colours) in [
      ('light', BrandColors.light),
      ('dark', BrandColors.dark),
    ]) {
      for (final pillar in Pillar.values) {
        test('${pillar.name} reads on both its fills, $mode', () {
          final tone = pillar.tone(colours);
          expect(
            _contrast(tone.onSolid, tone.solid),
            greaterThanOrEqualTo(4.5),
          );
          expect(_contrast(tone.onSoft, tone.soft), greaterThanOrEqualTo(4.5));
          expect(_contrast(tone.onWash, tone.wash), greaterThanOrEqualTo(4.5));
          // The pill at the foot of a hero card swaps the two.
          expect(
            _contrast(tone.solid, tone.onSolid),
            greaterThanOrEqualTo(4.5),
          );
        });

        test('${pillar.name} hero card stands off the page, $mode', () {
          final tone = pillar.tone(colours);
          expect(_contrast(tone.solid, colours.background), greaterThan(1.4));
        });
      }
    }

    test('the type scale steps down in size', () {
      const type = AppType(BrandColors.light);
      final sizes = [
        type.display,
        type.title,
        type.heading,
        type.body,
        type.label,
        type.caption,
      ].map((s) => s.fontSize!).toList();
      expect(sizes, [28, 22, 17, 15, 13, 12]);
    });
  });

  group('the mark', () {
    testWidgets('is flat when small and glass when large', (tester) async {
      await tester.pumpWidget(
        _app(
          const Column(
            children: [PillarsMark(height: 44), PillarsMark(height: 150)],
          ),
        ),
      );
      final finishes = tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byType(PillarsMark),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((paint) => (paint.painter! as PillarsMarkPainter).finish);
      expect(finishes, [MarkFinish.flat, MarkFinish.glass]);
    });

    testWidgets('turns its ink column off-white in the dark', (tester) async {
      await tester.pumpWidget(
        _app(const PillarsMark(height: 44), brightness: Brightness.dark),
      );
      final painter =
          tester
                  .widget<CustomPaint>(
                    find.descendant(
                      of: find.byType(PillarsMark),
                      matching: find.byType(CustomPaint),
                    ),
                  )
                  .painter!
              as PillarsMarkPainter;
      expect(painter.colours, PillarsMark.darkColours);
      expect(painter.colours[2].computeLuminance(), greaterThan(0.8));
    });

    test('each column stays inside its own box', () {
      for (final width in [6.0, 40.0, 213.0]) {
        final height = width * PillarsMarkPainter.columnHeight;
        const origin = Offset(10, 20);
        final bounds = PillarsMarkPainter.column(
          origin,
          width,
          height,
        ).getBounds();
        final box = (origin & Size(width, height)).inflate(0.01);
        expect(box.contains(bounds.topLeft), isTrue, reason: '$bounds');
        expect(box.contains(bounds.bottomRight), isTrue, reason: '$bounds');
        final detail = PillarsMarkPainter.detail(
          origin,
          width,
          height,
        ).getBounds();
        expect(bounds.inflate(0.01).contains(detail.topLeft), isTrue);
        expect(bounds.inflate(0.01).contains(detail.bottomRight), isTrue);
      }
    });

    testWidgets('paints at every size it is used at, rising or standing', (
      tester,
    ) async {
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          _app(
            SingleChildScrollView(
              child: Column(
                children: [
                  for (final height in [14.0, 28.0, 44.0, 96.0, 150.0, 236.0])
                    PillarsMark(height: height),
                  const PillarsMark(height: 120, rise: [1, 0.6, 0.2, 0]),
                ],
              ),
            ),
            brightness: brightness,
          ),
        );
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('components', () {
    testWidgets('a hero card is one button, with its words', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(
          Padding(
            padding: const EdgeInsets.all(20),
            child: HeroCard(
              pillar: Pillar.meditate,
              eyebrow: 'Today',
              title: 'A slower breath',
              body: 'Five minutes.',
              action: 'Begin',
              friend: HeroCard.friendOf(Pillar.meditate),
              onTap: () => taps++,
            ),
          ),
        ),
      );
      for (final words in [
        'Today',
        'A slower breath',
        'Five minutes.',
        'Begin',
      ]) {
        expect(find.text(words), findsOneWidget);
      }
      // The pill is part of the card, not a second button inside it.
      await tester.tap(find.text('Begin'));
      await tester.tap(find.text('A slower breath'));
      expect(taps, 2);
      expect(
        find.descendant(
          of: find.byType(HeroCard),
          matching: find.byType(TextButton),
        ),
        findsNothing,
      );
      final card = tester.widget<Material>(
        find.descendant(
          of: find.byType(HeroCard),
          matching: find.byType(Material),
        ),
      );
      expect(card.color, Pillar.meditate.tone(BrandColors.light).solid);
    });

    testWidgets('a locked tile shows the lock in place of the chevron', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          Column(
            children: [
              PlainTile(
                title: 'Open',
                icon: Icons.spa_rounded,
                pillar: Pillar.meditate,
                onTap: () {},
              ),
              PlainTile(
                title: 'Locked',
                icon: Icons.spa_rounded,
                locked: true,
                lockedLabel: 'Needs a plan',
                onTap: () {},
              ),
            ],
          ),
        ),
      );
      expect(find.byType(LockMark), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
      // Read out as one thing: what it is, and that it is locked.
      expect(
        tester.getSemantics(find.text('Locked')).label,
        allOf(contains('Locked'), contains('Needs a plan')),
      );
      handle.dispose();
    });

    testWidgets('a button with nothing to do is switched off', (tester) async {
      var presses = 0;
      await tester.pumpWidget(
        _app(
          Column(
            children: [
              PillButton(label: 'Go', onPressed: () => presses++),
              const PillButton(label: 'Wait', onPressed: null),
            ],
          ),
        ),
      );
      await tester.tap(find.text('Go'));
      await tester.tap(find.text('Wait'));
      expect(presses, 1);
      // Tall enough to hit with a thumb.
      expect(tester.getSize(find.widgetWithText(PillButton, 'Go')).height, 52);
    });

    testWidgets('the header has a way back only on a pushed screen', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  const PageHeader(title: 'Today'),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const Scaffold(
                          body: PageHeader(title: 'Meditate', back: true),
                        ),
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.byType(RoundIconButton), findsNothing);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Meditate'), findsOneWidget);
      await tester.tap(find.byType(RoundIconButton));
      await tester.pumpAndSettle();
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Meditate'), findsNothing);
    });

    testWidgets('glass blurs what is behind it, and turns solid when the '
        'phone asks for more contrast', (tester) async {
      Widget glass({required bool highContrast}) => MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(highContrast: highContrast),
            child: const Scaffold(
              body: Center(child: GlassSurface(child: Text('sheet'))),
            ),
          ),
        ),
      );
      await tester.pumpWidget(glass(highContrast: false));
      expect(find.byType(BackdropFilter), findsOneWidget);
      await tester.pumpWidget(glass(highContrast: true));
      expect(find.byType(BackdropFilter), findsNothing);
      final panel = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(GlassSurface),
          matching: find.byType(DecoratedBox),
        ),
      );
      expect(
        (panel.decoration as BoxDecoration).color,
        BrandColors.light.sheet,
      );
    });

    testWidgets('the tab bar says which tab is on and reports taps', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var index = 0;
      await tester.pumpWidget(
        _app(
          StatefulBuilder(
            builder: (context, setState) => Padding(
              padding: const EdgeInsets.all(16),
              child: GlassTabBar(
                index: index,
                onSelect: (i) => setState(() => index = i),
                tabs: const [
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
                ],
              ),
            ),
          ),
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Today')),
        isSemantics(isButton: true, isSelected: true, hasSelectedState: true),
      );
      await tester.tap(find.text('Explore'));
      await tester.pumpAndSettle();
      expect(index, 1);
      expect(find.byIcon(Icons.explore_rounded), findsOneWidget);
      expect(find.byIcon(Icons.wb_sunny_outlined), findsOneWidget);
      // Each tab is a full thumb's worth.
      expect(
        tester.getSize(find.bySemanticsLabel('Explore')).height,
        greaterThanOrEqualTo(48),
      );
      handle.dispose();
    });
  });

  group('the pillar figures', () {
    test('words read on every sky and every ring of its sun', () {
      for (final c in [BrandColors.light, BrandColors.dark]) {
        for (var hour = 0; hour < 24; hour++) {
          final sky = Sky.at(hour, c);
          for (final colour in [sky.ground, ...sky.bands]) {
            expect(
              _contrast(sky.on, colour),
              greaterThanOrEqualTo(4.5),
              reason: 'at $hour',
            );
          }
        }
        // Nor on the pages of the four, which have a sky each.
        for (final pillar in Pillar.values) {
          final sky = Sky.of(pillar.tone(c), c);
          for (final colour in [sky.ground, ...sky.bands]) {
            expect(
              _contrast(sky.on, colour),
              greaterThanOrEqualTo(4.5),
              reason: '$pillar',
            );
          }
        }
        // The welcome keeps its words on the ground, off the sun.
        final welcome = Sky.welcome(c);
        expect(_contrast(welcome.on, welcome.ground), greaterThan(4.5));
      }
    });

    test('the sky is never bright in the dark, or in the small hours', () {
      for (var hour = 0; hour < 24; hour++) {
        expect(Sky.at(hour, BrandColors.dark), Sky.night);
      }
      expect(Sky.at(3, BrandColors.light), Sky.night);
      expect(Sky.at(9, BrandColors.light), Sky.day);
      expect(Sky.at(19, BrandColors.light), Sky.evening);
      expect(Sky.at(22, BrandColors.light), Sky.night);
    });

    testWidgets('a page top keeps its words clear of the pillar, on a small '
        'phone with large text too', (tester) async {
      addTearDown(tester.view.reset);
      for (final (width, scale) in [(390.0, 1.0), (320.0, 1.3), (320.0, 2.0)]) {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(width, 700);
        await tester.pumpWidget(
          _app(
            MediaQuery(
              data: MediaQueryData(
                size: Size(width, 700),
                textScaler: TextScaler.linear(scale),
              ),
              child: SkyPage(
                maxWidth: 640,
                header: (banner) => SkyHeader(
                  sky: Sky.day,
                  back: true,
                  title: 'Meditations & breathing',
                  line: 'A few quiet minutes, with guidance.',
                  friend: Pillar.meditate,
                  banner: banner,
                ),
                children: const [Text('Under it')],
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final figure = tester.getRect(find.byType(PillarFigure));
        for (final words in [
          'Meditations & breathing',
          'A few quiet minutes, with guidance.',
        ]) {
          expect(
            tester.getRect(find.text(words)).right,
            lessThanOrEqualTo(figure.left),
            reason: '$words at $width, $scale',
          );
        }
        // The whole sky is above what follows it.
        expect(
          tester.getTopLeft(find.text('Under it')).dy,
          greaterThanOrEqualTo(tester.getRect(find.byType(SkyHeader)).bottom),
        );
      }
    });

    test('no card has its own pillar for a friend', () {
      for (final pillar in Pillar.values) {
        expect(HeroCard.friendOf(pillar), isNot(pillar));
        // Nor, on a hard day, the laughing one.
        final gentle = HeroCard.friendOf(pillar, gentle: true);
        expect(gentle, isNot(pillar));
        expect(gentle, isNot(Pillar.wellbeing));
      }
    });

    testWidgets('all of them load, in both modes, and say nothing', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      for (final brightness in Brightness.values) {
        await tester.pumpWidget(
          _app(
            Row(
              children: [
                for (final pillar in Pillar.values)
                  PillarFigure(pillar, width: 60),
              ],
            ),
            brightness: brightness,
          ),
        );
        await tester.runAsync(
          () => PillarFigure.precache(tester.element(find.byType(Row).first)),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        for (final image in tester.widgetList<RawImage>(
          find.byType(RawImage),
        )) {
          expect(image.image, isNotNull);
          expect(
            image.image!.height / image.image!.width,
            closeTo(PillarFigure.aspect, 0.001),
          );
        }
        expect(find.byType(RawImage), findsNWidgets(4));
      }
      expect(tester.getSemantics(find.byType(Row).first).label, isEmpty);
      handle.dispose();
    });

    testWidgets('looks over a low edge, and stands on a far one', (
      tester,
    ) async {
      Future<Rect> peek(double height) async {
        await tester.pumpWidget(
          _app(
            SizedBox(
              width: 100,
              height: height,
              child: const PillarPeek(Pillar.meditate, width: 100),
            ),
          ),
        );
        final box = tester.getRect(find.byType(PillarPeek));
        return tester
            .getRect(find.byType(PillarFigure))
            .shift(-box.topLeft);
      }

      expect((await peek(130)).top, 0);
      expect((await peek(400)).bottom, 400);
    });
  });

  group('the gallery', () {
    for (final (name, size, scale) in [
      ('a small phone', const Size(320, 568), 1.0),
      ('a large phone with large text', const Size(430, 932), 1.5),
    ]) {
      testWidgets('lays out on $name without overflowing', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        for (final brightness in Brightness.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: buildAppTheme(brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: const GalleryScreen(),
            ),
          );
          // Scroll through all of it: a list only lays out what is near.
          final list = find.byType(Scrollable).first;
          for (var i = 0; i < 40; i++) {
            await tester.drag(list, const Offset(0, -400));
            await tester.pump();
            final problem = tester.takeException();
            expect(
              problem,
              isNull,
              reason: problem is FlutterError ? problem.toStringDeep() : '',
            );
          }
        }
      });
    }

    testWidgets('its back button leaves for the app when it is the first '
        'screen', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const GalleryScreen(exitTo: Scaffold(body: Text('THE APP'))),
        ),
      );
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('THE APP'), findsOneWidget);
      expect(find.byType(GalleryScreen), findsNothing);
    });
  });

  group('the splash', () {
    testWidgets('raises the four columns, then names the app', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: const SplashScreen(next: Scaffold(body: Text('NEXT'))),
        ),
      );
      PillarRow mark() => tester.widget<PillarRow>(find.byType(PillarRow));
      // Nothing has come up yet, and the name is still unseen.
      expect(mark().rise, everyElement(0));
      Opacity nameOpacity() => tester.widget<Opacity>(
        find.ancestor(of: find.text(appName), matching: find.byType(Opacity)),
      );
      expect(nameOpacity().opacity, 0);

      // Part-way: red is up, yellow is still on its way.
      await tester.pump(const Duration(milliseconds: 1000));
      expect(mark().rise!.first, greaterThan(0.99));
      expect(mark().rise!.last, inExclusiveRange(0, 1));
      expect(
        mark().rise,
        orderedEquals([...mark().rise!]..sort((a, b) => b.compareTo(a))),
      );

      await tester.pump(const Duration(milliseconds: 1600));
      expect(mark().rise, everyElement(1));
      expect(nameOpacity().opacity, 1);
      expect(find.text("You're not alone"), findsOneWidget);

      // Let the hand-over finish so no timer outlives the test.
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      expect(find.text('NEXT'), findsOneWidget);
    });

    test('the name on every screen is the one under the icon', () {
      expect(appName, 'MindPillars');
    });
  });

  test('ui.Color luminance is what the contrast check assumes', () {
    // White on black is the largest contrast there is.
    expect(
      _contrast(const ui.Color(0xFFFFFFFF), const ui.Color(0xFF000000)),
      closeTo(21, 0.01),
    );
  });
}
