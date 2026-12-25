import 'package:flutter/material.dart';

import '../adaptive/menus.dart';
import '../adaptive/message.dart';
import '../auth/auth_ui.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../home/home_ui.dart';
import '../design/components.dart';
import '../design/content_look.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import 'content_index.dart';
import 'saved_store.dart';
import 'taste_store.dart';

/// Takes [item] out of suggestions for a month, with an undo.
Future<void> notForMe(
  BuildContext context,
  ContentItem item, {
  required String source,
}) async {
  final messenger = AppMessenger.maybeOf(context);
  final l10n = context.l10n;
  await TasteStore.instance.notForMe(item, source: source);
  messenger?.show(
    l10n.contentNotForMeDone,
    actionLabel: l10n.contentNotForMeUndo,
    onAction: () => TasteStore.instance.undo(item),
    replace: true,
  );
}

/// What a long press on a suggestion offers. iPhone: an iOS action sheet.
Future<void> _offerNotForMe(
  BuildContext context,
  ContentItem item,
  String source,
) async {
  if (context.isCupertino) {
    final hide = await showActionMenu<bool>(
      context,
      title: item.title,
      message: context.l10n.contentNotForMeSub,
      actions: [MenuAction(context.l10n.contentNotForMe, true)],
    );
    if (hide == true && context.mounted) {
      await notForMe(context, item, source: source);
    }
    return;
  }
  await _offerNotForMeSheet(context, item, source);
}

Future<void> _offerNotForMeSheet(
  BuildContext context,
  ContentItem item,
  String source,
) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (sheet) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              item.title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.do_not_disturb_on_outlined),
            title: Text(sheet.l10n.contentNotForMe),
            subtitle: Text(sheet.l10n.contentNotForMeSub),
            onTap: () {
              Navigator.of(sheet).pop();
              notForMe(context, item, source: source);
            },
          ),
        ],
      ),
    ),
  ),
);

/// A quiet "Not for me" beside a single suggestion.
class NotForMeButton extends StatelessWidget {
  const NotForMeButton({super.key, required this.item, required this.source});

  final ContentItem item;
  final String source;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: context.brand.textMuted,
      visualDensity: VisualDensity.compact,
    ),
    onPressed: () => notForMe(context, item, source: source),
    // Sized here rather than in the button's style, which would drop the
    // app's font for the system's.
    child: Text(
      context.l10n.contentNotForMe,
      style: const TextStyle(fontSize: 13),
    ),
  );
}

/// Small "New" badge for content that shipped in the last few weeks.
class NewChip extends StatelessWidget {
  const NewChip({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: c.tint(Pillars.red, 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        context.l10n.contentNewBadge,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: c.accent(Pillars.red),
        ),
      ),
    );
  }
}

/// The heart that saves an item to the Home "Saved" row.
class SaveButton extends StatelessWidget {
  const SaveButton({super.key, required this.item});

  final ContentItem item;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    return ValueListenableBuilder<Set<String>>(
      valueListenable: SavedStore.instance,
      builder: (context, saved, _) {
        final on = saved.contains(item.id);
        return IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: on
              ? context.l10n.contentUnsaveTooltip
              : context.l10n.contentSaveTooltip,
          onPressed: () => SavedStore.instance.toggle(item),
          icon: Icon(
            on ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            size: 20,
            color: on ? c.accent(Pillars.red) : c.textMuted,
          ),
        );
      },
    );
  }
}

/// One item as a full-width row: icon, title with its badges, and the
/// meta line. Tapping opens it through [openContent].
class ContentRow extends StatelessWidget {
  const ContentRow({
    super.key,
    required this.item,
    required this.source,
    this.suggested = false,
  });

  final ContentItem item;
  final String source;

  /// Picked by the app rather than browsed to: a long press offers
  /// "Not for me".
  final bool suggested;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final locked = item.premium && !isPremiumUser();
    final isNew = item.isNewAt(DateTime.now());
    final t = context.type;
    final pillar = pillarOf(item);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.card),
          side: BorderSide(color: c.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openContent(context, item, source: source),
          onLongPress: suggested
              ? () => _offerNotForMe(context, item, source)
              : null,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 4, 12),
            child: Row(
              children: [
                // The lock sits on the thumbnail: what a tap will ask for,
                // without the word on every row.
                SizedBox.square(
                  dimension: 46,
                  child: Stack(
                    children: [
                      IconHolder(icon: item.icon, pillar: pillar),
                      if (locked)
                        PositionedDirectional(
                          end: 0,
                          bottom: 0,
                          child: _ThumbLock(
                            label: context.l10n.homeUiPremiumChip,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.heading.copyWith(fontSize: 15),
                            ),
                          ),
                          if (isNew) ...[
                            const SizedBox(width: 6),
                            const NewChip(),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.meta(context.l10n),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.caption.copyWith(fontSize: 13),
                      ),
                    ],
                  ),
                ),
                SaveButton(item: item),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The lock on a locked item's thumbnail.
class _ThumbLock extends StatelessWidget {
  const _ThumbLock({required this.label});

  /// What a screen reader says for it.
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    return Semantics(
      label: label,
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: c.ink,
          border: Border.all(color: c.card, width: 2),
        ),
        child: Icon(Icons.lock_rounded, size: 10, color: c.onInk),
      ),
    );
  }
}

