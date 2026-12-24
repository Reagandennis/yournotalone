import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../brand.dart';

/// Opens a create or edit screen — a journal entry, the profile, the
/// safety plan, a therapy request, the paywall.
///
/// Android: the usual page from the right, as before. iPhone: an iOS card
/// sheet that slides up over the page (which shrinks back behind it) and
/// closes with a swipe down — the way iOS presents something to fill in.
Future<T?> pushEditor<T>(
  BuildContext context,
  WidgetBuilder builder, {
  RouteSettings? settings,
}) {
  final Route<T> route = context.isCupertino
      ? _EditorSheetRoute<T>(builder: builder, settings: settings)
      : MaterialPageRoute<T>(builder: builder, settings: settings);
  return Navigator.of(context).push(route);
}

/// The route [pushEditor] pushes, for screens that hand out their own
/// route. Decided by the platform the app is running on, as the theme is.
Route<T> editorRoute<T>(WidgetBuilder builder, {RouteSettings? settings}) =>
    defaultTargetPlatform == TargetPlatform.iOS
    ? _EditorSheetRoute<T>(builder: builder, settings: settings)
    : MaterialPageRoute<T>(builder: builder, settings: settings);

/// Whether [context] is inside a screen [pushEditor] opened as a sheet, so
/// it shows Cancel/Done along the top instead of a back arrow.
bool isEditorSheet(BuildContext context) =>
    ModalRoute.of(context) is CupertinoSheetRoute;

class _EditorSheetRoute<T> extends CupertinoSheetRoute<T> {
  _EditorSheetRoute({required WidgetBuilder builder, super.settings})
      : super(
          // The screen's main list scrolls with the sheet's controller, so
          // pulling down at its top closes the sheet, as on iOS.
          scrollableBuilder: (context, controller) => PrimaryScrollController(
            controller: controller,
            child: Builder(builder: builder),
          ),
        );

  // The swipe down closes with Navigator.pop, which a PopScope can't hold
  // back. So while the screen is holding back (unsaved writing, see
  // UnsavedWorkGuard), the swipe is off, and Cancel asks first instead.
  @override
  bool get enableDrag => popDisposition != RoutePopDisposition.doNotPop;

  // The sheet's swipe reads [enableDrag] when its transition is built, and
  // keeps that answer. So when the screen starts or stops holding back — the
  // first letter typed, a save — the transition is built again; otherwise a
  // sheet that opened empty would still swipe away with writing in it.
  @override
  void registerPopEntry(PopEntry<Object?> popEntry) {
    super.registerPopEntry(popEntry);
    popEntry.canPopNotifier.addListener(_holdChanged);
    _holdChanged();
  }

  @override
  void unregisterPopEntry(PopEntry<Object?> popEntry) {
    popEntry.canPopNotifier.removeListener(_holdChanged);
    super.unregisterPopEntry(popEntry);
  }

  void _holdChanged() {
    // PopScope changes its answer while the screen builds, when the route
    // can't rebuild; it rebuilds right after instead.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (isActive) changedInternalState();
      });
    } else if (isActive) {
      changedInternalState();
    }
  }
}

/// The bar across the top of a sheet: [cancelLabel] on the left (which
/// leaves the way back does, so unsaved work still asks first), a [title],
/// and an optional [doneLabel] on the right, bold, as iOS draws it.
class SheetTopBar extends StatelessWidget {
  const SheetTopBar({
    super.key,
    required this.cancelLabel,
    this.title,
    this.doneLabel,
    this.onDone,
  });

  final String cancelLabel;
  final String? title;
  final String? doneLabel;

  /// Null leaves Done greyed out.
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    return SizedBox(
      height: 52,
      child: Row(
        children: [
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            onPressed: () => Navigator.of(context).maybePop(),
            child: Text(cancelLabel, style: const TextStyle(fontSize: 17)),
          ),
          Expanded(
            child: Text(
              title ?? '',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: c.ink,
              ),
            ),
          ),
          if (doneLabel != null)
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              onPressed: onDone,
              child: Text(
                doneLabel!,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            // Keeps the title centred.
            const SizedBox(width: 88),
        ],
      ),
    );
  }
}
