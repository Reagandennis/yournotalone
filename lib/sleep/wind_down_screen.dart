import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../adaptive/icons.dart';
import '../adaptive/message.dart';
import '../adaptive/pickers.dart';
import '../adaptive/spinner.dart';
import '../brand.dart';
import '../l10n/l10n.dart';
import '../notifications/notification_permission.dart';
import '../reminders/reminders_screen.dart';
import '../reminders/reminders_service.dart';
import '../toolkit/toolkit_ui.dart';
import 'sleep_content.dart';

const _bedtimeKey = 'sleep.bedtime';

/// Tonight's wind-down: the bedtime it counts back from, and which steps
/// are done. Kept on the phone; a new night starts a fresh checklist.
class WindDownPlan {
  WindDownPlan(this.bedtime, this.day, this.done);

  TimeOfDay bedtime;
  final String day;
  final Set<String> done;

  static String today([DateTime? now]) {
    final d = now ?? DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  static Future<WindDownPlan> load([DateTime? now]) async {
    final prefs = await SharedPreferences.getInstance();
    final bed = prefs.getString(_bedtimeKey) ?? '22:30';
    final parts = bed.split(':');
    final day = today(now);
    final raw = prefs.getString('sleep.winddown.$day');
    return WindDownPlan(
      TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
      day,
      raw == null ? {} : {...(jsonDecode(raw) as List).cast<String>()},
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _bedtimeKey,
      '${bedtime.hour.toString().padLeft(2, '0')}:${bedtime.minute.toString().padLeft(2, '0')}',
    );
    await prefs.setString('sleep.winddown.$day', jsonEncode(done.toList()));
  }

  /// The clock time [minutesBefore] bedtime.
  TimeOfDay at(int minutesBefore) {
    final total =
        (bedtime.hour * 60 + bedtime.minute - minutesBefore + 1440) % 1440;
    return TimeOfDay(hour: total ~/ 60, minute: total % 60);
  }

  /// When tonight's plan starts: its first step. The wind-down reminder
  /// belongs here, not at some other time of its own.
  TimeOfDay get start => at(windDownStartMinutes);
}

/// How long before lights out the plan starts: its earliest step.
final int windDownStartMinutes = windDownSteps
    .map((step) => step.minutesBefore)
    .reduce((a, b) => a > b ? a : b);

/// An hour of small steps counted back from a bedtime you choose, ticked
/// off as the evening goes, and a reminder when the first one is due.
class WindDownScreen extends StatefulWidget {
  const WindDownScreen({super.key, this.clock});

  final DateTime Function()? clock;

  @override
  State<WindDownScreen> createState() => _WindDownScreenState();
}

class _WindDownScreenState extends State<WindDownScreen> {
  WindDownPlan? _plan;

  /// The wind-down reminder: whether it's on, and when it goes off.
  bool _reminderOn = false;
  TimeOfDay? _reminderTime;

  final _reminders = RemindersService.instance;

  @override
  void initState() {
    super.initState();
    WindDownPlan.load(widget.clock?.call()).then((p) {
      if (mounted) setState(() => _plan = p);
    });
    _loadReminder();
  }

  Future<void> _loadReminder() async {
    try {
      final on = await _reminders.isEnabled(ReminderKind.windDown);
      final time = await _reminders.timeOf(ReminderKind.windDown);
      if (mounted) {
        setState(() {
          _reminderOn = on;
          _reminderTime = time;
        });
      }
    } catch (e) {
      debugPrint('Wind-down reminder not read: ${e.runtimeType}');
    }
  }

  Future<void> _pickBedtime() async {
    final plan = _plan!;
    final wasStart = plan.start;
    final picked = await pickTime(
      context,
      initialTime: plan.bedtime,
      helpText: context.l10n.windDownPickerTitle,
    );
    if (picked == null || !mounted) return;
    setState(() => plan.bedtime = picked);
    await plan.save();
    // A reminder that went off when the plan started keeps doing so; one
    // they set to a time of their own stays where they put it.
    if (_reminderOn && _reminderTime == wasStart && plan.start != wasStart) {
      await _setReminder(plan.start, moved: true);
    }
  }