/// One item as a compact card, for the horizontal strips on Home.
class ContentCard extends StatelessWidget {
  const ContentCard({
    super.key,
    required this.item,
    required this.source,
    this.width = 168,
    this.reason,
    this.suggested = false,
  });

  final ContentItem item;
  final String source;
  final double width;

  /// See [ContentRow.suggested].
  final bool suggested;

  /// Why it's suggested, in a quiet line under the meta; none if null.
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final locked = item.premium && !isPremiumUser();
    return SizedBox(
      width: width,
      child: Material(
        color: c.tint(item.accent, 0.07),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => openContent(context, item, source: source),
          onLongPress: suggested
              ? () => _offerNotForMe(context, item, source)
              : null,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: c.chip,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        item.icon,
                        size: 17,
                        color: c.accent(item.accent),
                      ),
                    ),
                    const Spacer(),
                    // The full chip doesn't fit beside the icon on a
                    // narrow card at larger text sizes; the lock does.
                    if (locked)
                      Semantics(
                        label: context.l10n.contentPremiumLabel,
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: c.tint(Pillars.yellow, 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.lock_rounded,
                            size: 12,
                            color: c.ink,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  item.meta(context.l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: c.textMuted),
                ),
                if (reason case final reason?) ...[
                  const SizedBox(height: 4),
                  Text(
                    reason,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      color: c.textMuted,
                      height: 1.3,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A horizontal strip of [ContentCard]s whose height follows the text
/// scale, so larger system text doesn't clip the cards.
class ContentStrip extends StatelessWidget {
  const ContentStrip({
    super.key,
    required this.items,
    required this.source,
    this.reasons = const {},
    this.suggested = false,
  });

  final List<ContentItem> items;
  final String source;

  /// See [ContentRow.suggested].
  final bool suggested;

  /// Item id → why it's suggested. The strip grows by two short lines
  /// when there are any.
  final Map<String, String> reasons;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final withReasons = items.any((i) => reasons.containsKey(i.id));
    return SizedBox(
      height: 76 + 62 * scale + (withReasons ? 4 + 29 * scale : 0),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) => ContentCard(
          item: items[i],
          source: source,
          reason: reasons[items[i].id],
          suggested: suggested,
        ),
      ),
    );
  }
}

/// A selectable pill, for need and length filters.
class FilterPill extends StatelessWidget {
  const FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.color = Pillars.blue,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    return Material(
      color: selected ? c.ink : c.tint(color, 0.08),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 16,
                  color: selected ? c.onInk : c.accent(color),
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: selected ? c.onInk : c.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A full list of index items with length filters: what a need, a
/// collection, or "see all" opens.
class ContentListScreen extends StatefulWidget {
  const ContentListScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.items,
    required this.source,
    this.need,
  });

  /// Everything that answers [need], best match first.
  factory ContentListScreen.forNeed(Need need) => ContentListScreen(
    // Named in the app's language when built; see [need].
    title: '',
    subtitle: '',
    need: need,
    // Free first, otherwise in catalogue order. Two passes rather than a
    // sort, which in Dart isn't guaranteed to keep that order.
    items: [
      for (final item in contentIndex)
        if (item.needs.contains(need) && !item.premium) item,
      for (final item in contentIndex)
        if (item.needs.contains(need) && item.premium) item,
    ],
    source: 'need:${need.name}',
  );

  final String title;
  final String subtitle;
  final List<ContentItem> items;
  final String source;

  /// The need this lists, whose name and intro are shown in place of
  /// [title] and [subtitle], in the app's language.
  final Need? need;

  static Route<void> route(ContentListScreen screen) =>
      MaterialPageRoute(builder: (_) => screen);

  @override
  State<ContentListScreen> createState() => _ContentListScreenState();
}

class _ContentListScreenState extends State<ContentListScreen> {
  var _length = LengthFilter.any;

  @override
  Widget build(BuildContext context) =>
      PremiumBuilder(builder: (context, _) => _page(context));

  Widget _page(BuildContext context) {
    final c = context.brand;
    // Only offer the length filters that would leave something to show.
    final lengths = [
      for (final f in LengthFilter.values)
        if (f == LengthFilter.any ||
            widget.items.any((i) => f.matches(i.minutes)))
          f,
    ];
    final shown = [
      for (final item in widget.items)
        if (_length.matches(item.minutes)) item,
    ];
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kWideMaxWidth),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
              children: [
                const Align(alignment: Alignment.centerLeft, child: BackChip()),
                const SizedBox(height: 20),
                Text(
                  widget.need?.label(context.l10n) ?? widget.title,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                const PillarStripe(),
                const SizedBox(height: 14),
                Text(
                  widget.need?.intro(context.l10n) ?? widget.subtitle,
                  style: TextStyle(
                    fontSize: 14,
                    color: c.textMuted,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  countLine(widget.items, context.l10n),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: c.textMuted,
                  ),
                ),
                if (lengths.length > 2) ...[
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final f in lengths)
                        FilterPill(
                          label: f.label(context.l10n),
                          selected: _length == f,
                          onTap: () => setState(() => _length = f),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      context.l10n.contentNothingThatLength,
                      style: TextStyle(color: c.textMuted, fontSize: 14),
                    ),
                  )
                else
                  CardGrid(
                    spacing: 14,
                    children: [
                      for (final item in shown)
                        ContentRow(item: item, source: widget.source),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
