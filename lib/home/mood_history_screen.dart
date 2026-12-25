import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../adaptive/spinner.dart';
import '../auth/auth_ui.dart';
import '../billing/pricing_copy.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../calendar_days.dart';
import '../l10n/l10n.dart';
import 'home_ui.dart';
import 'mood_repository.dart';
import 'mood_face.dart';
import 'mood_scale.dart';
import '../privacy/lock_screens.dart';

/// Everything the daily check-in has added up to: the last month at a
/// glance, a few numbers worth knowing, then every entry in order.
///
/// Free shows the last [freeMoodHistoryDays] days; Premium keeps the rest.
/// The whole screen used to be Premium, so checking in for free built up a
/// record the person couldn't look at.
class MoodHistoryScreen extends StatefulWidget {
  const MoodHistoryScreen({super.key, this.repository, this.premium});

  /// Injectable so the screen can be driven with known check-ins.
  final MoodRepository? repository;

  /// Whether to show everything; null asks the account.
  final bool? premium;

  @override
  State<MoodHistoryScreen> createState() => _MoodHistoryScreenState();
}

/// How many days of check-ins the free plan shows.
const freeMoodHistoryDays = 30;

class _MoodHistoryScreenState extends State<MoodHistoryScreen> {
  static const _stripDays = 30;

  bool get _premium => widget.premium ?? isPremiumUser();

  late final _repo = widget.repository ?? MoodRepository();
  List<MoodEntry>? _entries;
  bool _error = false;

