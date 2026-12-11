import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How long the app may sit in the background before the journal and mood
/// history lock again.
enum RelockAfter {
  immediately(Duration.zero),
  oneMinute(Duration(minutes: 1)),
  fifteenMinutes(Duration(minutes: 15));

  const RelockAfter(this.duration);

  final Duration duration;

  static RelockAfter fromName(String? name) => RelockAfter.values.firstWhere(
    (v) => v.name == name,
    orElse: () => RelockAfter.oneMinute,
  );
}

/// What came of asking the phone to check it's really its owner.
enum LockCheck {
  /// Face ID, a fingerprint or the phone's passcode matched.
  passed,

  /// Cancelled, or didn't match.
  failed,

  /// The phone has no screen lock (or no way to check one), so there's
  /// nothing to lock with.
  unavailable,
}

/// Asks the phone to confirm its owner, saying [reason].
typedef LockAuthenticator = Future<LockCheck> Function(String reason);

/// Whether a backgrounded app has been away long enough to lock again.
bool shouldRelock({
  required DateTime? backgroundedAt,
  required DateTime now,
  required RelockAfter after,
}) {
  if (backgroundedAt == null) return false;
  return !now.difference(backgroundedAt).isNegative &&
      now.difference(backgroundedAt) >= after.duration;
}

/// The lock on the journal and mood history: Face ID, a fingerprint or the
/// phone's own passcode, never a separate PIN to forget.
///
/// It's one person's setting (kept apart per account by LocalData, under
/// `privacy.`), and it locks only what someone has written or logged about
/// how they feel: the journal, the mood history and insights, and the
/// week's faces on Home. Crisis numbers, the safety plan and therapy stay
/// open, because a lock between someone and help in a hard moment would do
/// harm.
///
/// While it's on, the app also covers itself when it isn't in front, so the
/// app switcher's snapshot doesn't show a journal page.
class AppLock extends ChangeNotifier with WidgetsBindingObserver {
  AppLock._({LockAuthenticator? authenticator, DateTime Function()? now})
    : _authenticator = authenticator ?? _deviceAuthenticator,
      _now = now ?? DateTime.now;

  static final instance = AppLock._();

  /// A lock with its own clock and authenticator, for tests.
  @visibleForTesting
  factory AppLock.forTest({
    required LockAuthenticator authenticator,
    DateTime Function()? now,
  }) => AppLock._(authenticator: authenticator, now: now);

  static const enabledKey = 'privacy.lock';
  static const relockKey = 'privacy.relock_after';

  final LockAuthenticator _authenticator;
  final DateTime Function() _now;

  bool _enabled = false;
  RelockAfter _relockAfter = RelockAfter.oneMinute;
  bool _unlocked = false;
  bool _obscured = false;
  bool _checking = false;
  bool _observing = false;
  DateTime? _backgroundedAt;

  bool get enabled => _enabled;
  RelockAfter get relockAfter => _relockAfter;

  /// Whether the journal and mood history are behind the lock right now.
  bool get locked => _enabled && !_unlocked;

  /// Whether the app should cover itself: the lock is on and the app isn't
  /// in front (the app switcher, a call coming in, the notification shade).
  bool get obscured => _enabled && _obscured;

