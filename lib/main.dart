import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmanager/workmanager.dart';

import 'adaptive/message.dart';
import 'app_navigation.dart';
import 'account/local_data.dart';
import 'appearance.dart';
import 'auth/auth_gate.dart';
import 'auth/auth_memory.dart';
import 'backgrounds/calm_visuals.dart';
import 'backgrounds/scene_library.dart';
import 'auth/login_screen.dart';
import 'auth/new_password_screen.dart';
import 'billing/purchases_service.dart';
import 'content/content_catalog.dart';
import 'courses/course_progress.dart';
import 'design/gallery_screen.dart';
import 'discover/saved_store.dart';
import 'engagement/engagement_service.dart';
import 'engagement/review_prompt.dart';
import 'media/download_store.dart';
import 'media/media_links.dart';
import 'media/now_playing.dart';
import 'brand.dart';
import 'home/home_shell.dart';
import 'l10n/l10n.dart';
import 'notifications/local_notifications.dart';
import 'notifications/session_notifications.dart';
import 'onboarding/first_run_preview.dart';
import 'onboarding/onboarding_ui.dart';
import 'practice/practice_repository.dart';
import 'privacy/app_lock.dart';
import 'privacy/lock_screens.dart';
import 'reminders/reminders_service.dart';
import 'sounds/sound_player.dart';
import 'splash_screen.dart';
import 'supabase_config.dart';
import 'support/crisis_resources.dart';

/// Sentry project `techgetafrica-e6/flutter`. A DSN only lets a client *send*
/// events — it reads nothing — so like the Supabase publishable key it is a
/// public identifier and ships in the binary.
const _sentryDsn =
    'https://cbe3a2de2666c01da0c597028501567c@o4512097235238912.ingest.us.sentry.io/4512097243430912';

/// Debug builds only: a build made with
/// `--dart-define=DESIGN_GALLERY=true` opens the design gallery after the
/// splash instead of the app, for looking at it on a device with no account.
const _galleryAsked = kDebugMode && bool.fromEnvironment('DESIGN_GALLERY');

Future<void> main() async {
  // Sentry wraps the whole launch: it installs the framework and platform
  // error hooks before anything else runs, so a crash during start-up is
  // reported too, then hands over to [_start].
  await SentryFlutter.init(_configureSentry, appRunner: _start);
}

void _configureSentry(SentryFlutterOptions options) {
  options.dsn = _sentryDsn;
  options.environment = kReleaseMode ? 'production' : 'development';
  // This is a mental-health app: an event carries the stack trace, device
  // model, OS and app version — enough to fix a crash — and never the IP
  // address, request headers or a screenshot, which could show what someone
  // was writing or which therapist they talked to.
  options.sendDefaultPii = false;
  options.attachScreenshot = false;
  // Performance tracing: every transaction while developing, one in five in
  // production, which is plenty to spot a slow screen without burning quota.
  // Screen transactions come from the SentryNavigatorObserver on MaterialApp.
  options.tracesSampleRate = kReleaseMode ? 0.2 : 1.0;
  // Session Replay. A replay of this app is a recording of someone's journal
  // and therapy, so production keeps only the replay of a session that hit an
  // error, and every piece of text and every image is masked — the SDK
  // default, restated so nobody flips it without reading this. Development
  // records every session so the feature can be checked.
  options.replay.sessionSampleRate = kReleaseMode ? 0.0 : 1.0;
  options.replay.onErrorSampleRate = 1.0;
  options.privacy.maskAllText = true;
  options.privacy.maskAllImages = true;
  // Logs: the app's own diagnostic lines, see [_forwardDebugPrintsToSentry].
  options.enableLogs = true;
}

/// Sends the app's `debugPrint` lines to Sentry Logs in release builds, where
/// nobody can read the console. Every one of them is a failure description
/// ("RevenueCat offerings failed: …", "Joining the session failed: …") and
/// most sit in catch blocks that otherwise swallow the error, so this is what
/// makes those failures visible in the field. They never carry user content.
void _forwardDebugPrintsToSentry() {
  if (!kReleaseMode) return;
  final console = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    console(message, wrapWidth: wrapWidth);
    if (message != null && message.isNotEmpty) {
      Sentry.logger.warn(message);
    }
  };
}