  /// Turns the wind-down reminder on at [time], asking for notifications
  /// first if the phone doesn't allow them yet.
  Future<void> _setReminder(TimeOfDay time, {bool moved = false}) async {
    final l10n = context.l10n;
    final messenger = AppMessenger.of(context);
    if (!moved) {
      final granted = await NotificationPermission.instance
          .ensure(context, reason: NotificationReasons.reminders);
      if (!granted) return;
    }
    try {
      await _reminders.enable(ReminderKind.windDown, time);
      if (!mounted) return;
      setState(() {
        _reminderOn = true;
        _reminderTime = time;
      });
      final label = time.format(context);
      messenger.show(
        moved ? l10n.windDownReminderMoved(label) : l10n.windDownReminderSet(label),
        replace: true,
      );
    } catch (e) {
      debugPrint('Wind-down reminder not set: ${e.runtimeType}');
      messenger.show(l10n.remindersSetFailed, replace: true);
    }
  }

  Future<void> _openReminders() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const RemindersScreen()),
    );
    await _loadReminder();
  }

  void _toggle(String id) {
    final plan = _plan!;
    setState(
      () => plan.done.contains(id) ? plan.done.remove(id) : plan.done.add(id),
    );
    plan.save();
    if (plan.done.length == windDownSteps.length) {
      showAppMessage(context, context.l10n.windDownAllDone, replace: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final plan = _plan;
    if (plan == null) {
      return ToolkitScaffold(
        accent: sleepAccent,
        title: l10n.windDownTitle,
        children: const [Center(child: AppSpinner())],
      );
    }
    final c = context.brand;
    final bed = plan.bedtime.format(context);
    return ToolkitScaffold(
      accent: sleepAccent,
      title: l10n.windDownTitle,
      children: [
        ToolkitSection(
          title: l10n.windDownIntroTitle,
          subtitle: l10n.windDownIntroHint,
        ),
        ToolkitNote(
          tint: c.tint(sleepAccent, 0.08),
          child: Row(
            children: [
              Icon(Icons.bedtime_rounded, color: c.accent(sleepAccent)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.windDownLightsOutAt(bed),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                    Text(
                      l10n.windDownLightsOutHint,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: c.textMuted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _pickBedtime,
                child: Text(l10n.commonChange),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        for (final step in windDownSteps)
          _StepTile(
            step: step,
            time: plan.at(step.minutesBefore).format(context),
            done: plan.done.contains(step.id),
            onTap: () => _toggle(step.id),
          ),
        const SizedBox(height: 12),
        ToolkitNote(
          child: Row(
            children: [
              Icon(
                _reminderOn
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_none_rounded,
                color: _reminderOn ? c.accent(sleepAccent) : c.textMuted,
              ),
              const SizedBox(width: 12),
              // Says what's set, rather than "Set it" to someone who
              // already has; and "Set it" sets it, at the time the plan
              // starts, instead of sending them off to find it.
              Expanded(
                child: Text(
                  _reminderOn
                      ? l10n.windDownReminderOn(
                          (_reminderTime ?? plan.start).format(context),
                        )
                      : l10n.windDownReminderOff(plan.start.format(context)),
                  style: TextStyle(
                    fontSize: 13,
                    color: c.ink,
                    height: 1.45,
                  ),
                ),
              ),
              TextButton(
                onPressed: _reminderOn
                    ? _openReminders
                    : () => _setReminder(plan.start),
                child: Text(
                  _reminderOn
                      ? l10n.commonChange
                      : l10n.windDownReminderButton,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.step,
    required this.time,
    required this.done,
    required this.onTap,
  });

  final WindDownStep step;
  final String time;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final mutedOnInk = c.onInk.withValues(alpha: 0.7);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: done ? c.ink : c.card,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: done
                        ? c.onInk.withValues(alpha: 0.24)
                        : c.tint(sleepAccent, 0.08),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    done ? SysIcons.check : step.icon,
                    size: 20,
                    color: done ? c.onInk : c.accent(sleepAccent),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.windDownStepTime(time, step.minutesBefore),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: done ? mutedOnInk : c.accent(sleepAccent),
                          letterSpacing: 0.3,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        step.title,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: done ? c.onInk : c.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        step.detail,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: done ? mutedOnInk : c.textMuted,
                          height: 1.4,
                        ),
                      ),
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