  /// Reads this person's setting. Called at start-up and after each
  /// sign-in, once LocalData has put the right person's keys in place.
  Future<void> load() async {
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(enabledKey) ?? false;
      _relockAfter = RelockAfter.fromName(prefs.getString(relockKey));
    } catch (e) {
      debugPrint('App lock setting unavailable: $e');
      _enabled = false;
    }
    _unlocked = false;
    notifyListeners();
  }

  /// Someone signed out: the next person starts locked out of nothing, and
  /// this person is locked again when they're back.
  void signedOut() {
    _enabled = false;
    _unlocked = false;
    _obscured = false;
    notifyListeners();
  }

  /// Turns the lock on, once the phone confirms it can check its owner
  /// (which also proves it to the person turning it on).
  Future<LockCheck> enable(String reason) async {
    final check = await _check(reason);
    if (check != LockCheck.passed) return check;
    _enabled = true;
    _unlocked = true;
    await _save();
    notifyListeners();
    return check;
  }

  /// Turns the lock off. Asks first: otherwise anyone holding the phone
  /// could switch it off in Settings and read on.
  Future<LockCheck> disable(String reason) async {
    if (!_enabled) return LockCheck.passed;
    final check = await _check(reason);
    // A phone whose screen lock was removed since can't check anything; the
    // person can still turn the lock off rather than be stuck with it.
    if (check == LockCheck.failed) return check;
    _enabled = false;
    _unlocked = false;
    await _save();
    notifyListeners();
    return LockCheck.passed;
  }

  Future<void> setRelockAfter(RelockAfter value) async {
    _relockAfter = value;
    await _save();
    notifyListeners();
  }

  /// Unlocks until the app has been away for [relockAfter].
  Future<LockCheck> unlock(String reason) async {
    if (!locked) return LockCheck.passed;
    final check = await _check(reason);
    if (check == LockCheck.unavailable) {
      // The screen lock was removed after this was turned on. The lock
      // can't work without one, and locking someone out of their own
      // journal for good would be worse than letting them in.
      _enabled = false;
      await _save();
    }
    if (check != LockCheck.failed) {
      _unlocked = true;
      notifyListeners();
    }
    return check;
  }

  /// Locks again straight away (the lock button on a locked screen's
  /// app bar, or a test).
  void lockNow() {
    if (!_enabled || !_unlocked) return;
    _unlocked = false;
    notifyListeners();
  }

  Future<LockCheck> _check(String reason) async {
    if (_checking) return LockCheck.failed;
    _checking = true;
    try {
      return await _authenticator(reason);
    } finally {
      _checking = false;
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(enabledKey, _enabled);
      await prefs.setString(relockKey, _relockAfter.name);
    } catch (e) {
      debugPrint('App lock setting not saved: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Face ID and the fingerprint sheet briefly take the app out of front
    // themselves; that isn't leaving.
    if (_checking) return;
    switch (state) {
      case AppLifecycleState.resumed:
        final relock = shouldRelock(
          backgroundedAt: _backgroundedAt,
          now: _now(),
          after: _relockAfter,
        );
        _backgroundedAt = null;
        final wasObscured = _obscured;
        _obscured = false;
        if (relock && _unlocked) {
          _unlocked = false;
          notifyListeners();
        } else if (wasObscured) {
          notifyListeners();
        }
      case AppLifecycleState.inactive:
        if (_enabled && !_obscured) {
          _obscured = true;
          notifyListeners();
        }
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        _backgroundedAt ??= _now();
        if (_enabled && !_obscured) {
          _obscured = true;
          notifyListeners();
        }
      case AppLifecycleState.detached:
        break;
    }
  }

  @visibleForTesting
  void debugSet({bool? enabled, bool? unlocked}) {
    if (enabled != null) _enabled = enabled;
    if (unlocked != null) _unlocked = unlocked;
    notifyListeners();
  }
}

Future<LockCheck> _deviceAuthenticator(String reason) async {
  final auth = LocalAuthentication();
  try {
    if (!await auth.isDeviceSupported()) return LockCheck.unavailable;
    final passed = await auth.authenticate(
      localizedReason: reason,
      // The phone's passcode, PIN or pattern is a fine way in too: a face
      // or finger isn't always set up, and a cut finger shouldn't lock
      // someone out of their own journal.
      biometricOnly: false,
      persistAcrossBackgrounding: true,
    );
    return passed ? LockCheck.passed : LockCheck.failed;
  } on LocalAuthException catch (e) {
    return switch (e.code) {
      LocalAuthExceptionCode.noCredentialsSet ||
      LocalAuthExceptionCode.noBiometricHardware => LockCheck.unavailable,
      _ => LockCheck.failed,
    };
  } catch (e) {
    debugPrint('Couldn\'t check the phone\'s owner: $e');
    return LockCheck.failed;
  }
}
