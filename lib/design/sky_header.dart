import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../adaptive/icons.dart';
import '../brand.dart';
import 'components.dart';
import 'pillar_figure.dart';
import 'tokens.dart';

/// The top of a page the pillars live on: a [sky] up behind the status bar,
/// the page's name and a line on it, and one of the pillars looking up from
/// behind the page (or several, in a row under the words: [stage]).
///
/// Goes first in a list with no padding at its sides or top. On a wide
/// screen it is a [banner] with round corners instead, inside the padding.
class SkyHeader extends StatelessWidget {
  const SkyHeader({
    super.key,
    required this.sky,
    this.title,
    this.titleLines,
    this.titleSize,
    this.eyebrow,
    this.line,
    this.below,
    this.words,
    this.friend,
    this.figure,
    this.stage = const [],
    this.stageWidth = 64,
    this.back = false,
    this.middle,
    this.action,
    this.hill = true,
    this.overlap = 0,
    this.banner = false,
  });

  final Sky sky;
  final String? title;
  final int? titleLines;
  final double? titleSize;

  /// The small line above [title].
  final String? eyebrow;

  /// The line under [title].
  final String? line;

  /// Under the words, beside the pillar: a button.
  final Widget? below;

  /// In place of the eyebrow, title and line.
  final Widget? words;

  /// The pillar beside the words.
  final Pillar? friend;

  /// How wide [friend] is, if not [figureWidth]; never wider than that.
  final double? figure;

  /// Pillars in a row under the words, each [stageWidth] wide.
  final List<Pillar> stage;
  final double stageWidth;

  /// Whether this screen was pushed and so has a way back.
  final bool back;

  /// Between the way back and the end of the row: step dots.
  final Widget? middle;

  /// A round button in the top corner.
  final Widget? action;

  /// Whether the page rises in front of the pillars in a low hill. Without
  /// it the sky ends in a straight edge.
  final bool hill;

  /// How far the sky runs on under what follows it.
  final double overlap;
  final bool banner;

  /// How far the hill stands above the foot of the sky in the middle.
  static const hillHeight = 24.0;

  /// How wide [friend] is: less on a narrow phone, or with large text, when
  /// the words need the room.
  static double figureWidth(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 360 &&
          MediaQuery.textScalerOf(context).scale(1) <= 1.15
      ? 136
      : 100;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final t = context.type;
    final figure = friend == null
        ? 0.0
        : math.min(this.figure ?? double.infinity, figureWidth(context));
    final rises = hill && !banner;
    final foot = rises ? hillHeight : 0.0;
    // The pillar's face, and as much more as the hill hides.
    final seen = figure * 1.26 + foot * 0.7;
    final stageSeen = stage.isEmpty ? 0.0 : stageWidth * 1.3 + foot;
    final top = (banner ? 0.0 : MediaQuery.paddingOf(context).top) + Space.m;
    final hasBar = back || middle != null;
    final end = EdgeInsetsDirectional.only(end: figure);
    // Clear of the round button in the corner.
    final besideAction = EdgeInsetsDirectional.only(
      top: banner ? 28 : 12,
      end: action == null || hasBar ? 0 : 56,
    );

    final lines =
        words ??
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (eyebrow != null) ...[
              Padding(
                padding: hasBar ? EdgeInsets.zero : besideAction,
                child: Text(eyebrow!, style: t.label.copyWith(color: sky.on)),
              ),
              const SizedBox(height: Space.s),
            ] else if (!hasBar)
              SizedBox(height: banner ? 28 : 12),
            if (title != null)
              Padding(
                padding: end,
                child: Semantics(
                  header: true,
                  child: WholeWords(
                    title!,
                    maxLines: titleLines,
                    style: t.display.copyWith(
                      fontSize: titleSize ?? (banner ? 40 : null),
                      color: sky.on,
                    ),
                  ),
                ),
              ),
            if (line != null) ...[
              const SizedBox(height: Space.s),
              Padding(
                padding: end,
                child: Text(
                  line!,
                  style: t.body.copyWith(
                    fontSize: 15,
                    height: 1.4,
                    color: sky.on,
                  ),
                ),
              ),
            ],
            if (below != null) ...[
              const SizedBox(height: Space.m),
              Padding(padding: end, child: below),
            ],
          ],
        );

    final header = Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedPositioned(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
          // Far enough up that pulling the page down shows more sky.
          top: banner ? 0 : -600,
          left: 0,
          right: 0,
          bottom: -overlap,
          child: CustomPaint(
            painter: SkyPainter(
              sky,
              centre: stage.isNotEmpty
                  ? 0.5
                  : banner
                  ? 0.86
                  : 0.74,
              drop: overlap + 40,
              // Round a row of them, with the sky showing past it.
              radius: stage.isEmpty ? 270 : stage.length * stageWidth * 0.66,
            ),
          ),
        ),
        if (friend != null)
          PositionedDirectional(
            end: banner ? Space.xxl : Space.l,
            bottom: 0,
            width: figure,
            height: seen,
            child: PillarPeek(friend!, width: figure),
          ),
        if (stage.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: stageSeen,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final (i, pillar) in stage.indexed) ...[
                  if (i > 0) SizedBox(width: stageWidth * 0.1),
                  SizedBox(
                    width: stageWidth,
                    height: stageSeen,
                    child: PillarPeek(pillar, width: stageWidth),
                  ),
                ],
              ],
            ),
          ),
        if (rises)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: hillHeight,
            child: CustomPaint(painter: HillPainter(c.background, hillHeight)),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            Space.page,
            top,
            Space.page,
            stage.isEmpty ? Space.xl + foot : 0,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              // Room for the round button, then the pillar under it.
              minHeight: friend == null
                  ? 0
                  : 44 + Space.s + seen - Space.xl - foot,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasBar) ...[
                  if (banner) const SizedBox(height: Space.s),
                  SizedBox(
                    height: 44,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (back)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: RoundIconButton(
                              icon: SysIcons.back,
                              tooltip: MaterialLocalizations.of(
                                context,
                              ).backButtonTooltip,
                              onPressed: () => Navigator.of(context).maybePop(),
                            ),
                          ),
                        ?middle,
                      ],
                    ),
                  ),
                  if (title != null || words != null)
                    const SizedBox(height: Space.l),
                ],
                lines,
                if (stage.isNotEmpty) SizedBox(height: Space.l + stageSeen),
              ],
            ),
          ),
        ),
        if (action != null)
          PositionedDirectional(top: top, end: Space.page, child: action!),
      ],
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: c.systemOverlayStyle.copyWith(
        statusBarBrightness: sky.isDark ? Brightness.dark : Brightness.light,
        statusBarIconBrightness: sky.isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: banner
          ? ClipRRect(
              borderRadius: BorderRadius.circular(Radii.hero),
              child: header,
            )
          : header,
    );
  }
}

