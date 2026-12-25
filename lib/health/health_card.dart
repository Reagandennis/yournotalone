import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../brand.dart';
import '../design/components.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import 'health_screen.dart';
import 'health_service.dart';

/// Health on the You tab. Once linked: last night's sleep and yesterday's
/// steps. Before that: one offer to link, made after the first week and
/// not again once it has been turned down; Settings keeps the way in.
/// Nothing at all where the phone has no health data to offer.
class HealthCard extends StatefulWidget {
  const HealthCard({super.key, this.accountAge});

  /// How long they've had an account; from the signed-in user when null.
  final Duration? accountAge;

  /// How long someone has the app before it asks about their health data.
  static const offerAfter = Duration(days: 7);

  /// Whether to offer linking health data now: only where it can be
  /// linked and isn't, only after the first week, and never again once
  /// the offer has been turned down.
  static bool shouldOffer({
    required HealthStatus status,
    required Duration? accountAge,
    required bool turnedDown,
  }) =>
      (status == HealthStatus.notConnected ||
          status == HealthStatus.needsInstall) &&
      !turnedDown &&
      accountAge != null &&
      accountAge >= offerAfter;

  @override
  State<HealthCard> createState() => _HealthCardState();
}

class _HealthCardState extends State<HealthCard> {
  static const _dismissedKey = 'health.invite_dismissed_at';

  final _service = HealthService.instance;

  /// Hidden until it's known that the offer was never turned down.
  bool _inviteHidden = true;

  @override
  void initState() {
    super.initState();
    _service.addListener(_changed);
    _loadDismissed();
  }

  @override
  void dispose() {
    _service.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Duration? get _accountAge {
    if (widget.accountAge != null) return widget.accountAge;
    final created = DateTime.tryParse(
      Supabase.instance.client.auth.currentUser?.createdAt ?? '',
    );
    return created == null ? null : DateTime.now().difference(created);
  }

  Future<void> _loadDismissed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hidden = prefs.getString(_dismissedKey) != null;
      if (mounted) setState(() => _inviteHidden = hidden);
    } catch (_) {
      if (mounted) setState(() => _inviteHidden = false);
    }
  }

  Future<void> _dismiss() async {
    setState(() => _inviteHidden = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_dismissedKey, DateTime.now().toIso8601String());
    } catch (_) {}
  }

  void _open() => Navigator.of(context).push(HealthScreen.route());

  @override
  Widget build(BuildContext context) {
    if (_service.connected) return _connected(context);
    return HealthCard.shouldOffer(
          status: _service.status,
          accountAge: _accountAge,
          turnedDown: _inviteHidden,
        )
        ? _invite(context)
        : const SizedBox.shrink();
  }

  Widget _invite(BuildContext context) {
    final c = context.brand;
    final t = context.type;
    final l10n = context.l10n;
    return PlainCard(
      padding: const EdgeInsets.fromLTRB(Space.l, Space.l, Space.s, Space.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const IconHolder(icon: Icons.favorite_border_rounded),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: Space.s),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.healthInviteTitle,
                        style: t.heading.copyWith(fontSize: 16),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l10n.healthInviteBody(HealthService.platformName),
                        style: t.caption.copyWith(
                          fontSize: 13,
                          color: c.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: _dismiss,
                child: Text(l10n.healthInviteLater),
              ),
              TextButton(onPressed: _open, child: Text(l10n.healthInviteConnect)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _connected(BuildContext context) {
    final l10n = context.l10n;
    final now = DateTime.now();
    final history = _service.history;
    final today = history.on(now);
    final yesterday = history.on(DateTime(now.year, now.month, now.day - 1));
    final locale = Localizations.localeOf(context).toString();
    final sleep = today?.sleepMinutes;
    final steps = yesterday?.steps;
    return PlainCard(
      onTap: _open,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.healthCardTitle,
            style: context.type.heading.copyWith(fontSize: 16),
          ),
          const SizedBox(height: Space.m),
          Row(
            children: [
              Expanded(
                child: _stat(
                  Icons.bedtime_rounded,
                  l10n.healthLastNight,
                  sleep == null
                      ? l10n.healthNoSleep
                      : l10n.healthSleepValue(sleep ~/ 60, sleep % 60),
                ),
              ),
              Expanded(
                child: _stat(
                  Icons.directions_walk_rounded,
                  l10n.healthYesterday,
                  steps == null
                      ? l10n.healthNoSteps
                      : l10n.healthStepsValue(
                          NumberFormat.decimalPattern(locale).format(steps),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(IconData icon, String label, String value) {
    final c = context.brand;
    final t = context.type;
    return Row(
      children: [
        Icon(icon, size: 18, color: c.textMuted),
        const SizedBox(width: Space.s),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: t.caption),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.label.copyWith(fontSize: 14, color: c.ink),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
