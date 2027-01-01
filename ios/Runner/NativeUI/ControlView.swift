import Flutter
import UIKit

/// One UIKit control inside Flutter: a switch, a segmented control or a round
/// button (lib/ui/native/native_control.dart). The view is `margin` larger
/// than the control on every side, because Flutter cuts a platform view at its
/// edge and the glass grows when touched.
final class ControlHost: UIView {
  let control: UIControl
  var onEvent: ((Any?) -> Void)?
  private var margin: CGFloat = 0

  init(kind: String) {
    switch kind {
    case "switch": control = UISwitch()
    case "segmented": control = UISegmentedControl()
    default: control = UIButton(configuration: ControlHost.round())
    }
    super.init(frame: .zero)
    addSubview(control)
    control.addAction(
      UIAction { [weak self] _ in
        guard let self else { return }
        self.onEvent?(self.value)
      },
      for: control is UIButton ? .touchUpInside : .valueChanged
    )
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("not in a storyboard") }

  /// What Flutter hears: a switch's Bool, a segment's place, nil for a button.
  var value: Any? {
    if let toggle = control as? UISwitch { return toggle.isOn }
    if let segmented = control as? UISegmentedControl { return segmented.selectedSegmentIndex }
    return nil
  }

  func apply(_ args: [String: Any]) {
    margin = CGFloat((args["margin"] as? NSNumber)?.doubleValue ?? 0)
    let enabled = args["enabled"] as? Bool ?? true
    control.isEnabled = enabled
    // A switch that can't move leaves the touch to its row.
    isUserInteractionEnabled = enabled

    if let toggle = control as? UISwitch {
      toggle.onTintColor = NativeUIBridge.green
      toggle.setOn(args["on"] as? Bool ?? false, animated: window != nil)
    } else if let segmented = control as? UISegmentedControl {
      let labels = args["labels"] as? [String] ?? []
      if labels.count != segmented.numberOfSegments {
        segmented.removeAllSegments()
        for (index, label) in labels.enumerated() {
          segmented.insertSegment(withTitle: label, at: index, animated: false)
        }
      }
      for (index, label) in labels.enumerated() where segmented.titleForSegment(at: index) != label {
        segmented.setTitle(label, forSegmentAt: index)
      }
      let index = args["index"] as? Int ?? 0
      if labels.indices.contains(index), segmented.selectedSegmentIndex != index {
        segmented.selectedSegmentIndex = index
      }
    } else if let button = control as? UIButton {
      button.configuration?.image = UIImage(
        systemName: args["symbol"] as? String ?? "",
        withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
      )
    }
    setNeedsLayout()
  }

  /// iOS 26's own glass button; before it, iOS's blur material.
  private static func round() -> UIButton.Configuration {
    var config: UIButton.Configuration
    if #available(iOS 26.0, *) {
      config = .glass()
    } else {
      config = .plain()
      config.background.visualEffect = UIBlurEffect(style: .systemMaterial)
    }
    config.baseForegroundColor = .label
    config.cornerStyle = .capsule
    config.contentInsets = .zero
    return config
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let box = bounds.insetBy(dx: margin, dy: margin)
    guard box.width > 0, box.height > 0 else { return }
    guard control is UISwitch else {
      control.frame = box
      return
    }
    // iOS decides a switch's size, and it differs between versions.
    let size = control.sizeThatFits(box.size)
    control.frame = CGRect(
      x: box.maxX - size.width,
      y: box.midY - size.height / 2,
      width: size.width,
      height: size.height
    )
  }
}

/// The control with its own channel: Dart sends `update`, this sends `event`.
final class ControlView: NSObject, FlutterPlatformView {
  private let host: ControlHost
  private let channel: FlutterMethodChannel

  init(viewId: Int64, args: Any?, messenger: FlutterBinaryMessenger) {
    let args = args as? [String: Any] ?? [:]
    let kind = args["kind"] as? String ?? ""
    let host = MainActor.assumeIsolated { ControlHost(kind: kind) }
    let channel = FlutterMethodChannel(
      name: "\(NativeUIBridge.controlType)/\(viewId)",
      binaryMessenger: messenger
    )
    self.host = host
    self.channel = channel
    super.init()
    MainActor.assumeIsolated {
      host.onEvent = { channel.invokeMethod("event", arguments: $0) }
      host.apply(args)
    }
    channel.setMethodCallHandler { [weak host] call, result in
      guard call.method == "update" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let args = call.arguments as? [String: Any] ?? [:]
      MainActor.assumeIsolated { host?.apply(args) }
      result(nil)
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  func view() -> UIView { host }
}

final class ControlFactory: NSObject, FlutterPlatformViewFactory {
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
    ControlView(viewId: viewId, args: args, messenger: messenger)
  }
}
