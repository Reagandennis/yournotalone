import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The small taps iOS gives under the finger. iPhone only: Android keeps
/// the feedback it had. iOS itself skips them when the person has turned
/// system haptics off.
abstract final class Haptics {
  static bool get _on => defaultTargetPlatform == TargetPlatform.iOS;

  /// A choice changed: a tab, a segment, a mood.
  static void selection() {
    if (_on) HapticFeedback.selectionClick();
  }

  /// Something finished well: saved, logged.
  static void success() {
    if (_on) HapticFeedback.lightImpact();
  }

  /// About to do something that can't be undone.
  static void warning() {
    if (_on) HapticFeedback.mediumImpact();
  }
}