Future<void> _start() async {
  WidgetsFlutterBinding.ensureInitialized();
  _forwardDebugPrintsToSentry();

  // A widget that throws while building shows a plain grey rectangle in
  // release — no explanation, no way out. Give people something they can
  // act on instead. Sentry already has the exception by this point, through
  // FlutterError.onError, so it only needs logging here.
  ErrorWidget.builder = (details) {
    debugPrint('Widget build failed: ${details.exception}');
    return const _SomethingWentWrong();
  };
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );
  // The lock screen and notification player, so a sleep sound or a
  // meditation keeps going with the screen off and can be paused from
  // there. Never fatal (see NowPlaying.init): without it, audio still
  // plays, in the foreground only.
  try {
    await NowPlaying.init();
  } catch (error, stackTrace) {
    unawaited(Sentry.captureException(error, stackTrace: stackTrace));
  }
  await PurchasesService.instance.init();
  await initOnboardingFlags();
  await initAuthMemory();
  // Before any screen reads what's on the phone: the signed-in person's own
  // things, not whoever used it last (see LocalData).
  await LocalData.instance.init();
  final signedInAs = Supabase.instance.client.auth.currentUser?.id;
  if (signedInAs != null) LocalData.instance.signedIn(signedInAs);
  // After LocalData: the lock is the signed-in person's own setting.
  await AppLock.instance.load();
  unawaited(ReviewPrompt.instance.noteOpened());
  await AppearanceSetting.instance.load();
  await LocaleSetting.instance.load();
  await CrisisCountrySetting.instance.load();
  // Where the phone is, so the crisis numbers are this country's even when
  // the phone's language says another (a moment's work, not waited for).
  unawaited(CrisisCountrySetting.instance.detect());
  // Date names for every language, so a DateFormat never depends on which
  // locale's data the Material delegate happened to load first.
  await initializeDateFormatting();
  await CalmVisualsSetting.instance.load();
  await ContentCatalog.instance.load();
  // After the catalogue, which hands over its snapshot when it uses one.
  unawaited(SceneLibrary.instance.load());
  // Carries on with downloads queued last time.
  if (catalogSnapshotEnabled) unawaited(DownloadStore.instance.load());
  await _initSessionNotifications();
  runApp(SentryWidget(child: const MyApp()));
}

