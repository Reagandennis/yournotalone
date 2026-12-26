import 'package:flutter/material.dart';

import '../auth/auth_ui.dart';
import '../brand_layout.dart';
import '../design/components.dart';
import '../design/tokens.dart';
import '../discover/content_index.dart';
import '../discover/library_widgets.dart';
import '../discover/saved_store.dart';
import '../discover/usage_store.dart';
import '../home/home_ui.dart';
import '../l10n/l10n.dart';
import 'session_widgets.dart';

/// The meditations and breathing exercises, laid out to be found: search,
/// pick what it is for, or go back to what was opened last or saved. Under
/// each choice they run from the shortest to the longest.
class MeditationsScreen extends StatefulWidget {
  const MeditationsScreen({super.key, this.need});

  /// What to open on; every session when null.
  final Need? need;

  @override
  State<MeditationsScreen> createState() => _MeditationsScreenState();
}

class _MeditationsScreenState extends State<MeditationsScreen> {
  late Need? _need = widget.need;
  bool _saved = false;
  final _search = TextEditingController();
  String _query = '';

  /// How many of the last-opened sessions lead the whole library.
  static const _recentShown = 4;

  /// Shortest first: a breath, a short sit, a long one.
  static const _lengths = [
    LengthFilter.short,
    LengthFilter.medium,
    LengthFilter.long,
  ];

  /// What had been opened last when the library was. Read once: nothing
  /// moves while the screen is open.
  List<String> _recent = const [];

