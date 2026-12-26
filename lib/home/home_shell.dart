import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../adaptive/haptics.dart';
import '../app_navigation.dart';
import '../brand.dart';
import '../brand_layout.dart';
import '../design/components.dart';
import '../design/tokens.dart';
import '../care/therapist_sessions_screen.dart';
import '../courses/course_progress.dart';
import '../discover/content_index.dart';
import '../discover/saved_store.dart';
import '../engagement/engagement_service.dart';
import '../home_widgets/home_widget_sync.dart';
import '../journal/journal_hub_screen.dart';
import '../journal/new_entry.dart';
import '../l10n/l10n.dart';
import '../therapy/therapy_repository.dart';
import '../media/lapsed_downloads.dart';
import '../notifications/local_notifications.dart';
import '../notifications/notification_permission.dart';
import '../notifications/session_notifications.dart';
import '../recovery/recovery_screen.dart';
import '../reminders/reminders_service.dart';
import '../therapy/call_screen.dart';
import '../therapy/therapy_screen.dart';
import 'explore_tab.dart';
import 'home_tab.dart';
import 'you_tab.dart';

/// Opens the screen a tapped session notification is about: a therapist's
/// sessions, or the client's therapy screen.
///
/// If that screen is already open — the usual case, since people wait for
/// a session on it — it comes back to the front rather than being pushed
/// again on top of itself. If they're already in the call, nothing moves.
void openSessionScreen(String payload) {
  final navigator = appNavigatorKey.currentState;
  if (navigator == null || Supabase.instance.client.auth.currentUser == null) {
    return;
  }
  if (isNudgePayload(payload)) {
    if (appRoutes.isOpen(CallScreen.routeName)) return;
    EngagementService.instance.openNudge(navigator, payload);
    return;
  }
  if (payload == sessionPrepPayload || payload == sessionReflectPayload) {
    if (appRoutes.isOpen(CallScreen.routeName)) return;
    final prep = payload == sessionPrepPayload;
    Sentry.metrics.count(
      'session_note.opened',
      1,
      attributes: {'kind': SentryAttribute.string(prep ? 'prep' : 'reflect')},
    );
    final l10n = currentL10n();
    navigator.popUntil((route) => route.isFirst);
    openNewJournalEntry(
      navigator.context,
      title: prep
          ? l10n.homeBeforeSessionJournalTitle
          : l10n.homeAfterSessionJournalTitle,
      content: prep
          ? l10n.homeBeforeSessionJournalSeed
          : l10n.homeAfterSessionJournalSeed,
    );
    return;
  }
  if (payload.startsWith(reminderPayloadPrefix)) {
    openReminderTarget(
      navigator,
      payload.substring(reminderPayloadPrefix.length),
    );
    return;
  }
  if (appRoutes.isOpen(CallScreen.routeName)) return;
  final name = payload == 'therapist'
      ? TherapistSessionsScreen.routeName
      : TherapyScreen.routeName;
  if (appRoutes.isOpen(name)) {
    navigator.popUntil((route) => route.settings.name == name);
    return;
  }
  if (payload == 'therapist') {
    navigator.push(TherapistSessionsScreen.route());
    return;
  }
  // Their own sessions live on the Therapy tab: back to the shell, and
  // over to it.
  navigator.popUntil((route) => route.isFirst);
  homeTabRequest.value = ShellTab.therapy;
}

/// The tab a debug build made with `--dart-define=SHELL_TAB=3` opens on,
/// for looking at one tab on a device that can't be tapped from here.
/// Release builds never read it.
const _startTab = int.fromEnvironment('SHELL_TAB', defaultValue: 0);

/// The shell's tabs, in the order they sit on the bar.
abstract final class ShellTab {
  static const today = 0;
  static const explore = 1;
  static const therapy = 2;
  static const you = 3;
}

/// Asks the shell to switch tab (a [ShellTab]), for taps that arrive from
/// outside it, like a notification.
final homeTabRequest = ValueNotifier<int?>(null);

