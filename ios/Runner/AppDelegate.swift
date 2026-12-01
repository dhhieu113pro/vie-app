import Flutter
import PDFKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var thumbnailChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    thumbnailChannel = FlutterMethodChannel(
      name: "vie/document-thumbnail",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    thumbnailChannel?.setMethodCallHandler { call, result in
      guard call.method == "pdf" else { result(FlutterMethodNotImplemented); return }
      guard let path = call.arguments as? String else { result(nil); return }
      DispatchQueue.global(qos: .utility).async {
        let document = PDFDocument(url: URL(fileURLWithPath: path))
        let data = document?.page(at: 0)?
          .thumbnail(of: CGSize(width: 144, height: 192), for: .mediaBox)
          .jpegData(compressionQuality: 0.85)
        DispatchQueue.main.async { result(data.map { FlutterStandardTypedData(bytes: $0) }) }
      }
    }

  }
}
