import XCTest

@testable import Runner

/// The native list sheet, presented over Flutter in the running app. How it
/// drags and feels is checked on a phone.
@MainActor
final class NativeSheetTests: XCTestCase {
  private let args: [String: Any] = [
    "title": "Bağış yap",
    "note": "Web sitemiz Safari'de açılır",
    "sections": [
      [
        ["id": "zekat", "title": "Zekât", "icon": "heart"],
        ["id": "sadaka", "title": "Sadaka", "icon": "heart"],
        ["title": "no id: left out"],
      ],
      [["id": "*", "title": "Tüm bağış seçenekleri", "icon": "globe"]],
    ],
  ]

  func testReadsWhatFlutterSends() throws {
    let content = try XCTUnwrap(ListSheetContent(args))
    XCTAssertEqual(content.title, "Bağış yap")
    XCTAssertEqual(content.sections.map { $0.map(\.id) }, [["zekat", "sadaka"], ["*"]])
    XCTAssertNil(ListSheetContent(nil))
    XCTAssertNil(ListSheetContent(["title": "no sections"]))
  }

  func testReplyAnswersOnce() {
    var answers: [String?] = []
    var reply: SheetReply? = SheetReply { answers.append($0) }
    reply?("zekat")
    reply?("sadaka")
    reply = nil
    XCTAssertEqual(answers, ["zekat"])
  }

  func testReplyDroppedUnansweredSaysNil() {
    var answers: [String?] = []
    var reply: SheetReply? = SheetReply { answers.append($0) }
    XCTAssertNotNil(reply)
    reply = nil
    XCTAssertEqual(answers, [nil])
  }

  func testAChoiceIsAnsweredAfterTheSheetIsGone() async throws {
    let (sheet, root, answer) = try await present()
    sheet.choose("sadaka")
    sheet.choose("zekat")
    await fulfillment(of: [answer.done], timeout: 10)
    XCTAssertEqual(answer.ids, ["sadaka"])
    XCTAssertFalse(root.presentedViewController is SheetController)
  }

  func testClosingWithoutAChoiceAnswersNil() async throws {
    let (sheet, _, answer) = try await present()
    sheet.dismiss(animated: true)
    await fulfillment(of: [answer.done], timeout: 10)
    XCTAssertEqual(answer.ids, [nil])
  }

  func testPictures() async throws {
    let (sheet, root, answer) = try await present()
    let window = try XCTUnwrap(root.view.window)
    let before = window.overrideUserInterfaceStyle
    for (name, style) in [("light", UIUserInterfaceStyle.light), ("dark", .dark)] {
      window.overrideUserInterfaceStyle = style
      try await Task.sleep(nanoseconds: 1_000_000_000)
      let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
      }
      // A simulator can write to the Mac's disk; siri-check collects these.
      let folder = URL(fileURLWithPath: "/tmp/native-ui")
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      try XCTUnwrap(image.pngData()).write(to: folder.appendingPathComponent("donate-\(name).png"))
    }
    window.overrideUserInterfaceStyle = before
    sheet.dismiss(animated: false)
    await fulfillment(of: [answer.done], timeout: 10)
  }

  private final class Answer {
    var ids: [String?] = []
    let done = XCTestExpectation(description: "the sheet answered")
  }

  private func present() async throws -> (SheetController, UIViewController, Answer) {
    var root: UIViewController?
    for _ in 0..<50 where root == nil {
      root = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap { $0.windows }
        .first { $0.rootViewController != nil }?.rootViewController
      if root == nil { try await Task.sleep(nanoseconds: 200_000_000) }
    }
    let over = try XCTUnwrap(root)
    let answer = Answer()
    let content = try XCTUnwrap(ListSheetContent(args))
    let sheet = SheetController.make(content, reply: SheetReply {
      answer.ids.append($0)
      answer.done.fulfill()
    })
    let shown = XCTestExpectation(description: "the sheet is up")
    over.present(sheet, animated: false) { shown.fulfill() }
    await fulfillment(of: [shown], timeout: 10)
    return (sheet, over, answer)
  }
}