/// Where a tapped daily reminder leads: the morning check-in to the
/// check-in on Today, the pledge to recovery, evening pages to the journal, and
/// wind-down straight into the wind-down plan.
void openReminderTarget(NavigatorState navigator, String kindName) {
  final kind = ReminderKind.values.asNameMap()[kindName];
  if (kind == null) return;
  Sentry.metrics.count(
    'reminder.opened',
    1,
    attributes: {'kind': SentryAttribute.string(kind.name)},
  );
  if (appRoutes.isOpen(CallScreen.routeName)) return;
  navigator.popUntil((route) => route.isFirst);
  switch (kind) {
    case ReminderKind.checkin:
      homeTabRequest.value = ShellTab.today;
    case ReminderKind.pledge:
      navigator.push(MaterialPageRoute(builder: (_) => const RecoveryScreen()));
    case ReminderKind.journal:
      navigator.push(
        MaterialPageRoute(builder: (_) => const JournalHubScreen()),
      );
    case ReminderKind.windDown:
      // A catalogue without the plan (renamed, withdrawn) leaves the tap on
      // Home rather than throwing.
      final plan = contentIndex
          .where((i) => i.id == 'tool:Wind-down plan')
          .firstOrNull;
      if (plan == null) return;
      openContent(navigator.context, plan, source: 'reminder:windDown');
  }
}