/// A page with a [SkyHeader] and [children] under it, scrolling together.
/// The header runs to the edges of a phone; on a wide screen the whole of
/// it is a column no wider than [maxWidth].
class SkyPage extends StatelessWidget {
  const SkyPage({
    super.key,
    required this.header,
    required this.children,
    required this.maxWidth,
    this.keyboardDismiss = ScrollViewKeyboardDismissBehavior.manual,
    this.padding = const EdgeInsets.fromLTRB(
      Space.page,
      Space.l,
      Space.page,
      Space.xxl,
    ),
  });

  /// Builds the header, told whether it is to be a banner.
  final Widget Function(bool banner) header;
  final List<Widget> children;
  final double maxWidth;
  final ScrollViewKeyboardDismissBehavior keyboardDismiss;

  /// Around [children]; the sides also hold a banner.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final banner = isBanner(context, maxWidth);
    return SafeArea(
      top: banner,
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: CustomScrollView(
            keyboardDismissBehavior: keyboardDismiss,
            slivers: slivers(
              context,
              banner: banner,
              header: header(banner),
              padding: padding,
              children: children,
            ),
          ),
        ),
      ),
    );
  }

  /// Whether a header in a column [maxWidth] wide would stop short of the
  /// edges of the screen, or be stretched across a tablet.
  static bool isBanner(BuildContext context, double maxWidth) {
    final width = MediaQuery.sizeOf(context).width;
    return width >= 600 || width > maxWidth;
  }

  /// [header] and [children] as slivers, for a page with a scroll view of
  /// its own.
  static List<Widget> slivers(
    BuildContext context, {
    required bool banner,
    required Widget header,
    required EdgeInsets padding,
    required List<Widget> children,
  }) => [
    SliverPadding(
      padding: banner
          ? EdgeInsets.fromLTRB(padding.left, Space.m, padding.right, 0)
          : EdgeInsets.zero,
      sliver: SliverToBoxAdapter(child: header),
    ),
    SliverPadding(
      padding: padding.copyWith(
        bottom: padding.bottom + MediaQuery.paddingOf(context).bottom,
      ),
      sliver: SliverList.list(children: children),
    ),
  ];
}
