import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../adaptive/icons.dart';
import '../brand.dart';
import 'pillar_figure.dart';
import 'tokens.dart';

/// The app's building blocks: one button, two cards, one page header, one
/// glass surface. Screens are assembled from these, so the same thing looks
/// and behaves the same wherever it turns up.

enum PillButtonKind {
  /// The one thing to do on a screen: an ink fill.
  primary,

  /// Something else you could do: a quiet wash.
  secondary,

  /// A way out or a detail: words alone.
  quiet,
}

/// The app's button: a pill. One [PillButtonKind.primary] to a screen.
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = PillButtonKind.primary,
    this.icon,
    this.compact = false,
    this.expand = false,
    this.fill,
    this.foreground,
  });

  final String label;

  /// Null draws the button switched off.
  final VoidCallback? onPressed;
  final PillButtonKind kind;
  final IconData? icon;

  /// 40 high instead of 52, for a button inside a card or a row.
  final bool compact;

  /// As wide as it is allowed to be.
  final bool expand;

  /// Colours for a button sitting on a solid card instead of the page.
  final Color? fill;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final (Color background, Color text) = switch (kind) {
      PillButtonKind.primary => (fill ?? c.ink, foreground ?? c.onInk),
      PillButtonKind.secondary => (
        fill ?? c.ink.withValues(alpha: c.isDark ? 0.12 : 0.07),
        foreground ?? c.ink,
      ),
      PillButtonKind.quiet => (Colors.transparent, foreground ?? c.ink),
    };
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: background,
        foregroundColor: text,
        disabledBackgroundColor: kind == PillButtonKind.quiet
            ? Colors.transparent
            : c.border,
        disabledForegroundColor: c.textMuted,
        minimumSize: Size(expand ? double.infinity : 0, compact ? 40 : 52),
        padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 24),
        shape: const StadiumBorder(),
        tapTargetSize: MaterialTapTargetSize.padded,
        textStyle: TextStyle(
          fontFamily: context.appFont,
          fontFamilyFallback: context.appFallback,
          fontSize: compact ? 15 : 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 17 : 20),
            const SizedBox(width: Space.s),
          ],
          Flexible(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }
}

