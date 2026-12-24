import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../brand.dart';
import 'haptics.dart';

/// One button on an alert from [showAppAlert].
class AlertAction<T> {
  const AlertAction(
    this.label,
    this.value, {
    this.destructive = false,
    this.cancel = false,
  });

  final String label;

  /// What [showAppAlert] returns when this button is pressed.
  final T value;

  /// Deletes, discards or signs out: drawn in red.
  final bool destructive;

  /// The way out without doing anything. On iPhone it's drawn bold, as iOS
  /// draws Cancel, and goes last when the buttons stack.
  final bool cancel;
}

/// An alert with a [title], an optional [body] and a row of [actions];
/// returns the pressed action's value, or null when dismissed.
///
/// Android: a Material [AlertDialog] with text buttons, the destructive one
/// in red, as the app has always drawn them. iPhone: a
/// [CupertinoAlertDialog], which iOS doesn't let a tap outside dismiss.
Future<T?> showAppAlert<T>(
  BuildContext context, {
  String? title,
  String? body,
  Widget? content,
  required List<AlertAction<T>> actions,
  bool barrierDismissible = true,
}) {
  assert(body == null || content == null, 'Give a body or content, not both');
  if (context.isCupertino) {
    // Three or more buttons stack, and iOS puts Cancel at the bottom.
    final ordered = actions.length > 2
        ? [...actions.where((a) => !a.cancel), ...actions.where((a) => a.cancel)]
        : actions;
    return showCupertinoDialog<T>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: title == null ? null : Text(title),
        content: content ?? (body == null ? null : Text(body)),
        actions: [
          for (final action in ordered)
            CupertinoDialogAction(
              isDestructiveAction: action.destructive,
              isDefaultAction: action.cancel,
              onPressed: () => Navigator.of(dialogContext).pop(action.value),
              child: Text(action.label),
            ),
        ],
      ),
    );
  }
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (dialogContext) => AlertDialog(
      title: title == null ? null : Text(title),
      content: content ?? (body == null ? null : Text(body)),
      actions: [
        for (final action in actions)
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(action.value),
            style: action.destructive
                ? TextButton.styleFrom(foregroundColor: dialogContext.brand.red)
                : null,
            child: Text(action.label),
          ),
      ],
    ),
  );
}

/// Asks before doing something: true when [confirmLabel] is pressed, false
/// for [cancelLabel] or a dismissal. [destructive] draws the confirm button
/// in red.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  String? body,
  required String cancelLabel,
  required String confirmLabel,
  bool destructive = false,
  bool barrierDismissible = true,
}) async {
  // iPhone: a firmer tap before something that can't be undone.
  if (destructive) Haptics.warning();
  final confirmed = await showAppAlert<bool>(
    context,
    title: title,
    body: body,
    barrierDismissible: barrierDismissible,
    actions: [
      AlertAction(cancelLabel, false, cancel: true),
      AlertAction(confirmLabel, true, destructive: destructive),
    ],
  );
  return confirmed == true;
}

/// A dialog that only says something is happening — [message] beside a
/// spinner — and can't be dismissed. Close it with `Navigator.pop` on the
/// same context once the work is done.
void showAppProgress(BuildContext context, String message) {
  if (context.isCupertino) {
    showCupertinoDialog<void>(
      context: context,
      builder: (_) => CupertinoAlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CupertinoActivityIndicator(radius: 12),
            const SizedBox(height: 12),
            Text(message),
          ],
        ),
      ),
    );
    return;
  }
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      content: Row(
        children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(width: 16),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );
}
