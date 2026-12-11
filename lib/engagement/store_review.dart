import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// The App Store's id for the app.
const appStoreId = '6817309694';

/// The app's id on Google Play.
const playPackage = 'com.techgetafrica.yournotalone';

/// The stores' own review sheets, straight from the platform: StoreKit in
/// ios/Runner/AppDelegate.swift, Play's In-App Review in MainActivity.kt.
///
/// No plugin: in_app_review applies the old Kotlin Gradle plugin, which the
/// app's Android build (AGP 9, built-in Kotlin) refuses.
class StoreReview {
  const StoreReview._();

  static const _channel = MethodChannel('yournotalone/review');

  /// Whether this platform has a review sheet at all. Whether it then shows
  /// is the store's call: Apple at most three times a year and never in
  /// TestFlight, Play by its own quota and only for an app installed from
  /// Play. Neither says whether it did.
  static Future<bool> isAvailable() async =>
      !kIsWeb && (Platform.isIOS || Platform.isAndroid);

  /// Asks the store to show its sheet. Throws if the store can't be asked
  /// (no Play Store on the phone, say).
  static Future<void> request() => _channel.invokeMethod<void>('request');

  /// Where to write a review, best first: the App Store's write-a-review
  /// page; the Play Store app, then Play in a browser.
  @visibleForTesting
  static List<Uri> storePages({required bool ios}) => ios
      ? [
          Uri.parse(
            'https://apps.apple.com/app/id$appStoreId?action=write-review',
          ),
        ]
      : [
          Uri.parse('market://details?id=$playPackage'),
          Uri.parse(
            'https://play.google.com/store/apps/details?id=$playPackage',
          ),
        ];

  /// Opens the store page. Throws if nothing could open it.
  static Future<void> openStorePage() async {
    for (final uri in storePages(ios: Platform.isIOS)) {
      try {
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
          return;
        }
      } catch (e) {
        debugPrint('Could not open $uri: $e');
      }
    }
    throw StateError('No store page could be opened');
  }
}
