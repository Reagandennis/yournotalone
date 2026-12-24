import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../brand.dart';

/// "Working on it": Material's turning ring on Android, as before, and
/// iOS's activity indicator (the grey petals) on iPhone. For progress
/// with a known amount — a download — use a [CircularProgressIndicator]
/// with a value, which iOS draws as a ring too.
class AppSpinner extends StatelessWidget {
  const AppSpinner({super.key, this.color, this.strokeWidth});

  final Color? color;

  /// Android's ring only; iOS's indicator has no stroke.
  final double? strokeWidth;

  @override
  Widget build(BuildContext context) {
    if (context.isCupertino) return CupertinoActivityIndicator(color: color);
    return CircularProgressIndicator(color: color, strokeWidth: strokeWidth);
  }
}