  /// The streak counted past the 90 days [_entries] covers; null until
  /// (or unless) that's needed and fetched.
  int? _longStreak;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _entries = null;
      _error = false;
      _longStreak = null;
    });
    try {
      final entries = await _repo.fetchHistory(days: _historyDays);
      if (!mounted) return;
      setState(() => _entries = entries);
      if (_streakFrom(entries) >= _historyDays - 1) {
        // The run goes back past what was fetched: count the rest.
        final streak = await _repo.fetchStreak(
          recent: entries,
          recentDays: _historyDays,
        );
        if (mounted) setState(() => _longStreak = streak);
      }
    } catch (_) {
      if (mounted && _entries == null) setState(() => _error = true);
    }
  }

  static const _historyDays = 90;

  static int _streakFrom(List<MoodEntry> entries) =>
      checkInStreak([for (final e in entries) e.date], DateTime.now());

  /// How many days in a row up to today have a check-in.
  int _streak(List<MoodEntry> entries) =>
      _longStreak ?? _streakFrom(entries);

  String _dateLabel(DateTime d) {
    final now = DateTime.now();
    final days = calendarDaysBetween(d, now);
    final l10n = context.l10n;
    if (days == 0) return l10n.moodHistoryToday;
    if (days == 1) return l10n.moodHistoryYesterday;
    final pattern = d.year == now.year
        ? l10n.moodHistoryDatePattern
        : l10n.moodHistoryDatePatternWithYear;
    return DateFormat(pattern, l10n.localeName).format(d);
  }

  /// One column per day for the last month: taller and warmer as the day
  /// went better, a flat grey stub for days with no check-in.
  Widget _strip(Map<String, MoodEntry> byDate) {
    final c = context.brand;
    final today = DateTime.now();
    return SizedBox(
      height: 77,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var back = _stripDays - 1; back >= 0; back--)
            Builder(builder: (context) {
              final day = DateTime(today.year, today.month, today.day - back);
              final entry = byDate[MoodRepository.dateKey(day)];
              final level = entry == null ? null : moodLevels[entry.index];
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        // Tallest bar (71) plus the gap under it stays
                        // inside the strip's height.
                        height: entry == null
                            ? 6
                            : 16 + (entry.index + 1) * 11.0,
                        decoration: BoxDecoration(
                          color: level == null
                              ? c.border
                              : c.art(level.color),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _stat(String value, String label) {
    final c = context.brand;
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: c.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: c.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _entryRow(MoodEntry entry) {
    final c = context.brand;
    final level = moodLevels[entry.index];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: c.card,
          border: Border.all(color: c.border, width: 1.2),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            MoodFace(level: level, size: 38),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                _dateLabel(entry.date),
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: c.ink,
                ),
              ),
            ),
            Text(
              level.name(context.l10n),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: c.accent(level.color),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The check-ins older than the free plan shows: how many, and the way
  /// to keep them.
  Widget _olderCard(int hidden) {
    final c = context.brand;
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Material(
        color: c.tint(Pillars.yellow, 0.10),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => showUpgradeSheet(
            context,
            title: l10n.moodHistoryOlderSheetTitle,
            message: l10n.moodHistoryOlderSheetMessage(
              freeMoodHistoryDays,
              introOffer,
            ),
            source: 'sheet:mood_history_older',
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
            child: Row(
              children: [
                Icon(Icons.lock_outline_rounded, size: 20, color: c.yellow),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.moodHistoryOlderCount(hidden),
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.moodHistoryOlderDetail(freeMoodHistoryDays),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: c.textMuted,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  l10n.homeUiSeePremium,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.blue,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    final c = context.brand;
    final l10n = context.l10n;
    if (_error) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.moodHistoryLoadError,
            style: TextStyle(fontSize: 14, color: c.textMuted),
          ),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: _load, child: Text(l10n.commonTryAgain)),
        ],
      );
    }
    final entries = _entries;
    if (entries == null) {
      return const Padding(
        padding: EdgeInsets.only(top: 40),
        child: Center(child: AppSpinner(strokeWidth: 2.4)),
      );
    }
    if (entries.isEmpty) {
      return Text(
        l10n.moodHistoryEmpty,
        style: TextStyle(fontSize: 14, color: c.textMuted, height: 1.55),
      );
    }

    // What this plan shows. The streak still counts every day: it's a
    // number to be proud of, not history.
    final now = DateTime.now();
    final shown = _premium
        ? entries
        : [
            for (final entry in entries)
              if (calendarDaysBetween(entry.date, now) < freeMoodHistoryDays)
                entry,
          ];
    final hidden = entries.length - shown.length;
    if (shown.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.moodHistoryNoneLately(freeMoodHistoryDays),
            style: TextStyle(fontSize: 14, color: c.textMuted, height: 1.55),
          ),
          const SizedBox(height: 16),
          _olderCard(hidden),
        ],
      );
    }

    final byDate = {
      for (final entry in shown) MoodRepository.dateKey(entry.date): entry,
    };
    final average =
        shown.map((e) => e.index + 1).reduce((a, b) => a + b) / shown.length;
    final counts = List.filled(moodLevels.length, 0);
    for (final entry in shown) {
      counts[entry.index]++;
    }
    var common = 0;
    for (var i = 1; i < counts.length; i++) {
      if (counts[i] > counts[common]) common = i;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: l10n.moodHistoryLast30Days),
        const SizedBox(height: 12),
        _strip(byDate),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _dateLabel(
                  addCalendarDays(DateTime.now(), -(_stripDays - 1))),
              style: TextStyle(fontSize: 11, color: c.textMuted),
            ),
            Text(
              l10n.moodHistoryToday,
              style: TextStyle(fontSize: 11, color: c.textMuted),
            ),
          ],
        ),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: c.tint(Pillars.black, .04),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              _stat('${shown.length}', l10n.moodHistoryStatCheckIns),
              _stat('${_streak(entries)}', l10n.moodHistoryStatStreak),
              _stat(average.toStringAsFixed(1), l10n.moodHistoryStatAverage),
              _stat(
                moodLevels[common].name(l10n),
                l10n.moodHistoryStatMostDays,
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        SectionHeader(title: l10n.moodHistoryEveryCheckIn),
        const SizedBox(height: 12),
        for (final entry in shown) _entryRow(entry),
        if (hidden > 0) _olderCard(hidden),
      ],
    );
  }

  /// Behind the journal and mood lock, when it's on.
  @override
  Widget build(BuildContext context) =>
      LockGate(child: Builder(builder: _buildPage));

  Widget _buildPage(BuildContext context) {
    final c = context.brand;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: kReadableMaxWidth),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(28, 12, 28, 32),
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: BackChip(),
                ),
                const SizedBox(height: 20),
                Text(
                  context.l10n.moodHistoryTitle,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                const PillarStripe(),
                const SizedBox(height: 16),
                Text(
                  context.l10n.moodHistoryIntro,
                  style: TextStyle(
                    fontSize: 14,
                    color: c.textMuted,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 24),
                _body(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
