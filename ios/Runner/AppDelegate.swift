import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    StatementChannel.shared.register(with: messenger)
    FlutterMethodChannel(name: "vultra/symbols", binaryMessenger: messenger)
      .setMethodCallHandler { call, result in
        guard call.method == "render", let name = call.arguments as? String else {
          result(FlutterMethodNotImplemented)
          return
        }
        let config = UIImage.SymbolConfiguration(pointSize: 32, weight: .medium)
        guard let symbol = UIImage(systemName: name, withConfiguration: config) else {
          result(nil)
          return
        }
        let renderer = UIGraphicsImageRenderer(size: symbol.size)
        let data = renderer.pngData { _ in
          symbol.withTintColor(.white, renderingMode: .alwaysOriginal)
            .draw(at: .zero)
        }
        result(FlutterStandardTypedData(bytes: data))
      }
  }
}