/// The one coloured card on a screen: what to do next, in the colour of
/// the pillar it belongs to, with a drawing.
///
/// The whole card is the button. [action] is the pill at its foot that
/// says what tapping does.
class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.pillar,
    required this.title,
    this.eyebrow,
    this.body,
    this.action,
    this.actionIcon,
    this.onTap,
    this.art,
    this.friend,
    this.minHeight = 176,
    this.bodyLines,
  });

  final Pillar pillar;
  final String title;

  /// The small line above the title: "Today's practice", "5 min".
  final String? eyebrow;
  final String? body;
  final String? action;
  final IconData? actionIcon;
  final VoidCallback? onTap;

  /// A drawing for the trailing corner, usually a SceneArt.
  final Widget? art;

  /// Instead of [art]: one of the four pillars looking up over the foot of
  /// the card. Not [pillar] itself, which would be lost against its own
  /// colour; see [friendOf].
  final Pillar? friend;
  final double minHeight;

  /// The most lines [body] may take; the rest is cut with an ellipsis.
  final int? bodyLines;

  /// The room the drawing takes at the trailing edge.
  static const artSize = 128.0;

  /// The pillar that stands out on [pillar]'s card. The laughing one,
  /// where it can be; on a hard day ([gentle]) never that one, but the calm
  /// one, or the one that listens.
  static Pillar friendOf(Pillar pillar, {bool gentle = false}) => gentle
      ? (pillar == Pillar.meditate ? Pillar.journal : Pillar.meditate)
      : (pillar == Pillar.wellbeing ? Pillar.journal : Pillar.wellbeing);

  @override
  Widget build(BuildContext context) {
    final tone = context.tone(pillar);
    final t = context.type;
    final on = tone.onSolid;
    // On a narrow phone, or with large text, the words need the room.
    final roomy =
        MediaQuery.sizeOf(context).width >= 360 &&
        MediaQuery.textScalerOf(context).scale(1) <= 1.15;
    final room = art == null && friend == null
        ? Space.page
        : friend != null && !roomy
        ? 88.0
        : artSize + 4;
    return Semantics(
      container: true,
      button: onTap != null,
      child: Material(
        color: tone.solid,
        borderRadius: BorderRadius.circular(Radii.hero),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [
                if (friend != null) ...[
                  // A round shape behind it, a shade of the card's own.
                  PositionedDirectional(
                    end: -70,
                    bottom: -100,
                    width: 290,
                    height: 290,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: on.computeLuminance() < 0.5
                            ? Color.lerp(tone.solid, Colors.white, 0.42)
                            : Color.lerp(tone.solid, Colors.black, 0.17),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    end: 10,
                    top: 40,
                    bottom: 0,
                    width: room - 18,
                    child: PillarPeek(friend!, width: room - 18),
                  ),
                ] else if (art != null)
                  PositionedDirectional(
                    end: 4,
                    bottom: 0,
                    width: artSize,
                    height: artSize,
                    child: art!,
                  ),
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    Space.page,
                    Space.page,
                    room,
                    Space.page,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (eyebrow != null) ...[
                        Text(
                          eyebrow!,
                          style: t.label.copyWith(
                            color: on.withValues(alpha: 0.82),
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      WholeWords(title, style: t.title.copyWith(color: on)),
                      if (body != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          body!,
                          maxLines: bodyLines,
                          overflow: bodyLines == null
                              ? null
                              : TextOverflow.ellipsis,
                          style: t.body.copyWith(
                            fontSize: 15,
                            height: 1.4,
                            color: on.withValues(alpha: 0.88),
                          ),
                        ),
                      ],
                      if (action != null) ...[
                        const SizedBox(height: Space.l),
                        // Not a button of its own: the card is.
                        DecoratedBox(
                          decoration: ShapeDecoration(
                            color: on,
                            shape: const StadiumBorder(),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 9,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (actionIcon != null) ...[
                                  Icon(actionIcon, size: 17, color: tone.solid),
                                  const SizedBox(width: 6),
                                ],
                                Flexible(
                                  child: Text(
                                    action!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: t.label.copyWith(
                                      fontSize: 15,
                                      color: tone.solid,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A way into one of the four pillars: its name, what is behind it, and
/// the pillar itself looking up from the foot of the door.
class PillarDoor extends StatelessWidget {
  const PillarDoor({
    super.key,
    required this.pillar,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final Pillar pillar;
  final String title;

  /// What is behind the door, in a few words.
  final String subtitle;
  final VoidCallback? onTap;

  /// The room the pillar takes at the foot of the door.
  static const artSize = 138.0;

  @override
  Widget build(BuildContext context) {
    final tone = context.tone(pillar);
    final t = context.type;
    final on = tone.onWash;
    return Semantics(
      container: true,
      button: onTap != null,
      child: Material(
        color: tone.wash,
        borderRadius: BorderRadius.circular(Radii.hero),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              // The ground it stands on.
              Positioned(
                left: -24,
                right: -24,
                bottom: -78,
                height: 126,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: const OvalBorder(),
                    color: Colors.white.withValues(
                      alpha: context.brand.isDark ? 0.10 : 0.42,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: artSize,
                child: PillarPeek(pillar, width: 106),
              ),
              Padding(
                // The words stay clear of the pillar: longer ones, or
                // larger type, make the door taller.
                padding: const EdgeInsets.fromLTRB(
                  Space.l,
                  Space.l,
                  Space.l,
                  artSize + 10,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: t.heading.copyWith(
                        fontWeight: FontWeight.w700,
                        color: on,
                      ),
                    ),
                    const SizedBox(height: Space.xs),
                    Text(
                      subtitle,
                      style: t.caption.copyWith(fontSize: 13, color: on),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Everything that is not the hero: a plain card on the page.
class PlainCard extends StatelessWidget {
  const PlainCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(Space.l),
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
        side: BorderSide(color: c.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// A plain card laid out as a row: what it is, one line about it, and
/// where it leads.
class PlainTile extends StatelessWidget {
  const PlainTile({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.icon,
    this.pillar,
    this.leading,
    this.trailing,
    this.locked = false,
    this.lockedLabel,
    this.onTap,
  });

  final String title;

  /// A small line above the title saying what kind of thing this is:
  /// "7-day course", "Toolkit".
  final String? eyebrow;
  final String? subtitle;

  /// Drawn in a round holder in [pillar]'s soft colour.
  final IconData? icon;
  final Pillar? pillar;

  /// Instead of [icon]: a drawing, a mood face, a picture.
  final Widget? leading;

  /// Instead of the chevron.
  final Widget? trailing;

  /// Shows the lock in place of the chevron: this needs a plan.
  final bool locked;
  final String? lockedLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final t = context.type;
    return PlainCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: 14),
      // One thing to a screen reader: its name, its line, locked or not.
      child: MergeSemantics(
        child: Row(
          children: [
            if (leading != null || icon != null) ...[
              leading ?? IconHolder(icon: icon!, pillar: pillar),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (eyebrow != null) ...[
                    Text(
                      eyebrow!,
                      style: t.caption.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                  ],
                  Text(title, style: t.heading.copyWith(fontSize: 17)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: t.caption.copyWith(fontSize: 13)),
                  ],
                ],
              ),
            ),
            const SizedBox(width: Space.s),
            if (locked)
              LockMark(label: lockedLabel)
            else
              trailing ??
                  Icon(SysIcons.chevronRight, size: 22, color: c.textMuted),
          ],
        ),
      ),
    );
  }
}

/// An icon in a round holder, in a pillar's soft colour.
class IconHolder extends StatelessWidget {
  const IconHolder({
    super.key,
    required this.icon,
    this.pillar,
    this.size = 44,
  });

  final IconData icon;

  /// Null: the neutral holder, ink on a faint wash.
  final Pillar? pillar;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final tone = pillar == null ? null : context.tone(pillar!);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: tone?.soft ?? c.ink.withValues(alpha: c.isDark ? 0.12 : 0.06),
      ),
      child: Icon(icon, size: size * 0.5, color: tone?.onSoft ?? c.ink),
    );
  }
}

/// The one way the app marks something that needs a plan: a small lock.
class LockMark extends StatelessWidget {
  const LockMark({super.key, this.size = 28, this.on, this.label});

  final double size;

  /// On a solid card: that card's text colour.
  final Color? on;

  /// What a screen reader says for it.
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final colour = on ?? c.ink;
    return Semantics(
      label: label,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: colour.withValues(alpha: c.isDark && on == null ? 0.14 : 0.09),
        ),
        child: Icon(
          Icons.lock_rounded,
          size: size * 0.52,
          color: colour.withValues(alpha: 0.78),
        ),
      ),
    );
  }
}

/// A round button holding one icon: back, close, settings.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;

  /// Also what a screen reader says.
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 22),
      style: IconButton.styleFrom(
        backgroundColor: c.card,
        foregroundColor: c.ink,
        side: BorderSide(color: c.border),
        fixedSize: const Size.square(44),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

/// The top of every screen: a large title on the left, with a round back
/// button above it on a screen you can leave.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.back = false,
    this.onBack,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;

  /// Whether this screen was pushed and so has a way back.
  final bool back;

  /// Pops the screen unless set.
  final VoidCallback? onBack;

  /// Round buttons at the trailing edge, beside the title, or beside the
  /// back button when there is one.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final t = context.type;
    final trailing = [
      for (final action in actions) ...[const SizedBox(width: Space.s), action],
    ];
    final heading = Semantics(
      header: true,
      child: Text(title, style: t.display),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (back) ...[
          Row(
            children: [
              RoundIconButton(
                icon: SysIcons.back,
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: onBack ?? () => Navigator.of(context).maybePop(),
              ),
              const Spacer(),
              ...trailing,
            ],
          ),
          const SizedBox(height: Space.l),
          heading,
        ] else
          Row(
            children: [
              Expanded(child: heading),
              ...trailing,
            ],
          ),
        if (subtitle != null) ...[
          const SizedBox(height: 6),
          Text(subtitle!, style: t.body.copyWith(color: c.textMuted)),
        ],
      ],
    );
  }
}

/// A page with nothing on it yet: the pillar it belongs to, and the line
/// that says what will fill it.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key, required this.pillar});

  final String text;
  final Pillar pillar;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.xl),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PillarBadge(pillar, size: 124),
            const SizedBox(height: Space.l),
            Text(
              text,
              textAlign: TextAlign.center,
              style: context.type.body.copyWith(
                color: context.brand.textMuted,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The heading of a group of cards, with an optional way to see the rest.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title, style: context.type.heading),
          ),
        ),
        if (action != null)
          PillButton(
            label: action!,
            onPressed: onAction,
            kind: PillButtonKind.quiet,
            compact: true,
            foreground: context.brand.blue,
          ),
      ],
    );
  }
}

/// A small pill to pick with: a need, a length, a filter.
class TagPill extends StatelessWidget {
  const TagPill({
    super.key,
    required this.label,
    this.selected = false,
    this.icon,
    this.onTap,
  });

  final String label;
  final bool selected;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final text = selected ? c.onInk : c.ink;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.ink : c.card,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? c.ink : c.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 17, color: text),
                    const SizedBox(width: 6),
                  ],
                  // A long answer on a narrow phone, or in large text,
                  // wraps inside its pill instead of running off the edge.
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        label,
                        style: context.type.label.copyWith(color: text),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Frosted glass: what is behind shows through, blurred. For the tab bar
/// and for sheets, the two things that float over a screen; never for a
/// card in it.
///
/// With Increase Contrast on it is a plain solid surface.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.radius = Radii.hero,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final corners = BorderRadius.circular(radius);
    final solid = MediaQuery.highContrastOf(context);
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        color: solid
            ? c.sheet
            : c.isDark
            ? const Color(0xFF1B3765).withValues(alpha: 0.66)
            : Colors.white.withValues(alpha: 0.70),
        // The lit edge of the glass.
        border: Border.all(
          color: solid
              ? c.border
              : Colors.white.withValues(alpha: c.isDark ? 0.16 : 0.75),
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
    return CustomPaint(
      painter: _LiftPainter(
        radius: radius,
        colour: const Color(
          0xFF0B1A3A,
        ).withValues(alpha: c.isDark ? 0.45 : 0.16),
      ),
      child: ClipRRect(
        borderRadius: corners,
        child: solid
            ? panel
            : BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: panel,
              ),
      ),
    );
  }
}

