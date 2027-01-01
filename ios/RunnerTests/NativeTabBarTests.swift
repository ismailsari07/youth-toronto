import Flutter
import XCTest

@testable import Runner

/// The tab bar on its own, and the one the running app shows. How it feels is
/// checked on a phone.
@MainActor
final class NativeTabBarTests: XCTestCase {
  private func args(_ index: Int, community: Bool = true, badge: Bool = false) -> [String: Any] {
    var tabs: [[String: Any]] = [["icon": "TabMosque", "label": "Namaz", "badge": false]]
    if community { tabs.append(["icon": "calendar", "label": "Topluluk", "badge": badge]) }
    tabs.append(["icon": "person", "label": "Profil", "badge": false])
    return ["tabs": tabs, "index": index]
  }

  func testShowsWhatFlutterSends() throws {
    let host = TabBarHost(frame: .zero)
    host.apply(args(0))
    let before = try XCTUnwrap(host.bar.items)
    XCTAssertEqual(before.map(\.title), ["Namaz", "Topluluk", "Profil"])
    XCTAssertTrue(before.allSatisfy { $0.image != nil })
    XCTAssertEqual(host.bar.selectedItem?.tag, 0)

    // A change of selection, language or badge keeps the same items.
    host.apply(args(1, badge: true))
    XCTAssertTrue(host.bar.items?.first === before.first)
    XCTAssertEqual(host.bar.selectedItem?.tag, 1)
    XCTAssertEqual(host.bar.items?.map(\.badgeValue), [nil, "", nil])

    host.apply(args(1, community: false))
    XCTAssertEqual(host.bar.items?.map(\.title), ["Namaz", "Profil"])
    XCTAssertEqual(host.bar.selectedItem?.title, "Profil")
  }

  func testReportsEveryTap() throws {
    let host = TabBarHost(frame: .zero)
    host.apply(args(0))
    var taps: [Int] = []
    host.onSelect = { taps.append($0) }
    let items = try XCTUnwrap(host.bar.items)
    host.tabBar(host.bar, didSelect: items[2])
    host.tabBar(host.bar, didSelect: items[2])
    XCTAssertEqual(taps, [2, 2])
  }

  /// The real one: a tap goes to Flutter, which opens the tab. Saves pictures.
  func testInTheApp() async throws {
    var found: TabBarHost?
    for _ in 0..<90 where found == nil {
      found = windows().lazy.compactMap { self.host(in: $0) }.first
      if found == nil { try await Task.sleep(nanoseconds: 1_000_000_000) }
    }
    if found == nil, let window = windows().first { try save(window, "tab-missing") }
    let host = try XCTUnwrap(found, "the app shows no tab bar")
    let window = try XCTUnwrap(host.window)
    try await Task.sleep(nanoseconds: 3_000_000_000)
    print("tab bar: host \(host.frame) bar \(host.bar.frame) in window \(host.bar.convert(host.bar.bounds, to: window))",
          "safe area \(window.safeAreaInsets) fits \(host.bar.sizeThatFits(CGSize(width: window.bounds.width, height: 0)))")
    XCTAssertEqual(host.bar.convert(host.bar.bounds, to: window).maxY, window.bounds.maxY, accuracy: 1)
    // Flutter gave it the height it asked for, and the room above.
    XCTAssertEqual(host.bounds.height, host.bar.frame.height + 24, accuracy: 1)

    let before = window.overrideUserInterfaceStyle
    for item in try XCTUnwrap(host.bar.items) {
      host.bar.selectedItem = item
      host.tabBar(host.bar, didSelect: item)
      closeSheets(window)
      for (name, style) in [("light", UIUserInterfaceStyle.light), ("dark", .dark)] {
        window.overrideUserInterfaceStyle = style
        try await Task.sleep(nanoseconds: 1_500_000_000)
        try save(window, "tab\(item.tag)-\(name)")
      }
      // Flutter agreed: otherwise it would have put the bar back.
      XCTAssertEqual(host.bar.selectedItem?.tag, item.tag)
    }
    // Pushed pages, with the back button and the switches on them.
    let flutter = try XCTUnwrap(window.rootViewController as? FlutterViewController)
    for (page, route) in [("monthly", "/prayer/monthly"), ("settings", "/profile/settings"), ("signup", "/profile/sign-up")] {
      flutter.engine.navigationChannel.invokeMethod("pushRouteInformation", arguments: ["location": route])
      closeSheets(window)
      for (name, style) in [("light", UIUserInterfaceStyle.light), ("dark", .dark)] {
        window.overrideUserInterfaceStyle = style
        try await Task.sleep(nanoseconds: 2_000_000_000)
        try save(window, "page-\(page)-\(name)")
      }
    }
    flutter.engine.navigationChannel.invokeMethod("pushRouteInformation", arguments: ["location": "/prayer"])
    window.overrideUserInterfaceStyle = before
  }

  /// The app may ask about notifications meanwhile.
  private func closeSheets(_ window: UIWindow) {
    window.rootViewController?.presentedViewController?.dismiss(animated: false)
  }

  private func save(_ window: UIWindow, _ name: String) throws {
    let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
      window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
    }
    let folder = URL(fileURLWithPath: "/tmp/native-ui")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try XCTUnwrap(image.pngData()).write(to: folder.appendingPathComponent("\(name).png"))
  }

  private func windows() -> [UIWindow] {
    UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
  }

  private func host(in view: UIView) -> TabBarHost? {
    if let host = view as? TabBarHost { return host }
    return view.subviews.lazy.compactMap { self.host(in: $0) }.first
  }
}
