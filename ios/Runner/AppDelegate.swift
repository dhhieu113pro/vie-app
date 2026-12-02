import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    guard super.application(application, didFinishLaunchingWithOptions: launchOptions) else {
      return false
    }

    // Vie's engine downloads can pause if iOS auto-locks while Vie is open.
    let notifications = NotificationCenter.default
    notifications.addObserver(
      self,
      selector: #selector(updateIdleTimer(_:)),
      name: UIScene.didActivateNotification,
      object: nil
    )
    notifications.addObserver(
      self,
      selector: #selector(updateIdleTimer(_:)),
      name: UIScene.willDeactivateNotification,
      object: nil
    )
    return true
  }

  @objc private func updateIdleTimer(_ notification: Notification) {
    // Restore normal auto-lock when Vie no longer has focus.
    UIApplication.shared.isIdleTimerDisabled = notification.name == UIScene.didActivateNotification
  }

  override func application(
    _ application: UIApplication,
    handleEventsForBackgroundURLSession identifier: String,
    completionHandler: @escaping () -> Void
  ) {
    guard identifier == EngineArchiveTransfers.sessionID else {
      super.application(application, handleEventsForBackgroundURLSession: identifier,
                        completionHandler: completionHandler)
      return
    }
    EngineArchiveTransfers.shared.reconnect(completion: completionHandler)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let transfers = FlutterMethodChannel(
      name: "vie/ios-engine-archives", binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    transfers.setMethodCallHandler { call, result in
      EngineArchiveTransfers.shared.handle(call, result: result)
    }
  }
}
