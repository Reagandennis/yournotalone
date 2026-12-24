import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../app_navigation.dart';
import '../brand.dart';

/// Shows a short message — "Saved", "Email copied", an error — the way each
/// platform does: a SnackBar along the bottom on Android, as the app always
/// has, and a banner that drops in from the top on iPhone, like iOS's own
/// "Copied" notices.
///
/// Take one with [AppMessenger.of] *before* an `await` when the message
/// comes after it, as with [ScaffoldMessenger]; [showAppMessage] is the
/// one-line form.
class AppMessenger {
  const AppMessenger._android(ScaffoldMessengerState this._messenger)
      : _overlay = null;
  const AppMessenger._ios(OverlayState this._overlay) : _messenger = null;

  final ScaffoldMessengerState? _messenger;
  final OverlayState? _overlay;

  static AppMessenger of(BuildContext context) => context.isCupertino
      ? AppMessenger._ios(Overlay.of(context, rootOverlay: true))
      : AppMessenger._android(ScaffoldMessenger.of(context));

  /// Null where there's nowhere to show one, as [ScaffoldMessenger.maybeOf].
  static AppMessenger? maybeOf(BuildContext context) {
    if (context.isCupertino) {
      final overlay = Overlay.maybeOf(context, rootOverlay: true);
      return overlay == null ? null : AppMessenger._ios(overlay);
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    return messenger == null ? null : AppMessenger._android(messenger);
  }

  /// For a message from outside the widget tree (a sign-in link that
  /// didn't work): the app's root messenger, or null before it's built.
  static AppMessenger? root() {
    final navigator = appNavigatorKey.currentState;
    if (navigator == null) return null;
    if (navigator.context.isCupertino) {
      final overlay = navigator.overlay;
      return overlay == null ? null : AppMessenger._ios(overlay);
    }
    final messenger = appMessengerKey.currentState;
    return messenger == null ? null : AppMessenger._android(messenger);
  }

  /// Shows [text] for [duration], with an optional [actionLabel] button
  /// that runs [onAction] (an Undo). [replace] takes down a message still
  /// showing first; otherwise Android queues it after that one. On iPhone
  /// a new banner always takes the old one's place, as iOS does.
  void show(
    String text, {
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(milliseconds: 4000),
    bool replace = false,
  }) {
    final overlay = _overlay;
    if (overlay != null) {
      _TopBanner.show(
        overlay,
        text: text,
        actionLabel: actionLabel,
        onAction: onAction,
        duration: duration,
      );
      return;
    }
    final messenger = _messenger!;
    if (replace) messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(text),
        duration: duration,
        action: actionLabel == null
            ? null
            : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
      ),
    );
  }

  /// Takes down the message showing now, if any.
  void hide() {
    if (_overlay != null) {
      _TopBanner.hide();
    } else {
      _messenger!.hideCurrentSnackBar();
    }
  }
}

/// Shows [text] as a short message: see [AppMessenger.show].
void showAppMessage(
  BuildContext context,
  String text, {
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(milliseconds: 4000),
  bool replace = false,
}) =>
    AppMessenger.of(context).show(
      text,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
      replace: replace,
    );

/// The iPhone message: a rounded, blurred banner under the status bar that
/// slides down, stays for its duration, and slides back up. A tap or an
/// upward swipe puts it away sooner. VoiceOver reads it out as it arrives.
class _TopBanner extends StatefulWidget {
  const _TopBanner({
    super.key,
    required this.text,
    required this.actionLabel,
    required this.onAction,
    required this.duration,
    required this.onGone,
  });

  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Duration duration;
  final VoidCallback onGone;

  static OverlayEntry? _entry;
  static GlobalKey<_TopBannerState>? _key;

  static void show(
    OverlayState overlay, {
    required String text,
    required String? actionLabel,
    required VoidCallback? onAction,
    required Duration duration,
  }) {
    _removeNow();
    final key = GlobalKey<_TopBannerState>();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _TopBanner(
        key: key,
        text: text,
        actionLabel: actionLabel,
        onAction: onAction,
        duration: duration,
        onGone: () {
          if (_entry == entry) _removeNow();
        },
      ),
    );
    _entry = entry;
    _key = key;
    overlay.insert(entry);
  }

  static void hide() => _key?.currentState?._dismiss();

  static void _removeNow() {
    final entry = _entry;
    _entry = null;
    _key = null;
    if (entry != null && entry.mounted) entry.remove();
  }

  @override
  State<_TopBanner> createState() => _TopBannerState();
}

class _TopBannerState extends State<_TopBanner>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    reverseDuration: const Duration(milliseconds: 220),
  );
  late final _slide = Tween(
    begin: const Offset(0, -1.4),
    end: Offset.zero,
  ).animate(
    CurvedAnimation(
      parent: _motion,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    ),
  );
  Timer? _timer;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _motion.forward();
    _timer = Timer(widget.duration, _dismiss);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SemanticsService.sendAnnouncement(
        View.of(context),
        widget.text,
        Directionality.of(context),
      );
    });
  }

  Future<void> _dismiss() async {
    if (_leaving || !mounted) return;
    _leaving = true;
    _timer?.cancel();
    await _motion.reverse();
    widget.onGone();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final action = widget.actionLabel;
    final body = Row(
      children: [
        Expanded(
          child: Text(
            widget.text,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              height: 1.3,
              color: c.ink,
            ),
          ),
        ),
        if (action != null)
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            minimumSize: const Size(44, 44),
            onPressed: () {
              _dismiss();
              widget.onAction?.call();
            },
            child: Text(
              action,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: c.blue,
              ),
            ),
          ),
      ],
    );
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: SlideTransition(
                position: _slide,
                child: FadeTransition(
                  opacity: _motion,
                  child: GestureDetector(
                    onTap: _dismiss,
                    onVerticalDragEnd: (details) {
                      if ((details.primaryVelocity ?? 0) < -80) _dismiss();
                    },
                    child: Material(
                      type: MaterialType.transparency,
                      child: Semantics(
                        container: true,
                        liveRegion: true,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: c.isDark ? 0.35 : 0.12,
                                ),
                                blurRadius: 24,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: c.card.withValues(alpha: 0.84),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: c.border.withValues(alpha: 0.7),
                                    width: 0.5,
                                  ),
                                ),
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    18,
                                    action == null ? 14 : 4,
                                    action == null ? 18 : 6,
                                    action == null ? 14 : 4,
                                  ),
                                  child: body,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