/// The signed-in shell: Today, Explore, Therapy and You — on a glass bar
/// floating over the foot of the page on phones, a side rail where there's
/// room.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.therapyPrice});

  /// Hands Today a price instead of asking the server: for pictures of the
  /// app (test/preview_site_phones.dart).
  @visibleForTesting
  final Future<TherapyPriceQuote> Function()? therapyPrice;

  /// Switches the shell above [context] to [tab] (a [ShellTab]). False
  /// when there is no shell above it — a tab pumped on its own in a test —
  /// so the caller can open a page instead.
  static bool select(BuildContext context, int tab) {
    final shell = context.findAncestorStateOfType<_HomeShellState>();
    if (shell == null) return false;
    shell._select(tab);
    return true;
  }

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = kDebugMode && _startTab > 0 && _startTab < 4
      ? _startTab
      : ShellTab.today;

  /// One per tab: ticks each time that tab is picked, from another tab or
  /// tapped again, so it can catch up on what changed meanwhile.
  final _shown = [for (var i = 0; i < 4; i++) ValueNotifier(0)];

  /// Therapy and You are built the first time they're opened: neither
  /// needs to ask the server for anything before then.
  final _opened = <int>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Catch up on session news, and keep background checks in step with
    // whether there's a session to watch.
    SessionNotifications.instance.start();
    // People who signed up before the app asked, or who skipped the step:
    // the system prompt once, then never again from here.
    NotificationPermission.instance.promptIfNeverAsked();
    // The engagement engine: notes the visit, schedules the next nudges,
    // starts the reminders' two-week window again and brings the
    // home-screen widget up to date (see EngagementService).
    EngagementService.instance.appOpened();
    // A tap on the home-screen widget, now or the one that opened the app.
    HomeWidgetSync.instance.listen((uri) {
      final navigator = appNavigatorKey.currentState;
      if (navigator != null && !appRoutes.isOpen(CallScreen.routeName)) {
        openFromHomeWidget(navigator, uri);
      }
    });
    SavedStore.instance.load();
    CourseStore.instance.load();
    homeTabRequest.addListener(_onTabRequest);
    // Premium ended a month ago with its downloads still here: ask once.
    WidgetsBinding.instance.addPostFrameCallback((_) => _askAboutDownloads());
    final payload = LocalNotifications.takeLaunchPayload();
    if (payload != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => openSessionScreen(payload),
      );
    }
  }

  void _askAboutDownloads() {
    if (mounted) LapsedDownloads.instance.maybeAsk(context);
  }

  void _onTabRequest() {
    final index = homeTabRequest.value;
    if (index == null || !mounted) return;
    homeTabRequest.value = null;
    _select(index);
  }

  @override
  void dispose() {
    homeTabRequest.removeListener(_onTabRequest);
    WidgetsBinding.instance.removeObserver(this);
    for (final shown in _shown) {
      shown.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      SessionNotifications.instance.start();
      _askAboutDownloads();
      EngagementService.instance.appOpened();
    }
  }

  /// Keeps each tab's state (scroll position, filters) when the layout
  /// switches between the bottom bar and the side rail — an iPhone Duo
  /// unfolding, an iPad window being resized.
  final _tabsKey = GlobalKey();

  List<GlassTab> _destinations(BuildContext context) {
    final l10n = context.l10n;
    final ios = context.isCupertino;
    return [
      GlassTab(
        icon: ios ? CupertinoIcons.sun_max : Icons.wb_sunny_outlined,
        selectedIcon: ios
            ? CupertinoIcons.sun_max_fill
            : Icons.wb_sunny_rounded,
        label: l10n.shellTabToday,
      ),
      GlassTab(
        icon: ios ? CupertinoIcons.compass : Icons.explore_outlined,
        selectedIcon: ios ? CupertinoIcons.compass_fill : Icons.explore_rounded,
        label: l10n.shellTabExplore,
      ),
      GlassTab(
        icon: ios ? CupertinoIcons.chat_bubble_2 : Icons.forum_outlined,
        selectedIcon: ios
            ? CupertinoIcons.chat_bubble_2_fill
            : Icons.forum_rounded,
        label: l10n.shellTabTherapy,
      ),
      GlassTab(
        icon: ios ? CupertinoIcons.person : Icons.person_outline_rounded,
        selectedIcon: ios ? CupertinoIcons.person_fill : Icons.person_rounded,
        label: l10n.shellTabYou,
      ),
    ];
  }

  void _select(int i) {
    if (i < 0 || i >= _shown.length) return;
    setState(() => _index = i);
    _shown[i].value++;
  }

  @override
  Widget build(BuildContext context) {
    _opened.add(_index);
    final tabs = IndexedStack(
      key: _tabsKey,
      index: _index,
      children: [
        HomeTab(
          reselected: _shown[ShellTab.today],
          therapyPrice: widget.therapyPrice,
        ),
        // Today's sky runs up behind the status bar; the others start
        // below it.
        const SafeArea(bottom: false, child: ExploreTab()),
        if (_opened.contains(ShellTab.therapy))
          SafeArea(
            bottom: false,
            child: TherapyScreen(
              embedded: true,
              reselected: _shown[ShellTab.therapy],
            ),
          )
        else
          const SizedBox.shrink(),
        if (_opened.contains(ShellTab.you))
          SafeArea(
            bottom: false,
            child: YouTab(reselected: _shown[ShellTab.you]),
          )
        else
          const SizedBox.shrink(),
      ],
    );
    final destinations = _destinations(context);

    // Wide: the tabs down the side, as on iPad and iPhone Duo, and the
    // whole width for the page.
    if (isWideLayout(context)) {
      return Scaffold(
        body: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).navigationBarTheme.backgroundColor,
                border: Border(
                  right: BorderSide(color: context.brand.border, width: 1),
                ),
              ),
              child: SafeArea(
                right: false,
                child: NavigationRail(
                  backgroundColor: Colors.transparent,
                  selectedIndex: _index,
                  onDestinationSelected: _select,
                  labelType: NavigationRailLabelType.all,
                  groupAlignment: -0.85,
                  destinations: [
                    for (final tab in destinations)
                      NavigationRailDestination(
                        icon: Icon(tab.icon),
                        selectedIcon: Icon(tab.selectedIcon),
                        label: Text(tab.label),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: SafeArea(
                left: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: kWideMaxWidth),
                    child: tabs,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Phones: the glass bar floats over the foot of the page, which
    // scrolls on under it — each tab adds the room the bar takes (the
    // bottom padding it sees) to the end of its list.
    //
    // On iPhone the bar sits just above the home indicator, a little into
    // the safe area as the system's own bars do; on Android it clears the
    // navigation buttons entirely.
    final inset = MediaQuery.viewPaddingOf(context).bottom;
    final gap = context.isCupertino && inset > 0
        ? (inset - 12).clamp(12.0, inset)
        : inset + 12;
    return Scaffold(
      extendBody: true,
      body: SafeArea(top: false, bottom: false, child: tabs),
      bottomNavigationBar: Padding(
        padding: EdgeInsets.fromLTRB(Space.l, 0, Space.l, gap),
        child: GlassTabBar(
          tabs: destinations,
          index: _index,
          onSelect: (i) {
            if (i != _index && context.isCupertino) Haptics.selection();
            _select(i);
          },
        ),
      ),
    );
  }
}