/// Notification taps open the session they're about, and a background
/// task checks for session news (WorkManager on Android, background app
/// refresh on iOS, where pushes are the main way news arrives). Never fatal.
Future<void> _initSessionNotifications() async {
  try {
    await LocalNotifications.ensureInitialized();
    LocalNotifications.onOpen = openSessionScreen;
    if (Platform.isAndroid || Platform.isIOS) {
      await Workmanager().initialize(sessionNotificationsCallback);
    }
  } catch (error, stackTrace) {
    debugPrint('Session notifications unavailable: $error');
    unawaited(Sentry.captureException(error, stackTrace: stackTrace));
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen(
      (state) {
        switch (state.event) {
          case AuthChangeEvent.initialSession || AuthChangeEvent.signedIn:
            _signedIn(state.session?.user.id);
          // A password-recovery email deep-links back into the app and signs
          // the user in; from there they still need to choose the new password.
          // It's a sign-in like any other first: on a shared phone it may be
          // someone other than the last person, so their own things and
          // reminders, not the last person's, before the new-password screen.
          case AuthChangeEvent.passwordRecovery:
            _signedIn(state.session?.user.id);
            if (!NewPasswordScreen.isShowing) {
              appNavigatorKey.currentState?.push(
                MaterialPageRoute(builder: (_) => const NewPasswordScreen()),
              );
            }
          // Without this, an expired or revoked session leaves the app sitting
          // in HomeShell with no user: every repository throws "Not signed in",
          // every screen reports it as a connection problem, and "Try again"
          // can never succeed. Send them somewhere they can actually recover.
          case AuthChangeEvent.signedOut:
            // Whatever was playing stops too (already, from Settings).
            unawaited(SoundPlayer.instance.stop().catchError((Object _) {}));
            unawaited(SessionNotifications.instance.stop());
            // Their things are set aside for when they're back, and their
            // reminders stop: the next person on this phone gets neither.
            LocalData.instance.signedOut();
            // Signed media links were the last person's to use.
            MediaLinks.instance.clear();
            CourseStore.instance.reset();
            unawaited(RemindersService.instance.cancelScheduled());
            unawaited(EngagementService.instance.signedOut());
            AppLock.instance.signedOut();
            _toLogin();
          default:
            break;
        }
      },
      onError: (Object error) {
        // A refresh that failed for network reasons arrives here with the
        // session intact, and the client retries it on its next tick. Only a
        // refresh token the server rejects ends the session, and that comes
        // through as a signedOut event above. Treating every stream error as
        // a sign-out used to log people out on an hourly refresh over bad
        // Wi-Fi. Nothing to do here but note it.
        debugPrint('Auth stream error (session kept): $error');
        // A sign-in, confirmation or password-reset link that couldn't be
        // used (expired, used already, or opened after asking for a newer
        // one) also arrives here. Without a word, the app just opened on the
        // login screen and nothing happened.
        // When an account made on this phone is still waiting to be
        // confirmed, a fresh link is one tap away.
        if (error is AuthException && error is! AuthRetryableFetchException) {
          final pending = pendingConfirmationEmail();
          AppMessenger.root()?.show(
            currentL10n().authLinkFailed,
            actionLabel: pending == null ? null : currentL10n().authSendNewLink,
            onAction: pending == null
                ? null
                : () => resendConfirmationEmail(pending),
            duration: const Duration(seconds: 10),
          );
        }
      },
    );
  }

  /// [userId] has signed in (or come back, or followed a password-reset
  /// link). Someone else on this phone gets their own local things, not
  /// the last person's (see LocalData), and their own reminders.
  void _signedIn(String? userId) {
    // Signed out from now on, the app opens on "Welcome back", not the
    // intro; and the confirmation it may have been waiting for is done.
    if (userId != null) markSignedInHere();
    if (userId != null && LocalData.instance.signedIn(userId)) {
      CourseStore.instance.reset();
      MediaLinks.instance.clear();
      unawaited(EngagementService.instance.signedOut());
      unawaited(
        RemindersService.instance.cancelScheduled().then(
          (_) => RemindersService.instance.refreshScheduled(),
        ),
      );
      // Their own session reminders and news, not the last person's.
      unawaited(SessionNotifications.instance.start());
      // Their own lock setting, which LocalData has just put back.
      unawaited(AppLock.instance.load());
    }
    // Practice finished offline, or as the app was killed, is written once
    // there's a signed-in user to write it for.
    unawaited(PracticeRepository().flushPending());
    unawaited(SavedStore.instance.sync());
  }

  void _toLogin() {
    appNavigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  /// Coming back to the app is the other natural moment to catch up.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(PracticeRepository().flushPending());
      unawaited(SavedStore.instance.syncIfStale());
      // A paid period that ended while the app was away ends premium,
      // even offline.
      unawaited(PurchasesService.instance.recheck(refresh: true));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge(
        [AppearanceSetting.instance, LocaleSetting.instance],
      ),
      builder: (context, _) => MaterialApp(
        navigatorKey: appNavigatorKey,
        scaffoldMessengerKey: appMessengerKey,
        // Gives Sentry the app-start transaction and one per named route;
        // the app's routes are unnamed today, so screens show up once they
        // get a RouteSettings name.
        navigatorObservers: [SentryNavigatorObserver(), appRoutes, appRouteObserver],
        debugShowCheckedModeBanner: false,
        title: appName,
        theme: buildAppTheme(Brightness.light),
        darkTheme: buildAppTheme(Brightness.dark),
        themeMode: AppearanceSetting.instance.value,
        // The phone's language unless one is picked in Settings; only the
        // languages this build offers (see l10n/l10n.dart).
        locale: LocaleSetting.instance.locale,
        supportedLocales: enabledLocales,
        localeListResolutionCallback: (preferred, _) =>
            resolveDeviceLocale(preferred),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        // Status-bar icons for screens without an app bar: dark on paper,
        // light on navy. An AppBar sets its own over this.
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: context.brand.systemOverlayStyle,
          // With the journal lock on, the app switcher sees the logo.
          child: PrivacyCover(child: child!),
        ),
        home: SplashScreen(
          next: _galleryAsked
              ? const GalleryScreen(exitTo: AuthGate())
              : firstRunPreview() ?? const AuthGate(),
        ),
      ),
    );
  }
}

/// Shown in place of a widget that failed to build.
class _SomethingWentWrong extends StatelessWidget {
  const _SomethingWentWrong();

  @override
  Widget build(BuildContext context) {
    final c = context.brand;
    final l10n = context.l10n;
    return Material(
      color: c.background,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.sentiment_dissatisfied_rounded,
                size: 40,
                color: c.textMuted,
              ),
              const SizedBox(height: 14),
              Text(
                l10n.somethingWentWrongTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                l10n.somethingWentWrongBody,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: c.textMuted, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
