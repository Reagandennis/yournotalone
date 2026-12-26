import 'package:flutter/material.dart';

import '../adaptive/icons.dart';
import '../auth/auth_ui.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../content/content_catalog.dart';
import '../design/components.dart';
import '../design/tokens.dart';
import '../discover/saved_store.dart';
import '../home/home_ui.dart';
import '../l10n/l10n.dart';
import 'recent_sounds.dart';
import 'sound_player.dart';
import 'sound_widgets.dart';
import 'sounds_catalog.dart';

/// The sounds library: looping ambient audio for sleep, focus and calm,
/// laid out to be found. Search by name, pick a mood, or go back to what
/// was played last or saved; a tile's round button plays it in place, and
/// a tap anywhere else opens its player.
class SoundsScreen extends StatefulWidget {
  const SoundsScreen({super.key, this.category});

  /// The mood to open on; every sound when null.
  final SoundCategory? category;

  @override
  State<SoundsScreen> createState() => _SoundsScreenState();
}

class _SoundsScreenState extends State<SoundsScreen> {
  late SoundCategory? _category = widget.category;
  bool _saved = false;
  final _search = TextEditingController();
  String _query = '';

  /// How many of the last-played sounds lead the whole library.
  static const _recentShown = 4;

  /// What had been played when the library was opened. Not followed
  /// after that: a group appearing at the top as a sound starts would push
  /// every tile down from under the finger that started it.
  List<String> _recent = RecentSounds.instance.value;

  @override
  void initState() {
    super.initState();
    RecentSounds.instance.load().then((_) {
      if (mounted) setState(() => _recent = RecentSounds.instance.value);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _show({SoundCategory? category, bool saved = false}) => setState(() {
    _category = category;
    _saved = saved;
  });

  /// Every word typed is somewhere in the sound's name, its line, or the
  /// mood it belongs to.
  bool _matches(Sound sound, String query, AppLocalizations l10n) {
    final text = [
      sound.title,
      sound.detail,
      sound.category.text(l10n),
      sound.category.name,
      ...?soundItem(sound)?.alsoMatches,
    ].join(' ').toLowerCase();
    return query.toLowerCase().split(RegExp(r'\s+')).every(text.contains);
  }

  Widget _searchField(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    final t = context.type;
    return Material(
      // The soft grey of the search bar on Explore.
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
                controller: _search,
                onChanged: (value) => setState(() => _query = value),
                textInputAction: TextInputAction.search,
                style: t.body,
                cursorColor: c.ink,
                decoration: InputDecoration(
                  hintText: l10n.soundsSearchHint,
                  hintStyle: t.body.copyWith(color: c.textMuted),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
            if (_query.isEmpty)
              const SizedBox(width: 14)
            else
              IconButton(
                tooltip: l10n.soundsSearchClear,
                onPressed: () {
                  _search.clear();
                  setState(() => _query = '');
                },
                icon: Icon(SysIcons.close, size: 20, color: c.textMuted),
              ),
          ],
        ),
      ),
    );
  }

  /// Scrollable: five chips overflow a phone, and more so in large text.
  Widget _chips(BuildContext context) {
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
            selected: _category == null && !_saved,
            onTap: _show,
          ),
          for (final category in SoundCategory.inOrder)
            chip(
              category.text(l10n),
              selected: _category == category,
              onTap: () => _show(category: category),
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

  /// A named run of tiles; a mood says how many it holds beside its name.
  List<Widget> _group(
    BuildContext context,
    String title,
    List<Sound> sounds,
    String source, {
    bool counted = false,
  }) {
    final t = context.type;
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Flexible(
            child: Semantics(
              header: true,
              child: Text(title, style: t.heading),
            ),
          ),
          if (counted) ...[
            const SizedBox(width: Space.s),
            Text('${sounds.length}', style: t.caption.copyWith(fontSize: 13)),
          ],
        ],
      ),
      const SizedBox(height: Space.m),
      SoundGrid(sounds: sounds, source: source),
      const SizedBox(height: Space.m),
    ];
  }

  Widget _note(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.l),
    child: Text(
      text,
      style: context.type.body.copyWith(color: context.brand.textMuted),
    ),
  );

  /// What is under the search field and the chips: the matches while
  /// something is typed, the saved ones or one mood when that is picked,
  /// and otherwise the whole library in its groups.
  List<Widget> _body(BuildContext context, List<Sound> library, String query) {
    final l10n = context.l10n;
    if (query.isNotEmpty) {
      final found = [
        for (final sound in library)
          if (_matches(sound, query, l10n)) sound,
      ];
      return [
        if (found.isEmpty)
          _note(context, l10n.soundsNoMatch(query))
        else
          SoundGrid(sounds: found, source: 'sounds:search'),
      ];
    }
    if (_saved) {
      final saved = SavedStore.instance.value;
      final kept = [
        for (final sound in library)
          if (saved.contains(sound.id)) sound,
      ];
      return [
        if (kept.isEmpty)
          _note(context, l10n.soundsSavedEmpty)
        else
          SoundGrid(sounds: kept, source: 'sounds:saved'),
      ];
    }
    if (_category case final category?) {
      return [
        SoundGrid(
          sounds: soundsIn(category),
          source: 'sounds:${category.name}',
        ),
      ];
    }
    final recent = [
      for (final id in _recent)
        for (final sound in library)
          if (sound.id == id) sound,
    ].take(_recentShown).toList();
    // What a free plan can play, gathered at the top: it is the first
    // thing someone on one looks for.
    final free = isPremiumUser()
        ? const <Sound>[]
        : [
            for (final sound in library)
              if (!sound.premium) sound,
          ];
    return [
      if (recent.isNotEmpty)
        ..._group(context, l10n.soundsRecent, recent, 'sounds:recent'),
      if (free.isNotEmpty)
        ..._group(context, l10n.soundsFree, free, 'sounds:free'),
      for (final category in SoundCategory.inOrder)
        ..._group(
          context,
          category.text(l10n),
          soundsIn(category),
          'sounds:${category.name}',
          counted: true,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) =>
      // Repaints the moment the entitlement changes: buying from inside
      // the app used to leave the screen you bought from still locked.
      PremiumBuilder(builder: (context, _) => _content(context));

  Widget _content(BuildContext context) {
    final player = SoundPlayer.instance;
    final query = _query.trim();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kWideMaxWidth),
            child: Stack(
              children: [
                ListenableBuilder(
                  listenable: Listenable.merge([
                    SavedStore.instance,
                    player.nowPlaying,
                  ]),
                  builder: (context, _) => ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.fromLTRB(
                      Space.page,
                      Space.m,
                      Space.page,
                      // Room for the bar that floats over the foot.
                      player.nowPlaying.value == null
                          ? Space.xxl
                          : Space.xxl + NowPlayingBar.clearance,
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
                          context.l10n.soundsTitle,
                          style: context.type.display,
                        ),
                      ),
                      const SizedBox(height: Space.l),
                      _searchField(context),
                      // Typing searches every sound, whatever was picked.
                      if (query.isEmpty) ...[
                        const SizedBox(height: Space.m),
                        _chips(context),
                      ],
                      const SizedBox(height: Space.page),
                      ..._body(context, soundLibrary, query),
                    ],
                  ),
                ),
                const Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(Space.l, 0, Space.l, Space.m),
                    child: NowPlayingBar(),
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