  @override
  void initState() {
    super.initState();
    UsageStore.instance.recentTimed(max: _recentShown).then((ids) {
      if (mounted && ids.isNotEmpty) setState(() => _recent = ids);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _show({Need? need, bool saved = false}) => setState(() {
    _need = need;
    _saved = saved;
  });

  /// Every word typed is somewhere in the session's name, its line, its
  /// kind, or what it is for.
  bool _matches(ContentItem item, String query, AppLocalizations l10n) {
    final text = [
      item.title,
      item.blurb,
      item.kind.label(l10n),
      item.kind.name,
      for (final need in item.needs) ...[need.label(l10n), need.name],
      ...item.alsoMatches,
    ].join(' ').toLowerCase();
    return query.toLowerCase().split(RegExp(r'\s+')).every(text.contains);
  }

  /// Scrollable: eight chips overflow any phone.
  Widget _chips(BuildContext context, List<Need> needs) {
    final l10n = context.l10n;
    Widget chip(
      String label, {
      required bool selected,
      required VoidCallback onTap,
      IconData? icon,
    }) => Padding(
      padding: const EdgeInsetsDirectional.only(end: Space.s),
      child: TagPill(
        label: label,
        icon: icon,
        selected: selected,
        onTap: onTap,
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          chip(
            l10n.soundsFilterAll,
            selected: _need == null && !_saved,
            onTap: _show,
          ),
          for (final need in needs)
            chip(
              need.label(l10n),
              selected: _need == need,
              onTap: () => _show(need: need),
            ),
          chip(
            l10n.homeSaved,
            icon: Icons.favorite_rounded,
            selected: _saved,
            onTap: () => _show(saved: true),
          ),
        ],
      ),
    );
  }

  /// A named run of tiles; a length says how many it holds beside its name.
  List<Widget> _group(
    String title,
    List<ContentItem> items,
    String source, {
    bool counted = false,
    Need? forNeed,
  }) => [
    LibraryGroupTitle(title, count: counted ? items.length : null),
    const SizedBox(height: Space.m),
    SessionGrid(items: items, source: source, forNeed: forNeed),
    const SizedBox(height: Space.m),
  ];

  /// [items] by how long they take, the shortest group first, each under
  /// its length. [source] names where a tap in a group is counted.
  List<Widget> _byLength(
    AppLocalizations l10n,
    List<ContentItem> items,
    String Function(LengthFilter length) source, {
    Need? forNeed,
  }) {
    final untimed = [
      for (final item in items)
        if (item.minutes == null) item,
    ];
    return [
      for (final length in _lengths)
        if ([
              for (final item in items)
                if (length.matches(item.minutes)) item,
            ]
            case final held when held.isNotEmpty)
          ..._group(
            length.label(l10n),
            held,
            source(length),
            counted: true,
            forNeed: forNeed,
          ),
      if (untimed.isNotEmpty)
        ..._group(
          LengthFilter.any.label(l10n),
          untimed,
          source(LengthFilter.any),
          counted: true,
          forNeed: forNeed,
        ),
    ];
  }

  /// What is under the search field and the chips: the matches while
  /// something is typed, the saved ones or one need when that is picked,
  /// and otherwise the whole library.
  List<Widget> _body(
    BuildContext context,
    List<ContentItem> items,
    String query,
  ) {
    final l10n = context.l10n;
    if (query.isNotEmpty) {
      final found = [
        for (final item in items)
          if (_matches(item, query, l10n)) item,
      ];
      // Typed a need ("angry"): the tiles say that one, not their first.
      final typed = query.toLowerCase();
      final asked = Need.values
          .where(
            (need) =>
                need.name == typed || need.label(l10n).toLowerCase() == typed,
          )
          .firstOrNull;
      return [
        if (found.isEmpty)
          LibraryNote(l10n.sessionsNoMatch(query))
        else
          SessionGrid(items: found, source: 'sessions:search', forNeed: asked),
      ];
    }
    if (_saved) {
      final saved = SavedStore.instance.value;
      final kept = [
        for (final item in items)
          if (saved.contains(item.id)) item,
      ];
      return [
        if (kept.isEmpty)
          LibraryNote(l10n.sessionsSavedEmpty)
        else
          SessionGrid(items: kept, source: 'sessions:saved'),
      ];
    }
    if (_need case final need?) {
      return _byLength(
        l10n,
        sessionsFor(need, items),
        (_) => 'sessions:need:${need.name}',
        forNeed: need,
      );
    }
    final byId = {for (final item in items) item.id: item};
    final recent = [for (final id in _recent) ?byId[id]];
    // What a free plan can open, gathered at the top: it is the first
    // thing someone on one looks for.
    final free = isPremiumUser()
        ? const <ContentItem>[]
        : [
            for (final item in items)
              if (!item.premium) item,
          ];
    return [
      if (recent.isNotEmpty)
        ..._group(l10n.sessionsRecent, recent, 'sessions:recent'),
      if (free.isNotEmpty) ..._group(l10n.sessionsFree, free, 'sessions:free'),
      ..._byLength(l10n, items, (length) => 'sessions:${length.name}'),
    ];
  }

  @override
  Widget build(BuildContext context) =>
      // Repaints the moment the entitlement changes: buying from inside
      // the app used to leave the screen you bought from still locked.
      PremiumBuilder(builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    final l10n = context.l10n;
    final query = _query.trim();
    final items = sessionItems();
    // A need the screen was opened on keeps its chip, however few
    // sessions answer it.
    final needs = [
      ...sessionNeeds(items),
      if (widget.need case final need? when !sessionNeeds(items).contains(need))
        need,
    ];
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kWideMaxWidth),
            child: ListenableBuilder(
              listenable: SavedStore.instance,
              builder: (context, _) => ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(
                  Space.page,
                  Space.m,
                  Space.page,
                  Space.xxl,
                ),
                children: [
                  const Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: BackChip(),
                  ),
                  const SizedBox(height: Space.page),
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.meditationsTitle,
                      style: context.type.display,
                    ),
                  ),
                  const SizedBox(height: Space.l),
                  LibrarySearchField(
                    controller: _search,
                    hint: l10n.sessionsSearchHint,
                    clearTooltip: l10n.soundsSearchClear,
                    onChanged: (value) => setState(() => _query = value),
                  ),
                  // Typing searches every session, whatever was picked.
                  if (query.isEmpty) ...[
                    const SizedBox(height: Space.m),
                    _chips(context, needs),
                  ],
                  const SizedBox(height: Space.page),
                  ..._body(context, items, query),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
