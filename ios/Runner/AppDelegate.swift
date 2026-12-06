import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private static let brightnessChannelName = "city.swim.school/screen_brightness"
  private var brightnessChannel: FlutterMethodChannel?
  private var priorBrightness: CGFloat?
  private var isBrightnessBoosted = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleWillResignActive),
      name: UIApplication.willResignActiveNotification,
      object: nil
    )
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: Self.brightnessChannelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(false)
        return
      }
      DispatchQueue.main.async {
        switch call.method {
        case "boostMax":
          if !self.isBrightnessBoosted {
            self.priorBrightness = UIScreen.main.brightness
          }
          UIScreen.main.brightness = 1.0
          self.isBrightnessBoosted = true
          result(true)
        case "restore":
          self.restoreScreenBrightness()
          result(true)
        case "getBrightness":
          result(Double(UIScreen.main.brightness))
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    brightnessChannel = channel
  }

  @objc private func handleWillResignActive() {
    restoreScreenBrightness()
  }

  private func restoreScreenBrightness() {
    guard isBrightnessBoosted else { return }
    if let original = priorBrightness {
      UIScreen.main.brightness = original
    }
    priorBrightness = nil
    isBrightnessBoosted = false
  }
}
