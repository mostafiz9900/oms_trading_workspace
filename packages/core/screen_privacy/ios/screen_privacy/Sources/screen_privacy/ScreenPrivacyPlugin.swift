import Flutter
import UIKit

/// iOS cannot block screenshots. While a secure screen is shown, this covers
/// the app with a blur in the app switcher and while the screen is being
/// recorded or mirrored.
public class ScreenPrivacyPlugin: NSObject, FlutterPlugin {
  private var secure = false
  private var cover: UIView?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.oms.core/screen_privacy",
      binaryMessenger: registrar.messenger())
    let instance = ScreenPrivacyPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
    instance.observe()
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "setSecure" else {
      result(FlutterMethodNotImplemented)
      return
    }
    secure = (call.arguments as? Bool) ?? false
    DispatchQueue.main.async { self.updateForCapture() }
    result(nil)
  }

  private func observe() {
    let center = NotificationCenter.default
    for name in [UIApplication.willResignActiveNotification, UIScene.willDeactivateNotification] {
      center.addObserver(self, selector: #selector(willResignActive), name: name, object: nil)
    }
    for name in [UIApplication.didBecomeActiveNotification, UIScene.didActivateNotification] {
      center.addObserver(self, selector: #selector(didBecomeActive), name: name, object: nil)
    }
    center.addObserver(
      self, selector: #selector(captureChanged),
      name: UIScreen.capturedDidChangeNotification, object: nil)
  }

  @objc private func willResignActive() {
    if secure { showCover() }
  }

  @objc private func didBecomeActive() {
    updateForCapture()
  }

  @objc private func captureChanged() {
    updateForCapture()
  }

  /// Covered while secure and the screen is recorded / mirrored, else shown.
  private func updateForCapture() {
    if secure && isCaptured() {
      showCover()
    } else {
      hideCover()
    }
  }

  private func isCaptured() -> Bool {
    if let scene = keyWindow()?.windowScene {
      return scene.screen.isCaptured
    }
    return false
  }

  private func keyWindow() -> UIWindow? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
    return windows.first { $0.isKeyWindow } ?? windows.first
  }

  private func showCover() {
    guard cover == nil, let window = keyWindow() else { return }
    let view = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
    view.frame = window.bounds
    view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    window.addSubview(view)
    cover = view
  }

  private func hideCover() {
    cover?.removeFromSuperview()
    cover = nil
  }
}
