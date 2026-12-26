import 'package:flutter/material.dart';

import '../brand.dart';

/// The four pillars of the app, in logo order. Each is one area of
/// Explore, and owns one of the logo's colours everywhere it appears: its
/// card on Today, its page header, its icon holder, its place in the mark.
enum Pillar {
  /// Journal and mood: the red pillar.
  journal(Pillars.red),

  /// Meditation and breathing: the blue pillar.
  meditate(Pillars.blue),

  /// Recovery tools: the ink pillar.
  recovery(Pillars.black),

  /// Sounds and winding down: the yellow pillar.
  wellbeing(Pillars.yellow);

  const Pillar(this.logo);

  /// The colour as drawn in the logo. Content declared once names its
  /// accent with it (see [Pillars]).
  final Color logo;

  /// This pillar's colours for the mode [c] is in.
  PillarTone tone(BrandColors c) =>
      (c.isDark ? _darkTones : _lightTones)[index];
}

/// One pillar's colours in one mode. A screen uses a pillar at two
/// strengths and no others: [solid] for the one card that leads the
/// screen, [soft] for the small things that belong to the pillar.
@immutable
class PillarTone {
  const PillarTone({
    required this.solid,
    required this.onSolid,
    required this.soft,
    required this.onSoft,
    required this.wash,
    required this.onWash,
  });

  /// The fill of a hero card.
  final Color solid;

  /// Text and icons on [solid].
  final Color onSolid;

  /// A quiet wash: an icon holder, a tag, a tile that belongs to the
  /// pillar.
  final Color soft;

  /// Text and icons on [soft].
  final Color onSoft;

  /// The bright field the pillar's own figure stands on: its door on
  /// Explore. Light enough by day, deep enough by night, for the figure to
  /// stand out in its full colour.
  final Color wash;

  /// Text and icons on [wash].
  final Color onWash;
}

// Every pair here clears 4.5:1; test/design_system_test.dart checks it.
const _lightTones = [
  PillarTone(
    solid: Color(0xFFD63A25),
    onSolid: Color(0xFFFFFFFF),
    soft: Color(0xFFFFE8E2),
    onSoft: Color(0xFF9E2A1B),
    wash: Color(0xFFFFB9A8),
    onWash: Color(0xFF1A2238),
  ),
  PillarTone(
    solid: Color(0xFF2B6BEA),
    onSolid: Color(0xFFFFFFFF),
    soft: Color(0xFFE2ECFF),
    onSoft: Color(0xFF2A4E96),
    wash: Color(0xFFA9C8FF),
    onWash: Color(0xFF1A2238),
  ),
  PillarTone(
    solid: Color(0xFF26346F),
    onSolid: Color(0xFFFFFFFF),
    soft: Color(0xFFE6E9F6),
    onSoft: Color(0xFF1A2238),
    wash: Color(0xFFB9C2EE),
    onWash: Color(0xFF1A2238),
  ),
  PillarTone(
    solid: Color(0xFFFFC62B),
    onSolid: Color(0xFF1A2238),
    soft: Color(0xFFFFF1CC),
    onSoft: Color(0xFF7A5200),
    wash: Color(0xFFFFE08A),
    onWash: Color(0xFF1A2238),
  ),
];

// On navy the ink pillar turns off-white, as it does in the dark logo.
const _darkTones = [
  PillarTone(
    solid: Color(0xFFD63A25),
    onSolid: Color(0xFFFFFFFF),
    soft: Color(0xFF403651),
    onSoft: Color(0xFFFF8F84),
    wash: Color(0xFF7E2C24),
    onWash: Color(0xFFFFFFFF),
  ),
  PillarTone(
    solid: Color(0xFF2B6BEA),
    onSolid: Color(0xFFFFFFFF),
    soft: Color(0xFF28426E),
    onSoft: Color(0xFFA3BDF6),
    wash: Color(0xFF1F4794),
    onWash: Color(0xFFFFFFFF),
  ),
  PillarTone(
    solid: Color(0xFFE4E9F2),
    onSolid: Color(0xFF0B2350),
    soft: Color(0xFF2B4061),
    onSoft: Color(0xFFEEF1F6),
    wash: Color(0xFF3A4C7C),
    onWash: Color(0xFFFFFFFF),
  ),
  PillarTone(
    solid: Color(0xFFFFC62B),
    onSolid: Color(0xFF1A2238),
    soft: Color(0xFF36424B),
    onSoft: Color(0xFFFFC940),
    wash: Color(0xFF8C650A),
    onWash: Color(0xFFFFFFFF),
  ),
];

/// Distances between things, in logical pixels. One scale, so screens
/// built at different times line up.
abstract final class Space {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// From the edge of the screen to its content.
  static const double page = 20;
}

/// Corner radii. Two card sizes and a pill; nothing in between.
abstract final class Radii {
  static const double hero = 24;
  static const double card = 16;
  static const double pill = 999;
}

/// The type scale: six sizes, each with one job. Read it with
/// `context.type`.
@immutable
class AppType {
  const AppType(this._c);

  final BrandColors _c;

  /// The title of a screen.
  TextStyle get display => TextStyle(
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.15,
    color: _c.ink,
  );

  /// The title of a hero card or a sheet.
  TextStyle get title => TextStyle(
    fontSize: 22,
    fontWeight: FontWeight.w600,
    height: 1.2,
    color: _c.ink,
  );

  /// A section heading, and the title of a row or small card.
  TextStyle get heading => TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w600,
    height: 1.3,
    color: _c.ink,
  );

  /// Running text.
  TextStyle get body => TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.5,
    color: _c.ink,
  );

  /// Buttons, tags and the small line above a title.
  TextStyle get label => TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: 1.3,
    color: _c.ink,
  );

  /// Secondary detail: a duration, a date, a hint.
  TextStyle get caption => TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.4,
    color: _c.textMuted,
  );
}

extension DesignContext on BuildContext {
  /// The type scale in the current mode's colours.
  AppType get type => AppType(brand);

  /// [pillar]'s colours in the current mode.
  PillarTone tone(Pillar pillar) => pillar.tone(brand);
}
