import Flutter
import UIKit

/// The native side of lib/ui/native/ (plan and decisions: docs/NATIVE-UI.md).
/// Made again for every engine: iOS can drop a suspended app's scene and
/// connect a new one (see AppDelegate).
final class NativeUIBridge {
  static let menuButtonType = "ca.papemosque.app/menu_button"
  static let tabBarType = "ca.papemosque.app/tab_bar"
  static let controlType = "ca.papemosque.app/control"

  /// `green` in lib/theme/app_tokens.dart, light and dark.
  static let green = UIColor { traits in
    traits.userInterfaceStyle == .dark
      ? UIColor(red: 78 / 255, green: 207 / 255, blue: 160 / 255, alpha: 1)
      : UIColor(red: 14 / 255, green: 117 / 255, blue: 80 / 255, alpha: 1)
  }

  private let channel: FlutterMethodChannel
  private var style: UIUserInterfaceStyle = .unspecified
  private var sceneObserver: NSObjectProtocol?
  private weak var sheet: SheetController?

  init(registrar: FlutterApplicationRegistrar) {
    let messenger = registrar.messenger()
    channel = FlutterMethodChannel(name: "ca.papemosque.app/native_ui", binaryMessenger: messenger)
    registrar.register(MenuButtonFactory(messenger: messenger), withId: NativeUIBridge.menuButtonType)
    registrar.register(TabBarFactory(messenger: messenger), withId: NativeUIBridge.tabBarType)
    registrar.register(ControlFactory(messenger: messenger), withId: NativeUIBridge.controlType)

    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "setAppearance":
        self?.style = NativeUIBridge.style(call.arguments as? String)
        self?.applyStyle()
        result(nil)
      case "showSheet":
        guard let spec = SheetSpec(call.arguments) else {
          result(FlutterError(code: "bad_args", message: nil, details: nil))
          return
        }
        self?.showSheet(spec, result: result)
      case "updateSheet":
        if let spec = SheetSpec(call.arguments) {
          MainActor.assumeIsolated { self?.sheet?.update(spec) }
        }
        result(nil)
      case "closeSheet":
        MainActor.assumeIsolated {
          self?.sheet?.presentingViewController?.dismiss(animated: true)
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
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

  /// Answers when the sheet has closed. An error means it never came up, and
  /// Flutter opens its own sheet.
  private func showSheet(_ spec: SheetSpec, result: @escaping FlutterResult) {
    let channel = self.channel
    MainActor.assumeIsolated {
      guard let top = NativeUIBridge.topController(), !(top is SheetController) else {
        result(FlutterError(code: "cannot_present", message: nil, details: nil))
        return
      }
      let sheet = SheetController.make(spec, reply: SheetReply { result(nil) }) { id, value in
        channel.invokeMethod("sheetEvent", arguments: ["id": id, "value": value ?? NSNull()])
      }
      self.sheet = sheet
      top.present(sheet, animated: true)
    }
  }

  /// What is in front in the app's window: Flutter, or what iOS shows over it.
  private static func topController() -> UIViewController? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
    var top = windows.first { $0.rootViewController is FlutterViewController }?.rootViewController
    while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
    return top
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
