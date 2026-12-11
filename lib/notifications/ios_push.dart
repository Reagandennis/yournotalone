import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Session news pushed to iPhones through Apple's own push service (APNs),
/// with no Firebase or other push SDK in between.
///
/// Android keeps checking in the background every 15 minutes; iOS doesn't
/// let an app do that reliably, so the server pushes session news straight
/// to the phone instead (supabase/functions/session-push, migration 0041).
/// The words are written per phone, in its language and time zone, the
/// same as the app writes them, and never name what a session is about.
abstract final class IosPush {
  static const _channel = MethodChannel('yournotalone/push');

  /// Pushes are only for the App Store build and Xcode builds; a simulator
  /// may or may not get a token.
  static bool get supported => Platform.isIOS;

  /// Which of Apple's push servers this build's token belongs to: the
  /// sandbox for Xcode builds, production for TestFlight and the App Store.
  /// The server tries the other one if Apple says the token is wrong for it.
  static String get environment => kReleaseMode ? 'production' : 'sandbox';

  /// This install's push token, as hex, or null when there isn't one (no
  /// network, or the phone couldn't register). Asks Apple each time:
  /// the answer is cached by iOS and changes after a restore or reinstall.
  static Future<String?> token() async {
    if (!supported) return null;
    try {
      final token = await _channel
          .invokeMethod<String>('register')
          .timeout(const Duration(seconds: 15));
      return token == null || token.isEmpty ? null : token;
    } catch (e) {
      debugPrint('No push token: $e');
      return null;
    }
  }
}
