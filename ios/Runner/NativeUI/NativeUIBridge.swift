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
      switch call.method {
      case "setAppearance":
        self?.style = NativeUIBridge.style(call.arguments as? String)
        self?.applyStyle()
        result(nil)
      case "showListSheet":
        guard let content = ListSheetContent(call.arguments) else {
          result(FlutterError(code: "bad_args", message: nil, details: nil))
          return
        }
        NativeUIBridge.showSheet(content, result: result)
      case "dismissSheet":
        MainActor.assumeIsolated {
          (NativeUIBridge.topController() as? SheetController)?.dismiss(animated: true)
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
  private static func showSheet(_ content: ListSheetContent, result: @escaping FlutterResult) {
    MainActor.assumeIsolated {
      guard let top = topController() else {
        result(FlutterError(code: "no_window", message: nil, details: nil))
        return
      }
      // One sheet at a time.
      if top is SheetController {
        result(nil)
        return
      }
      top.present(SheetController.make(content, reply: SheetReply { result($0) }), animated: true)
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
