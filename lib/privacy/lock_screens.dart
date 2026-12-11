import 'dart:async';

import 'package:flutter/material.dart';

import '../auth/auth_ui.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../l10n/l10n.dart';
import 'app_lock.dart';

/// Shows [child] only while the journal and mood history are unlocked;
/// otherwise a locked page that asks the phone to check its owner.
class LockGate extends StatelessWidget {
  const LockGate({super.key, required this.child, this.lock});

  final Widget child;

  /// For tests; the app's own lock otherwise.
  final AppLock? lock;

  @override
  Widget build(BuildContext context) {
    final appLock = lock ?? AppLock.instance;
    return ListenableBuilder(
      listenable: appLock,
      builder: (context, _) =>
          appLock.locked ? LockedView(lock: appLock) : child,
    );
  }
}

/// The page in place of a locked journal or mood history. Asks once on
/// its own when it appears; after a cancel, the button asks again.
class LockedView extends StatefulWidget {
  const LockedView({super.key, required this.lock});

  final AppLock lock;

  @override
  State<LockedView> createState() => _LockedViewState();
}

class _LockedViewState extends State<LockedView> {
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    // Only when this page is what's in front: a locked screen further down
    // the stack mustn't pop Face ID up over the one on top.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (ModalRoute.of(context)?.isCurrent ?? true) unawaited(_unlock());
    });
  }

  Future<void> _unlock() async {
    if (_asking) return;
    setState(() => _asking = true);
    await widget.lock.unlock(context.l10n.lockReason);
    if (mounted) setState(() => _asking = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    return Scaffold(
      body: SafeArea(
        child: ReadableWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 12, 28, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BackChip(),
                const Spacer(),
                Center(
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: c.tint(Pillars.blue, 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.lock_rounded,
                      size: 34,
                      color: c.accent(Pillars.blue),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  l10n.lockLockedTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w600,
                    color: c.ink,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  l10n.lockLockedBody,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: c.textMuted,
                    height: 1.5,
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  child: AuthSubmitButton(
                    label: l10n.lockUnlock,
                    loading: _asking,
                    onPressed: _unlock,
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

/// Covers the whole app while the lock is on and the app isn't in front,
/// so the app switcher's snapshot is the logo, not a journal page.
class PrivacyCover extends StatelessWidget {
  const PrivacyCover({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppLock.instance,
      child: child,
      builder: (context, child) => Stack(
        children: [
          child!,
          if (AppLock.instance.obscured)
            Positioned.fill(
              child: ColoredBox(
                color: context.brand.background,
                child: Center(
                  child: Image.asset(
                    context.brand.pillarsAsset,
                    width: 120,
                    errorBuilder: (_, _, _) => Icon(
                      Icons.lock_rounded,
                      size: 40,
                      color: context.brand.textMuted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The Settings row's value: on or off.
String lockStatusLabel(AppLocalizations l10n) =>
    AppLock.instance.enabled ? l10n.lockStatusOn : l10n.lockStatusOff;

String relockLabel(AppLocalizations l10n, RelockAfter after) => switch (after) {
  RelockAfter.immediately => l10n.lockRelockImmediately,
  RelockAfter.oneMinute => l10n.lockRelockOneMinute,
  RelockAfter.fifteenMinutes => l10n.lockRelockFifteenMinutes,
};

/// Settings → Journal & mood lock.
class AppLockScreen extends StatefulWidget {
  const AppLockScreen({super.key, this.lock});

  /// For tests; the app's own lock otherwise.
  final AppLock? lock;

  static Route<void> route() =>
      MaterialPageRoute(builder: (_) => const AppLockScreen());

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  AppLock get _lock => widget.lock ?? AppLock.instance;
  bool _busy = false;

  Future<void> _toggle(bool on) async {
    if (_busy) return;
    final l10n = context.l10n;
    setState(() => _busy = true);
    final check = on
        ? await _lock.enable(l10n.lockEnableReason)
        : await _lock.disable(l10n.lockDisableReason);
    if (!mounted) return;
    setState(() => _busy = false);
    if (check == LockCheck.unavailable) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(l10n.lockUnavailableTitle),
          content: Text(l10n.lockUnavailableBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.commonClose),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    return Scaffold(
      body: SafeArea(
        child: ReadableWidth(
          child: ListenableBuilder(
            listenable: _lock,
            builder: (context, _) => ListView(
              padding: const EdgeInsets.fromLTRB(28, 12, 28, 32),
              children: [
                const Align(
                  alignment: Alignment.centerLeft,
                  child: BackChip(),
                ),
                const SizedBox(height: 20),
                Text(
                  l10n.lockScreenTitle,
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
                  l10n.lockScreenIntro,
                  style: TextStyle(
                    fontSize: 14,
                    color: c.textMuted,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 20),
                Material(
                  color: c.card,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: c.border, width: 1.2),
                  ),
                  child: SwitchListTile.adaptive(
                    value: _lock.enabled,
                    onChanged: _busy ? null : _toggle,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    title: Text(
                      l10n.lockSwitchLabel,
                      style: TextStyle(fontSize: 15, color: c.ink),
                    ),
                  ),
                ),
                if (_lock.enabled) ...[
                  const SizedBox(height: 24),
                  Text(
                    l10n.lockRelockTitle,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  RadioGroup<RelockAfter>(
                    groupValue: _lock.relockAfter,
                    onChanged: (value) {
                      if (value != null) unawaited(_lock.setRelockAfter(value));
                    },
                    child: Column(
                      children: [
                        for (final option in RelockAfter.values)
                          RadioListTile<RelockAfter>(
                            value: option,
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              relockLabel(l10n, option),
                              style: TextStyle(fontSize: 14.5, color: c.ink),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.health_and_safety_outlined,
                      size: 20,
                      color: c.textMuted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        l10n.lockWhatStaysOpen,
                        style: TextStyle(
                          fontSize: 13,
                          color: c.textMuted,
                          height: 1.5,
                        ),
                      ),
                    ),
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
