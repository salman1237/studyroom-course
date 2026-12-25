import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // The university guide's links (F076): web pages, Apple Maps, the dialer and mail. false when iOS can't open it.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AdmissionAidLinks") {
      let channel = FlutterMethodChannel(name: "admissionaid/links", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { call, result in
        guard call.method == "open", let args = call.arguments as? [String: Any],
          let text = args["url"] as? String, let url = URL(string: text),
          ["https", "http", "tel", "mailto"].contains(url.scheme ?? "")
        else {
          result(false)
          return
        }
        UIApplication.shared.open(url, options: [:]) { opened in result(opened) }
      }
    }
  }
}
