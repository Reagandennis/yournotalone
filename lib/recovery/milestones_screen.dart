import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../adaptive/icons.dart';
import '../adaptive/spinner.dart';
import '../auth/auth_ui.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../calendar_days.dart';
import '../l10n/l10n.dart';
import 'recovery_repository.dart';

/// Every marker on the way, per commitment: the ones already behind you,
/// the one you're walking toward, and what's still ahead.
class MilestonesScreen extends StatefulWidget {
  const MilestonesScreen({super.key, this.repository});

  /// Injectable so the screen can be driven with known commitments.
  final RecoveryRepository? repository;

  @override
  State<MilestonesScreen> createState() => _MilestonesScreenState();
}

class _MilestonesScreenState extends State<MilestonesScreen> {
  late final _repo = widget.repository ?? RecoveryRepository();
  List<RecoveryHabit>? _habits;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _habits = null;
      _error = false;
    });
    try {
      final habits = await _repo.fetchHabits();
      if (mounted) setState(() => _habits = habits);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  String _reachedOn(RecoveryHabit habit, int days) {
    final l10n = context.l10n;
    // By the calendar: adding 24-hour days lands on the evening before
    // once the clocks have gone back.
    final day = addCalendarDays(habit.dayOne, days - 1);
    final pattern = day.year == clock.now().year
        ? l10n.recoveryDatePattern
        : l10n.recoveryDatePatternWithYear;
    return DateFormat(pattern, l10n.localeName).format(day);
  }

  Widget _milestoneRow(RecoveryHabit habit, int days, String label,
      {required bool last}) {
    final c = context.brand;
    final reached = habit.daysIn >= days;
    final isNext = habit.nextMilestoneIn(context.l10n)?.$1 == days;
    final color = reached
        ? c.blue
        : isNext
            ? c.yellow
            : c.border;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: reached ? c.art(Pillars.blue) : c.card,
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 1.8),
                ),
                // The tick is cut out of the disc: white on blue, and navy
                // on the lighter blue of dark mode.
                child: reached
                    ? Icon(SysIcons.check, size: 15, color: c.card)
                    : null,
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    color: reached ? c.blue : c.border,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: reached || isNext
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: reached || isNext ? c.ink : c.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    reached
                        ? context.l10n
                            .milestonesReachedOn(_reachedOn(habit, days))
                        : context.l10n.milestonesDaysToGo(days - habit.daysIn),
                    style: TextStyle(
                      fontSize: 12,
                      color: isNext ? c.ink : c.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _habitCard(RecoveryHabit habit) {
    final c = context.brand;
    final l10n = context.l10n;
    final milestones = recoveryMilestonesIn(l10n);
    final reached = milestones.where((m) => habit.daysIn >= m.$1).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: c.card,
          border: Border.all(color: c.border, width: 1.2),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        habit.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        habit.bestStreakDays > habit.daysIn
                            ? l10n.milestonesReachedWithBest(
                                reached,
                                milestones.length,
                                habit.bestStreakDays,
                              )
                            : l10n.milestonesReached(
                                reached, milestones.length),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: c.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  l10n.recoveryDayNumber(habit.daysIn),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: c.blue,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            for (final (i, milestone) in milestones.indexed)
              _milestoneRow(
                habit,
                milestone.$1,
                milestone.$2,
                last: i == milestones.length - 1,
              ),
          ],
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
            l10n.milestonesLoadError,
            style: TextStyle(fontSize: 14, color: c.textMuted),
          ),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: _load, child: Text(l10n.commonTryAgain)),
        ],
      );
    }
    final habits = _habits;
    if (habits == null) {
      return const Padding(
        padding: EdgeInsets.only(top: 40),
        child: Center(child: AppSpinner(strokeWidth: 2.4)),
      );
    }
    if (habits.isEmpty) {
      return Text(
        l10n.milestonesEmpty,
        style: TextStyle(fontSize: 14, color: c.textMuted, height: 1.55),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final habit in habits) _habitCard(habit)],
    );
  }

  @override
  Widget build(BuildContext context) {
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
                  context.l10n.milestonesTitle,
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
                  context.l10n.milestonesSubtitle,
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
