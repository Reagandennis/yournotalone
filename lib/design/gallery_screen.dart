import 'package:flutter/material.dart';

import '../adaptive/icons.dart';
import '../auth/intro_screen.dart';
import '../brand.dart';
import 'components.dart';
import 'illustration.dart';
import 'pillar_figure.dart';
import 'pillars_mark.dart';
import 'tokens.dart';

/// Every piece of the design system on one screen, for looking at. Debug
/// builds only: it is reached from the foot of Settings, or first thing in
/// a build made with --dart-define=DESIGN_GALLERY=true (see main.dart). Its
/// words are for the people building the app, so they are not translated.
class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key, this.exitTo});

  /// Where the back button goes when the gallery is the first screen.
  final Widget? exitTo;

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  var _tab = 0;
  var _tag = 0;

  static const _names = {
    Pillar.journal: 'Journal & mood',
    Pillar.meditate: 'Meditate',
    Pillar.recovery: 'Recovery',
    Pillar.wellbeing: 'Wellbeing',
  };

  void _leave() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else if (widget.exitTo != null) {
      navigator.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => widget.exitTo!),
      );
    }
  }

  Widget _section(String title, List<Widget> children) => Padding(
    padding: const EdgeInsets.only(top: Space.xxl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(title),
        const SizedBox(height: Space.m),
        ...children,
      ],
    ),
  );

  Widget _swatch(String name, Color fill, Color text) => Expanded(
    child: Container(
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(Radii.card),
      ),
      child: Text(
        name,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: text,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final t = context.type;
    final inset = MediaQuery.paddingOf(context);
    return Scaffold(
      backgroundColor: c.background,
      extendBody: true,
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(
          Space.l,
          0,
          Space.l,
          inset.bottom > 0 ? inset.bottom : Space.m,
        ),
        child: GlassTabBar(
          index: _tab,
          onSelect: (i) => setState(() => _tab = i),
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
          ],
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          Space.page,
          inset.top + Space.m,
          Space.page,
          inset.bottom + GlassTabBar.height + Space.xxl,
        ),
        children: [
          PageHeader(
            title: 'Design gallery',
            subtitle: 'Phase 0: the pieces every screen will be built from.',
            back: true,
            onBack: _leave,
            actions: [
              RoundIconButton(
                icon: SysIcons.settings,
                tooltip: 'Settings',
                onPressed: () {},
              ),
            ],
          ),
          _section('The mark', [
            PlainCard(
              padding: const EdgeInsets.all(Space.xl),
              child: Column(
                children: [
                  const PillarsMark(height: 132),
                  const SizedBox(height: Space.l),
                  Text(appName, style: t.display),
                  const SizedBox(height: 2),
                  Text(
                    "You're not alone",
                    style: t.body.copyWith(color: c.textMuted),
                  ),
                  const SizedBox(height: Space.xl),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: const [
                      PillarsMark(height: 64),
                      SizedBox(width: Space.xl),
                      PillarsMark(height: 44),
                      SizedBox(width: Space.xl),
                      PillarsMark(height: 28),
                    ],
                  ),
                ],
              ),
            ),
          ]),
          _section('The four, as themselves', [
            Row(
              children: [
                for (final pillar in Pillar.values)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: LayoutBuilder(
                        builder: (context, box) =>
                            PillarFigure(pillar, width: box.maxWidth),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: Space.l),
            // The welcome can't be seen by someone signed in.
            PillButton(
              label: 'Open the welcome screen',
              kind: PillButtonKind.secondary,
              expand: true,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const IntroScreen()),
              ),
            ),
          ]),
          _section('Four pillars, two strengths each', [
            for (final pillar in Pillar.values) ...[
              Row(
                children: [
                  _swatch(
                    _names[pillar]!,
                    context.tone(pillar).solid,
                    context.tone(pillar).onSolid,
                  ),
                  const SizedBox(width: Space.s),
                  _swatch(
                    'Soft',
                    context.tone(pillar).soft,
                    context.tone(pillar).onSoft,
                  ),
                ],
              ),
              const SizedBox(height: Space.s),
            ],
          ]),
          _section('Type', [
            PlainCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Display 28', style: t.display),
                  const SizedBox(height: Space.s),
                  Text('Title 22', style: t.title),
                  const SizedBox(height: Space.s),
                  Text('Heading 17', style: t.heading),
                  const SizedBox(height: Space.s),
                  Text(
                    'Body 15. Short practices for stress, sleep and hard '
                    'days, and real therapists when you want one.',
                    style: t.body,
                  ),
                  const SizedBox(height: Space.s),
                  Text('Label 13', style: t.label),
                  const SizedBox(height: Space.s),
                  Text('Caption 12 · 5 min · Today', style: t.caption),
                ],
              ),
            ),
          ]),
          _section('Buttons', [
            PillButton(
              label: 'Start today’s practice',
              onPressed: () {},
              expand: true,
            ),
            const SizedBox(height: Space.s),
            PillButton(
              label: 'Book a session',
              icon: Icons.event_available_rounded,
              kind: PillButtonKind.secondary,
              onPressed: () {},
              expand: true,
            ),
            const SizedBox(height: Space.s),
            Wrap(
              spacing: Space.s,
              runSpacing: Space.s,
              children: [
                PillButton(label: 'Save', compact: true, onPressed: () {}),
                PillButton(
                  label: 'Later',
                  compact: true,
                  kind: PillButtonKind.secondary,
                  onPressed: () {},
                ),
                const PillButton(label: 'Off', compact: true, onPressed: null),
                PillButton(
                  label: 'Skip',
                  compact: true,
                  kind: PillButtonKind.quiet,
                  onPressed: () {},
                ),
              ],
            ),
          ]),
          _section('Hero card: one to a screen', [
            HeroCard(
              pillar: Pillar.meditate,
              eyebrow: 'Today’s practice · 5 min',
              title: 'A slower breath',
              body: 'Chosen for a tense afternoon.',
              action: 'Begin',
              actionIcon: SysIcons.play,
              art: SceneArt(
                Scene.meditate,
                size: HeroCard.artSize,
                on: context.tone(Pillar.meditate),
              ),
              onTap: () {},
            ),
            const SizedBox(height: Space.m),
            HeroCard(
              pillar: Pillar.journal,
              eyebrow: 'Check in',
              title: 'How are you, really?',
              body: 'Ten seconds. It shapes what we suggest.',
              action: 'Check in',
              art: SceneArt(
                Scene.journal,
                size: HeroCard.artSize,
                on: context.tone(Pillar.journal),
              ),
              onTap: () {},
            ),
            const SizedBox(height: Space.m),
            HeroCard(
              pillar: Pillar.recovery,
              eyebrow: 'Day 12',
              title: 'One more step',
              body: 'Your streak is the longest yet.',
              action: 'Log today',
              art: SceneArt(
                Scene.recovery,
                size: HeroCard.artSize,
                on: context.tone(Pillar.recovery),
              ),
              onTap: () {},
            ),
            const SizedBox(height: Space.m),
            HeroCard(
              pillar: Pillar.wellbeing,
              eyebrow: 'Tonight',
              title: 'Rain on a tin roof',
              body: 'Forty minutes, then it fades out.',
              action: 'Listen',
              actionIcon: SysIcons.play,
              art: SceneArt(
                Scene.wellbeing,
                size: HeroCard.artSize,
                on: context.tone(Pillar.wellbeing),
              ),
              onTap: () {},
            ),
          ]),
          _section('Plain cards: everything else', [
            PlainTile(
              icon: Icons.edit_note_rounded,
              pillar: Pillar.journal,
              title: 'Write it down',
              subtitle: 'Last entry on Tuesday',
              onTap: () {},
            ),
            const SizedBox(height: Space.s),
            PlainTile(
              icon: Icons.self_improvement_rounded,
              pillar: Pillar.meditate,
              title: 'Body scan',
              subtitle: '12 min · Sleep',
              locked: true,
              lockedLabel: 'Needs a plan',
              onTap: () {},
            ),
            const SizedBox(height: Space.s),
            PlainTile(
              icon: Icons.trending_up_rounded,
              pillar: Pillar.recovery,
              title: 'Recovery tracker',
              subtitle: '12 days',
              onTap: () {},
            ),
            const SizedBox(height: Space.s),
            PlainTile(
              icon: Icons.graphic_eq_rounded,
              pillar: Pillar.wellbeing,
              title: 'Sounds',
              subtitle: 'Rain, waves, brown noise',
              onTap: () {},
            ),
            const SizedBox(height: Space.s),
            PlainCard(
              child: Row(
                children: [
                  const SceneArt(Scene.rest, size: 84),
                  const SizedBox(width: Space.l),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Nothing saved yet', style: t.heading),
                        const SizedBox(height: 2),
                        Text(
                          'Tap the bookmark on anything to keep it here.',
                          style: t.caption.copyWith(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ]),
          _section('Tags', [
            Wrap(
              spacing: Space.s,
              runSpacing: Space.s,
              children: [
                for (final (i, name) in const [
                  'Stress',
                  'Sleep',
                  'Focus',
                  'Low mood',
                  'Under 5 min',
                ].indexed)
                  TagPill(
                    label: name,
                    selected: i == _tag,
                    onTap: () => setState(() => _tag = i),
                  ),
              ],
            ),
          ]),
          _section('Drawings', [
            PlainCard(
              child: Wrap(
                alignment: WrapAlignment.spaceEvenly,
                runSpacing: Space.l,
                children: [
                  for (final scene in Scene.values)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SceneArt(scene, size: 148),
                        Text(scene.name, style: t.caption),
                      ],
                    ),
                ],
              ),
            ),
          ]),
          _section('Glass: the tab bar and sheets only', [
            ClipRRect(
              borderRadius: BorderRadius.circular(Radii.hero),
              // As tall as the sheet needs, with the picture filling in
              // behind it.
              child: ColoredBox(
                color: context.tone(Pillar.meditate).solid,
                child: Stack(
                  children: [
                    PositionedDirectional(
                      start: 12,
                      top: 0,
                      child: SceneArt(
                        Scene.today,
                        size: 170,
                        on: context.tone(Pillar.meditate),
                      ),
                    ),
                    PositionedDirectional(
                      end: 8,
                      top: 28,
                      child: SceneArt(
                        Scene.therapy,
                        size: 150,
                        on: context.tone(Pillar.meditate),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 132, 16, 16),
                      child: GlassSurface(
                        padding: const EdgeInsets.all(Space.l),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('A sheet', style: t.heading),
                            const SizedBox(height: 2),
                            Text(
                              'What is behind shows through, blurred.',
                              style: t.caption.copyWith(
                                fontSize: 13,
                                color: c.ink.withValues(alpha: 0.78),
                              ),
                            ),
                            const SizedBox(height: Space.m),
                            PillButton(
                              label: 'Done',
                              compact: true,
                              onPressed: () {},
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}
