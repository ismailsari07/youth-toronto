import Flutter
import UIKit

/// The native side of lib/ui/native/ (plan and decisions: docs/NATIVE-UI.md).
/// Made again for every engine: iOS can drop a suspended app's scene and
/// connect a new one (see AppDelegate).
final class NativeUIBridge {
  static let menuButtonType = "ca.papemosque.app/menu_button"

  private let channel: FlutterMethodChannel
  private var style: UIUserInterfaceStyle = .unspecified
  private var sceneObserver: NSObjectProtocol?

  init(registrar: FlutterApplicationRegistrar) {
    let messenger = registrar.messenger()
    channel = FlutterMethodChannel(name: "ca.papemosque.app/native_ui", binaryMessenger: messenger)
    registrar.register(MenuButtonFactory(messenger: messenger), withId: NativeUIBridge.menuButtonType)

    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "setAppearance" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.style = NativeUIBridge.style(call.arguments as? String)
      self?.applyStyle()
      result(nil)
    }
    // The first call can arrive before the scene has its window.
    sceneObserver = NotificationCenter.default.addObserver(
      forName: UIScene.didActivateNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.applyStyle()
    }
  }

  deinit {
    if let sceneObserver { NotificationCenter.default.removeObserver(sceneObserver) }
  }

  static func style(_ name: String?) -> UIUserInterfaceStyle {
    switch name {
    case "light": return .light
    case "dark": return .dark
    default: return .unspecified
    }
  }

  /// The in-app appearance, for everything iOS draws in the app's window.
  private func applyStyle() {
    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
      for window in scene.windows where window.rootViewController is FlutterViewController {
        if window.overrideUserInterfaceStyle != style {
          window.overrideUserInterfaceStyle = style
        }
      }
    }
  }
}
