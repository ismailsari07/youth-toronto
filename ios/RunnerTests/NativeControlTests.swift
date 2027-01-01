import XCTest

@testable import Runner

/// The small controls on their own. Pictures of them in the app's pages come
/// from NativeTabBarTests.testInTheApp.
@MainActor
final class NativeControlTests: XCTestCase {
  func testSwitch() throws {
    let host = ControlHost(kind: "switch")
    host.frame = CGRect(x: 0, y: 0, width: 87, height: 68)
    host.apply(["on": true, "enabled": true, "margin": 12.0])
    host.layoutIfNeeded()
    let toggle = try XCTUnwrap(host.control as? UISwitch)
    XCTAssertTrue(toggle.isOn)
    // Fits the box Flutter keeps for it (63 x 44), at its trailing edge.
    XCTAssertLessThanOrEqual(toggle.frame.width, 63.5)
    XCTAssertEqual(toggle.frame.maxX, 75, accuracy: 0.5)

    var heard: [Bool?] = []
    host.onEvent = { heard.append($0 as? Bool) }
    toggle.isOn = false
    toggle.sendActions(for: .valueChanged)
    XCTAssertEqual(heard, [false])

    host.apply(["on": false, "enabled": false, "margin": 12.0])
    XCTAssertFalse(toggle.isEnabled)
    XCTAssertFalse(host.isUserInteractionEnabled)
  }

  func testSegments() throws {
    let host = ControlHost(kind: "segmented")
    host.apply(["labels": ["Etkinlikler", "Duyurular"], "index": 1])
    let segmented = try XCTUnwrap(host.control as? UISegmentedControl)
    XCTAssertEqual(segmented.numberOfSegments, 2)
    XCTAssertEqual(segmented.selectedSegmentIndex, 1)

    var heard: [Int?] = []
    host.onEvent = { heard.append($0 as? Int) }
    segmented.selectedSegmentIndex = 0
    segmented.sendActions(for: .valueChanged)
    XCTAssertEqual(heard, [0])

    // News got published, in another language.
    host.apply(["labels": ["Events", "Announcements", "News"], "index": 2])
    XCTAssertEqual((0..<3).map { segmented.titleForSegment(at: $0) }, ["Events", "Announcements", "News"])
    XCTAssertEqual(segmented.selectedSegmentIndex, 2)
  }

  func testRoundButton() throws {
    let host = ControlHost(kind: "button")
    for symbol in ["chevron.backward", "square.and.arrow.up"] {
      host.apply(["symbol": symbol])
      XCTAssertNotNil((host.control as? UIButton)?.configuration?.image)
    }
    var taps = 0
    host.onEvent = { XCTAssertNil($0); taps += 1 }
    host.control.sendActions(for: .touchUpInside)
    XCTAssertEqual(taps, 1)
  }

  func testDaysDontMove() throws {
    let map: [String: Any] = ["value": "1990-03-31", "first": "1920-01-01", "last": "2027-01-01", "wheels": true, "locale": "tr"]
    let date = try XCTUnwrap(SheetSpec.DateField(map))
    XCTAssertEqual(SheetSpec.DateField.text(date.value), "1990-03-31")
    XCTAssertEqual(SheetSpec.DateField.text(date.range.lowerBound), "1920-01-01")
    XCTAssertNil(SheetSpec.DateField(["value": "x", "first": "1920-01-01", "last": "2027-01-01"]))
    XCTAssertNil(SheetSpec.DateField(nil))
  }
}
