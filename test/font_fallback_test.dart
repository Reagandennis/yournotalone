import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:yournotalone/brand.dart';

void main() {
  // With PingFang named as a fallback on iPhone, every screen was drawn in
  // it rather than in the system font: wide dots and hyphens, loose words.
  test('iPhone names no fallback font, Android keeps the CJK one', () {
    expect(fontFallbackFor(TargetPlatform.iOS), isNull);
    expect(fontFallbackFor(TargetPlatform.android), appFontFallback);

    for (final brightness in Brightness.values) {
      final ios = buildAppTheme(brightness, TargetPlatform.iOS);
      expect(ios.textTheme.bodyMedium?.fontFamilyFallback, isNull);
      expect(ios.textTheme.titleLarge?.fontFamilyFallback, isNull);
      expect(ios.appBarTheme.titleTextStyle?.fontFamilyFallback, isNull);
      expect(
        ios.cupertinoOverrideTheme?.textTheme?.textStyle.fontFamilyFallback,
        isNull,
      );

      final android = buildAppTheme(brightness, TargetPlatform.android);
      expect(android.textTheme.bodyMedium?.fontFamily, 'Poppins');
      expect(android.textTheme.bodyMedium?.fontFamilyFallback, appFontFallback);
      expect(
        android.appBarTheme.titleTextStyle?.fontFamilyFallback,
        appFontFallback,
      );
    }
  });
}
