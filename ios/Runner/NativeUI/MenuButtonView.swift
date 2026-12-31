import Flutter
import UIKit

/// The button over a settings row: the row's current value and the pop-up
/// chevrons at its trailing edge, the whole row as the touch area. UIKit opens
/// the menu.
final class MenuButton: UIButton {
  /// Same as the rows' padding in lib/ui/components/app_row.dart.
  private static let sideInset: CGFloat = 18

  func apply(_ args: [String: Any], onSelect: @escaping (String) -> Void) {
    // Already scaled for the member's text size by Flutter.
    let size = CGFloat((args["fontSize"] as? NSNumber)?.doubleValue ?? 15)

    var attributes = AttributeContainer()
    attributes.font = UIFont.systemFont(ofSize: size)

    var config = UIButton.Configuration.plain()
    config.attributedTitle = AttributedString(args["value"] as? String ?? "", attributes: attributes)
    config.titleLineBreakMode = .byTruncatingTail
    config.image = UIImage(
      systemName: "chevron.up.chevron.down",
      withConfiguration: UIImage.SymbolConfiguration(pointSize: size * 0.8, weight: .medium)
    )
    config.imagePlacement = .trailing
    config.imagePadding = 5
    config.baseForegroundColor = .secondaryLabel
    config.contentInsets = NSDirectionalEdgeInsets(
      top: 0, leading: MenuButton.sideInset, bottom: 0, trailing: MenuButton.sideInset
    )
    configuration = config
    contentHorizontalAlignment = .trailing

    menu = MenuBuilder.menu(MenuBuilder.sections(args["sections"]), onSelect: onSelect)
    showsMenuAsPrimaryAction = true
  }

  /// The button is as wide as the row: attach the menu to the value, not to
  /// the row's middle.
  override func menuAttachmentPoint(for configuration: UIContextMenuConfiguration) -> CGPoint {
    let point = super.menuAttachmentPoint(for: configuration)
    return CGPoint(x: bounds.maxX - MenuButton.sideInset, y: point.y)
  }
}

/// One menu button inside Flutter, with its own channel: Dart sends `update`,
/// this sends `select` with the chosen item's id. Flutter makes platform views
/// and calls channel handlers on the main thread, but its protocols don't say so.
final class MenuButtonView: NSObject, FlutterPlatformView {
  private let button: MenuButton
  private let channel: FlutterMethodChannel

  init(viewId: Int64, args: Any?, messenger: FlutterBinaryMessenger) {
    button = MainActor.assumeIsolated { MenuButton(frame: .zero) }
    channel = FlutterMethodChannel(
      name: "\(NativeUIBridge.menuButtonType)/\(viewId)",
      binaryMessenger: messenger
    )
    super.init()
    apply(args)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.apply(call.arguments)
      result(nil)
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  func view() -> UIView { button }

  private func apply(_ args: Any?) {
    let args = args as? [String: Any] ?? [:]
    MainActor.assumeIsolated {
      button.apply(args) { [weak self] id in
        self?.channel.invokeMethod("select", arguments: id)
      }
    }
  }
}

final class MenuButtonFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    MenuButtonView(viewId: viewId, args: args, messenger: messenger)
  }
}
