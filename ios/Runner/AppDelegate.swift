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

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
