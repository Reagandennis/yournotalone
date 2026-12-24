import 'package:flutter/cupertino.dart';

import '../brand.dart';
import '../l10n/l10n.dart';
import 'haptics.dart';

// iPhone menus. Each call site keeps its Material sheet for Android as it
// was and calls one of these when `context.isCupertino`.

/// One button in an iOS action sheet.
class MenuAction<T> {
  const MenuAction(this.label, this.value, {this.destructive = false});

  final String label;
  final T value;

  /// Deletes or removes: drawn in red.
  final bool destructive;
}

/// An iOS action sheet from the bottom: an optional [title] and [message],
/// the [actions], and Cancel apart below them. Returns the chosen action's
/// value, or null for Cancel or a tap outside.
Future<T?> showActionMenu<T>(
  BuildContext context, {
  String? title,
  String? message,
  required List<MenuAction<T>> actions,
}) {
  final cancel = context.l10n.commonCancel;
  return showCupertinoModalPopup<T>(
    context: context,
    builder: (sheetContext) => CupertinoActionSheet(
      title: title == null ? null : Text(title),
      message: message == null ? null : Text(message),
      actions: [
        for (final action in actions)
          CupertinoActionSheetAction(
            isDestructiveAction: action.destructive,
            onPressed: () => Navigator.of(sheetContext).pop(action.value),
            child: Text(action.label),
          ),
      ],
      cancelButton: CupertinoActionSheetAction(
        isDefaultAction: true,
        onPressed: () => Navigator.of(sheetContext).pop(),
        child: Text(cancel),
      ),
    ),
  );
}

/// One row of a list to choose from.
class ListChoice<T> {
  const ListChoice(
    this.value,
    this.label, {
    this.subtitle,
    this.icon,
    this.locale,
    this.searchText,
  });

  final T value;
  final String label;
  final String? subtitle;
  final IconData? icon;

  /// Draws [label] in this locale — a language named in itself, so 简体中文
  /// gets Chinese glyphs whatever the app is showing.
  final Locale? locale;

  /// What a search matches besides [label] (a country's code, say).
  final String? searchText;
}

/// A long list to pick one from, as an iOS sheet: Cancel and a [title]
/// across the top, an optional [detail] line, a search field when
/// [searchHint] is given, and the [choices] as a grouped list with a tick
/// on [selected]. Returns the chosen value, or null when cancelled.
/// [matches] replaces the default search (label or search text contains
/// what was typed, ignoring case).
Future<T?> chooseFromList<T>(
  BuildContext context, {
  required String title,
  String? detail,
  required List<ListChoice<T>> choices,
  T? selected,
  String? searchHint,
  bool Function(ListChoice<T> choice, String query)? matches,
}) {
  return Navigator.of(context).push(
    CupertinoSheetRoute<T>(
      scrollableBuilder: (_, scrollController) => _ChoiceSheet<T>(
        title: title,
        detail: detail,
        choices: choices,
        selected: selected,
        searchHint: searchHint,
        matches: matches,
        scrollController: scrollController,
      ),
    ),
  );
}

class _ChoiceSheet<T> extends StatefulWidget {
  const _ChoiceSheet({
    super.key,
    required this.title,
    required this.detail,
    required this.choices,
    required this.selected,
    required this.searchHint,
    required this.matches,
    required this.scrollController,
  });

  final ScrollController scrollController;
  final String title;
  final String? detail;
  final List<ListChoice<T>> choices;
  final T? selected;
  final String? searchHint;
  final bool Function(ListChoice<T> choice, String query)? matches;

  @override
  State<_ChoiceSheet<T>> createState() => _ChoiceSheetState<T>();
}

class _ChoiceSheetState<T> extends State<_ChoiceSheet<T>> {
  String _query = '';

  bool _matches(ListChoice<T> choice) {
    if (widget.matches case final matches?) return matches(choice, _query);
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return choice.label.toLowerCase().contains(q) ||
        (choice.searchText?.toLowerCase().contains(q) ?? false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    final shown = widget.choices.where(_matches).toList();
    return CupertinoPageScaffold(
      backgroundColor: c.background,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Row(
              children: [
                CupertinoButton(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.commonCancel),
                ),
                Expanded(
                  child: Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 88),
              ],
            ),
            if (widget.detail != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 6),
                child: Text(
                  widget.detail!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: c.textMuted,
                    height: 1.4,
                  ),
                ),
              ),
            if (widget.searchHint != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                child: CupertinoSearchTextField(
                  placeholder: widget.searchHint,
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
            Expanded(
              child: ListView(
                controller: widget.scrollController,
                padding: EdgeInsets.only(
                  bottom: MediaQuery.paddingOf(context).bottom + 16,
                ),
                children: [
                  CupertinoListSection.insetGrouped(
                    backgroundColor: c.background,
                    decoration: BoxDecoration(
                      color: c.card,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    children: [
                      for (final choice in shown)
                        CupertinoListTile(
                          leading: choice.icon == null
                              ? null
                              : Icon(choice.icon, color: c.textMuted),
                          title: Text(
                            choice.label,
                            locale: choice.locale,
                            style: TextStyle(color: c.ink),
                          ),
                          subtitle: choice.subtitle == null
                              ? null
                              : Text(choice.subtitle!),
                          trailing: choice.value == widget.selected
                              ? Icon(CupertinoIcons.checkmark, color: c.blue)
                              : null,
                          onTap: () {
                            Haptics.selection();
                            Navigator.of(context).pop(choice.value);
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An iOS pull-down menu on whatever [builder] draws — a Settings row,
/// say: the [choices] in a menu beside it, with a tick on [selected].
/// [builder] gets a callback that opens the menu.
class ChoiceMenu<T> extends StatelessWidget {
  const ChoiceMenu({
    super.key,
    required this.choices,
    required this.selected,
    required this.onSelected,
    required this.builder,
  });

  final List<ListChoice<T>> choices;
  final T? selected;
  final ValueChanged<T> onSelected;
  final Widget Function(BuildContext context, VoidCallback open) builder;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    return CupertinoMenuAnchor(
      menuChildren: [
        for (final choice in choices)
          CupertinoMenuItem(
            leading: choice.value == selected
                ? Icon(CupertinoIcons.checkmark, size: 16, color: c.ink)
                : null,
            subtitle: choice.subtitle == null ? null : Text(choice.subtitle!),
            onPressed: () {
              Haptics.selection();
              onSelected(choice.value);
            },
            child: Text(choice.label, locale: choice.locale),
          ),
      ],
      builder: (context, controller, _) => builder(
        context,
        () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}
