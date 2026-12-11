import Flutter
import UIKit
import StoreKit
import UserNotifications
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// The background check for session news (lib/notifications), the same
  /// identifier as in Info.plist's BGTaskSchedulerPermittedIdentifiers.
  private static let sessionCheckTask = "therapy-session-check"

  /// Dart calls waiting for this install's push token.
  private var tokenRequests: [FlutterResult] = []

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Notifications shown while the app is open, and taps on them — local
    // ones and session pushes alike — go through flutter_local_notifications,
    // which hears about them through this delegate.
    UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate

    // Background app refresh for session news. iOS wants the handler
    // registered before launch finishes; the background engine gets every
    // plugin, as the app's own does.
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    WorkmanagerPlugin.registerPeriodicTask(
      withIdentifier: AppDelegate.sessionCheckTask,
      earliestBeginInSeconds: NSNumber(value: 15 * 60)
    )
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // Session pushes come straight from Apple's push service, no SDK: Dart
    // asks for the token here (lib/notifications/ios_push.dart) and gives
    // it to the server.
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "YnaPushToken")
    else { return }
    let channel = FlutterMethodChannel(
      name: "yournotalone/push",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "register" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.requestPushToken(result)
    }

    // The App Store's own "Enjoying the app?" sheet, at a good moment
    // (lib/engagement/review_prompt.dart). iOS decides whether it shows.
    if let reviews = engineBridge.pluginRegistry.registrar(forPlugin: "YnaStoreReview") {
      FlutterMethodChannel(name: "yournotalone/review", binaryMessenger: reviews.messenger())
        .setMethodCallHandler { call, result in
          guard call.method == "request" else {
            result(FlutterMethodNotImplemented)
            return
          }
          guard
            let scene = UIApplication.shared.connectedScenes
              .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene
          else {
            result(FlutterError(code: "no_scene", message: "The app isn't on screen", details: nil))
            return
          }
          if #available(iOS 16.0, *) {
            AppStore.requestReview(in: scene)
          } else {
            SKStoreReviewController.requestReview(in: scene)
          }
          result(nil)
        }
    }
  }

  private func requestPushToken(_ result: @escaping FlutterResult) {
    tokenRequests.append(result)
    // iOS answers from its cache when it can, through one of the two
    // callbacks below.
    if tokenRequests.count == 1 {
      UIApplication.shared.registerForRemoteNotifications()
    }
  }

  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    let token = deviceToken.map { String(format: "%02x", $0) }.joined()
    let waiting = tokenRequests
    tokenRequests.removeAll()
    waiting.forEach { $0(token) }
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    let waiting = tokenRequests
    tokenRequests.removeAll()
    waiting.forEach {
      $0(FlutterError(code: "unavailable", message: error.localizedDescription, details: nil))
    }
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
  }
}
