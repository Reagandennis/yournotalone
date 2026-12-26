import 'package:flutter/material.dart';

import '../adaptive/icons.dart';
import '../brand.dart';
import '../design/tokens.dart';

/// The search field at the head of a library: the soft grey pill of the
/// search bar on Explore, with a way to clear what was typed.
class LibrarySearchField extends StatelessWidget {
  const LibrarySearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.clearTooltip,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final String clearTooltip;

  /// Called as the text changes, and with nothing when it is cleared.
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final t = context.type;
    return Material(
      color: Color.alphaBlend(c.tint(Pillars.black, 0.08), c.background),
      shape: const StadiumBorder(),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 18, end: 4),
        child: Row(
          children: [
            Icon(SysIcons.search, size: 22, color: c.textMuted),
            const SizedBox(width: Space.m),
            Expanded(
              child: TextField(
                controller: controller,
                onChanged: onChanged,
                textInputAction: TextInputAction.search,
                style: t.body,
                cursorColor: c.ink,
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: t.body.copyWith(color: c.textMuted),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) => value.text.isEmpty
                  ? const SizedBox(width: 14)
                  : IconButton(
                      tooltip: clearTooltip,
                      onPressed: () {
                        controller.clear();
                        onChanged('');
                      },
                      icon: Icon(SysIcons.close, size: 20, color: c.textMuted),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The heading of a group in a library; [count] is how many it holds,
/// said beside its name.
class LibraryGroupTitle extends StatelessWidget {
  const LibraryGroupTitle(this.title, {super.key, this.count});

  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Flexible(
          child: Semantics(header: true, child: Text(title, style: t.heading)),
        ),
        if (count != null) ...[
          const SizedBox(width: Space.s),
          Text('$count', style: t.caption.copyWith(fontSize: 13)),
        ],
      ],
    );
  }
}

/// A quiet line where a library has nothing to show.
class LibraryNote extends StatelessWidget {
  const LibraryNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.l),
    child: Text(
      text,
      style: context.type.body.copyWith(color: context.brand.textMuted),
    ),
  );
}

/// One way into a library, on its pillar's wash: what is behind it, and
/// how much of it.
class DoorTile extends StatelessWidget {
  const DoorTile({
    super.key,
    required this.pillar,
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final Pillar pillar;
  final IconData icon;
  final String title;

  /// The line under the name: "7 sounds".
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.type;
    final tone = context.tone(pillar);
    return Semantics(
      container: true,
      button: true,
      child: Material(
        color: tone.soft,
        borderRadius: BorderRadius.circular(Radii.card),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Space.m),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 24, color: tone.onSoft),
                const SizedBox(height: 10),
                // One line, shrunk to fit: a long word in another
                // language, or large text, on a third of a small phone.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    title,
                    maxLines: 1,
                    style: t.heading.copyWith(fontSize: 15),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    detail,
                    maxLines: 1,
                    style: t.caption.copyWith(fontSize: 13, color: tone.onSoft),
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

/// A labelled row of tiles to scroll sideways, all of one height however
/// long their names run.
class TileRow extends StatelessWidget {
  const TileRow({
    super.key,
    required this.label,
    required this.tiles,
    this.tileWidth = 156,
  });

  final String label;
  final List<Widget> tiles;
  final double tileWidth;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: context.type.label.copyWith(color: context.brand.textMuted),
      ),
      const SizedBox(height: Space.s),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, tile) in tiles.indexed)
                Padding(
                  padding: EdgeInsetsDirectional.only(
                    start: i == 0 ? 0 : Space.m,
                  ),
                  child: SizedBox(width: tileWidth, child: tile),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}
