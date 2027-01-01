import Flutter
import UIKit

/// UIKit's tab bar at the foot of Flutter's view, which is a little taller
/// than the bar so its glass isn't cut off at the top. Flutter keeps the
/// selection; the bar reports taps, also on the tab that is open.
final class TabBarHost: UIView, UITabBarDelegate {
  let bar = UITabBar()
  var onSelect: ((Int) -> Void)?
  var onHeight: ((CGFloat) -> Void)?
  private var reported: CGFloat = 0
  private var names: [String] = []

  override init(frame: CGRect) {
    super.init(frame: frame)
    bar.delegate = self
    bar.tintColor = NativeUIBridge.green
    if #unavailable(iOS 26.0) {
      // Alone, the bar can't tell what scrolls under it and would stay clear.
      let look = UITabBarAppearance()
      look.configureWithDefaultBackground()
      bar.standardAppearance = look
      bar.scrollEdgeAppearance = look
    }
    addSubview(bar)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("not in a storyboard") }

  /// `tabs`: icon (one of ours, or an SF Symbol), label, badge. `index`.
  func apply(_ args: [String: Any]) {
    let tabs = args["tabs"] as? [[String: Any]] ?? []
    let names = tabs.map { $0["icon"] as? String ?? "" }
    if names != self.names {
      let first = self.names.isEmpty
      self.names = names
      let items = names.enumerated().map { index, name in
        UITabBarItem(title: nil, image: TabBarHost.image(name), tag: index)
      }
      bar.setItems(items, animated: !first)
    }
    for (item, tab) in zip(bar.items ?? [], tabs) {
      let title = tab["label"] as? String
      if item.title != title { item.title = title }
      // Empty text: iOS's plain dot.
      let badge = tab["badge"] as? Bool == true ? "" : nil
      if item.badgeValue != badge { item.badgeValue = badge }
    }
    let index = args["index"] as? Int ?? 0
    if let items = bar.items, items.indices.contains(index), bar.selectedItem !== items[index] {
      bar.selectedItem = items[index]
    }
  }

  static func image(_ name: String) -> UIImage? {
    UIImage(named: name) ?? UIImage(systemName: name)
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    onSelect?(item.tag)
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard let window, bounds.width > 0 else { return }
    // As in a UITabBarController: the bar's own height and the home indicator.
    let fitted = bar.sizeThatFits(CGSize(width: bounds.width, height: 0)).height
    let height = max(fitted, 49 + window.safeAreaInsets.bottom).rounded(.up)
    bar.frame = CGRect(x: 0, y: bounds.height - height, width: bounds.width, height: height)
    if height != reported {
      reported = height
      onHeight?(height)
    }
  }

  override func safeAreaInsetsDidChange() {
    super.safeAreaInsetsDidChange()
    setNeedsLayout()
  }
}

/// The tab bar inside Flutter, with its own channel: Dart sends `update`, this
/// sends `select` with a tab's place and `height` in points.
final class TabBarView: NSObject, FlutterPlatformView {
  private let host: TabBarHost
  private let channel: FlutterMethodChannel

  init(viewId: Int64, args: Any?, messenger: FlutterBinaryMessenger) {
    host = MainActor.assumeIsolated { TabBarHost(frame: .zero) }
    let channel = FlutterMethodChannel(
      name: "\(NativeUIBridge.tabBarType)/\(viewId)",
      binaryMessenger: messenger
    )
    self.channel = channel
    super.init()
    let host = self.host
    MainActor.assumeIsolated {
      host.onSelect = { channel.invokeMethod("select", arguments: $0) }
      host.onHeight = { channel.invokeMethod("height", arguments: Double($0)) }
      host.apply(args as? [String: Any] ?? [:])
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

final class TabBarFactory: NSObject, FlutterPlatformViewFactory {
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
    TabBarView(viewId: viewId, args: args, messenger: messenger)
  }
}