/// The shadow under a glass surface, drawn only outside its outline so it
/// does not grey the glass itself.
class _LiftPainter extends CustomPainter {
  _LiftPainter({required this.radius, required this.colour});

  final double radius;
  final Color colour;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.save();
    canvas.clipPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect((Offset.zero & size).inflate(60)),
        Path()..addRRect(outline),
      ),
    );
    canvas.drawRRect(
      outline.shift(const Offset(0, 8)),
      Paint()
        ..color = colour
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LiftPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.colour != colour;
}

/// One place in the [GlassTabBar].
@immutable
class GlassTab {
  const GlassTab({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// The tab bar: a glass pill floating over the foot of the screen, the
/// page scrolling on underneath it.
class GlassTabBar extends StatelessWidget {
  const GlassTabBar({
    super.key,
    required this.tabs,
    required this.index,
    required this.onSelect,
  });

  final List<GlassTab> tabs;
  final int index;
  final ValueChanged<int> onSelect;

  /// The bar's own height, without the gap under it.
  static const height = 68.0;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    return GlassSurface(
      radius: height / 2,
      padding: const EdgeInsets.all(6),
      child: Material(
        type: MaterialType.transparency,
        child: SizedBox(
          height: height - 12,
          child: Row(
            children: [
              for (final (i, tab) in tabs.indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == index,
                    label: tab.label,
                    excludeSemantics: true,
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => onSelect(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        curve: Curves.easeOut,
                        decoration: ShapeDecoration(
                          shape: const StadiumBorder(),
                          color: i == index
                              ? c.ink.withValues(alpha: c.isDark ? 0.14 : 0.08)
                              : c.ink.withValues(alpha: 0),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              i == index ? tab.selectedIcon : tab.icon,
                              size: 23,
                              color: i == index ? c.ink : c.textMuted,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tab.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.2,
                                fontWeight: i == index
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: i == index ? c.ink : c.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A title that wraps between words and never inside one: where its
/// longest word is wider than the room (large text on a small phone, a
/// long word in another language), the type comes down until it fits.
class WholeWords extends StatelessWidget {
  const WholeWords(this.text, {super.key, required this.style, this.maxLines});

  final String text;
  final TextStyle style;

  /// The most lines it may take; the rest is cut with an ellipsis.
  final int? maxLines;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      // Measured in the face it is drawn in: the style alone names none.
      final drawn = DefaultTextStyle.of(context).style.merge(style);
      var widest = 0.0;
      for (final word in text.split(RegExp(r'\s+'))) {
        final painter = TextPainter(
          text: TextSpan(text: word, style: drawn),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        if (painter.width > widest) widest = painter.width;
        painter.dispose();
      }
      final fits = widest <= constraints.maxWidth || widest == 0;
      return Text(
        text,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
        style: fits
            ? style
            : style.copyWith(
                fontSize:
                    style.fontSize! * (constraints.maxWidth / widest) * 0.98,
              ),
      );
    },
  );
}
