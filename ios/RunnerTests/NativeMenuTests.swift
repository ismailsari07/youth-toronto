import XCTest

@testable import Runner

/// What the menu button makes of the values lib/ui/native/native_menu.dart
/// sends. Touches and the menu's look are checked on a phone.
@MainActor
final class NativeMenuTests: XCTestCase {
  private let sections: [[[String: Any]]] = [
    [["id": "system", "title": "Sistem", "subtitle": "Telefonu izler", "icon": "circle.lefthalf.filled", "selected": true]],
    [
      ["title": "Alt menü", "sections": [[["id": "a", "title": "A"], ["id": "b", "title": "B"]]]],
      ["id": "delete", "title": "Sil", "icon": "trash", "destructive": true],
      ["title": "no id: left out"],
    ],
  ]

  func testSectionsBecomeInlineGroups() throws {
    let menu = MenuBuilder.menu(sections) { _ in }
    XCTAssertEqual(menu.children.count, 2)

    let first = try XCTUnwrap(menu.children[0] as? UIMenu)
    XCTAssertTrue(first.options.contains(.displayInline))
    let system = try XCTUnwrap(first.children.first as? UIAction)
    XCTAssertEqual(system.title, "Sistem")
    if #available(iOS 16.0, *) {
      XCTAssertEqual(system.subtitle, "Telefonu izler")
    }
    XCTAssertEqual(system.state, .on)
    XCTAssertNotNil(system.image)

    let second = try XCTUnwrap(menu.children[1] as? UIMenu)
    XCTAssertEqual(second.children.count, 2)
    let submenu = try XCTUnwrap(second.children[0] as? UIMenu)
    XCTAssertFalse(submenu.options.contains(.displayInline))
    XCTAssertEqual(submenu.children.map(\.title), ["A", "B"])
    let delete = try XCTUnwrap(second.children[1] as? UIAction)
    XCTAssertTrue(delete.attributes.contains(.destructive))
    XCTAssertEqual(delete.state, .off)
  }

  func testOneSectionHasNoGroup() {
    let menu = MenuBuilder.menu([[["id": "a", "title": "A"]]]) { _ in }
    XCTAssertTrue(menu.children.first is UIAction)
  }

  func testMalformedArgumentsGiveAnEmptyMenu() {
    XCTAssertTrue(MenuBuilder.sections("nope").isEmpty)
    XCTAssertTrue(MenuBuilder.sections(nil).isEmpty)
  }

  func testButtonShowsTheValueAndOpensOnTap() throws {
    let button = MenuButton(frame: CGRect(x: 0, y: 0, width: 350, height: 64))
    button.apply(["value": "Koyu", "fontSize": 15.0, "sections": sections]) { _ in }
    let title = try XCTUnwrap(button.configuration?.attributedTitle)
    XCTAssertEqual(String(title.characters), "Koyu")
    XCTAssertTrue(button.showsMenuAsPrimaryAction)
    XCTAssertEqual(button.menu?.children.count, 2)
  }

  func testAppearanceNames() {
    XCTAssertEqual(NativeUIBridge.style("light"), .light)
    XCTAssertEqual(NativeUIBridge.style("dark"), .dark)
    XCTAssertEqual(NativeUIBridge.style("system"), .unspecified)
  }
}
