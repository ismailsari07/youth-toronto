import XCTest

@testable import Runner

/// The native sheet, presented over Flutter in the running app. How it drags
/// and feels is checked on a phone.
@MainActor
final class NativeSheetTests: XCTestCase {
  private static func row(_ kind: String, _ id: String, _ title: String, _ more: [String: Any] = [:]) -> [String: Any] {
    more.merging(["kind": kind, "id": id, "title": title]) { value, _ in value }
  }

  /// The app's own sheets, in the shape Flutter sends them.
  private let samples: [(name: String, spec: [String: Any])] = [
    ("donate", [
      "title": "Bağış yap",
      "sections": [
        ["rows": [
          row("link", "zekat", "Zekât", ["icon": "heart"]),
          row("link", "sadaka", "Sadaka", ["icon": "heart"]),
        ]],
        ["footer": "Web sitemiz Safari'de açılır", "rows": [
          row("link", "*", "Tüm bağış seçenekleri", ["icon": "globe"]),
        ]],
      ],
    ]),
    ("push", [
      "title": "", "icon": "bell.badge",
      "heading": "Bildirimleri açalım mı?",
      "message": "Yeni etkinlikleri ve duyuruları kaçırmayın.",
      "actions": [
        ["id": "allow", "title": "Bildirimleri aç", "style": "primary"],
        ["id": "later", "title": "Şimdi değil", "style": "secondary"],
      ],
    ]),
    ("withdraw", [
      "title": "", "icon": "trash", "danger": true,
      "heading": "Başvurunuz geri çekilsin mi?",
      "message": "Yüklediğiniz belgeler ve başvurunuz silinir. Bu geri alınamaz.",
      "error": "Geri çekilemedi. Lütfen tekrar deneyin.",
      "actions": [
        ["id": "withdraw", "title": "Geri çek", "style": "destructive"],
        ["id": "keep", "title": "Vazgeç", "style": "secondary"],
      ],
    ]),
    ("name", [
      "title": "İsim ekle",
      "sections": [["header": "Ad soyad", "footer": "Adınız yalnızca cami yönetimine görünür.", "rows": [
        row("field", "name", "Adınız"),
      ]]],
      "actions": [["id": "submit", "title": "Kaydediliyor", "enabled": false, "busy": true]],
    ]),
    ("birth", [
      "title": "Doğum tarihi",
      "date": ["value": "1990-03-31", "first": "1920-01-01", "last": "2027-01-01", "wheels": true, "locale": "tr"],
      "actions": [["id": "done", "title": "Bitti"]],
    ]),
    ("date", [
      "title": "Uygun olduğunuz gün",
      "date": ["value": "2027-05-15", "first": "1900-01-01", "last": "2100-12-31", "wheels": false, "locale": "tr"],
      "actions": [["id": "done", "title": "Bitti"]],
    ]),
    ("about", [
      "title": "Uygulama hakkında",
      "sections": [["footer": "Bu kod yalnızca test bildirimi içindir.", "rows": [
        row("info", "version", "Sürüm", ["icon": "info.circle", "value": "1.5.0"]),
        row("info", "copy", "Cihaz kodu", ["icon": "iphone", "detail": "ABCD-1234", "action": "Kopyala"]),
        row("info", "refresh", "Son arka plan yenileme", ["icon": "clock", "detail": "1 Ocak Cuma, 05:43"]),
      ]]],
    ]),
    ("reminders", [
      "title": "Namaz bildirimleri", "tall": true,
      "sections": [
        ["rows": [row("toggle", "enabled", "Namaz bildirimleri", ["icon": "bell", "on": true])]],
        ["rows": [
          row("text", "denied", "Bildirimler iOS Ayarları'nda kapalı."),
          row("button", "settings", "Ayarları aç"),
        ]],
        ["header": "Vakitler", "rows": [
          row("toggle", "Fajr", "İmsak", ["icon": "moon.stars", "on": true]),
          row("toggle", "Dhuhr", "Öğle", ["icon": "sun.max", "on": false]),
          row("toggle", "Asr", "İkindi", ["icon": "sun.min", "on": true]),
          row("toggle", "Maghrib", "Akşam", ["icon": "sunset", "on": true]),
          row("toggle", "Isha", "Yatsı", ["icon": "moon", "on": true]),
        ]],
        ["header": "Bildirim sesi", "rows": [
          row("choice", "athan", "Ezan", ["on": true, "playing": true, "playLabel": "Durdur"]),
          row("choice", "standard", "Standart", ["on": false, "playing": false, "playLabel": "Çal"]),
          row("choice", "silent", "Sessiz", ["on": false]),
        ]],
      ],
    ]),
  ]

  private func spec(_ name: String) throws -> SheetSpec {
    try XCTUnwrap(SheetSpec(samples.first { $0.name == name }?.spec))
  }

  func testReadsWhatFlutterSends() throws {
    let donate = try spec("donate")
    XCTAssertEqual(donate.sections.map { $0.rows.map(\.id) }, [["zekat", "sadaka"], ["*"]])
    XCTAssertTrue(donate.dismissible)
    let reminders = try spec("reminders")
    XCTAssertTrue(reminders.tall)
    XCTAssertEqual(reminders.sections[3].rows.map(\.playing), [true, false, nil])
    XCTAssertEqual(try spec("withdraw").actions.map(\.style), ["destructive", "secondary"])
    XCTAssertNil(SheetSpec(nil))
    // A kind this build doesn't know is left out.
    let unknown = SheetSpec(["title": "", "sections": [["rows": [NativeSheetTests.row("new", "a", "A")]]]])
    XCTAssertEqual(unknown?.sections.first?.rows.count, 0)
  }

  /// Flutter sends null for what a sheet doesn't have.
  func testNullsAreAbsent() throws {
    let value: [String: Any] = ["title": "T", "icon": NSNull(), "error": NSNull(), "sections": [
      ["header": NSNull(), "rows": [NativeSheetTests.row("info", "v", "V", ["value": NSNull()])]],
    ]]
    let spec = try XCTUnwrap(SheetSpec(value))
    XCTAssertNil(spec.icon)
    XCTAssertNil(spec.error)
    XCTAssertEqual(spec.sections.first?.rows.count, 1)
    XCTAssertNil(spec.sections.first?.rows.first?.value)
  }

  func testReplyAnswersOnce() {
    var answers = 0
    var reply: SheetReply? = SheetReply { answers += 1 }
    reply?()
    reply?()
    reply = nil
    XCTAssertEqual(answers, 1)
  }

  func testReplyDroppedStillAnswers() {
    var answers = 0
    var reply: SheetReply? = SheetReply { answers += 1 }
    XCTAssertNotNil(reply)
    reply = nil
    XCTAssertEqual(answers, 1)
  }

  func testASwitchMovesAndTellsFlutter() throws {
    var sent: [(String, Bool?)] = []
    let model = SheetModel(spec: try spec("reminders")) { sent.append(($0, $1 as? Bool)) }
    model.toggle("Dhuhr", true)
    XCTAssertEqual(model.spec.sections[2].rows[1].on, true)
    XCTAssertEqual(sent.first?.0, "Dhuhr")
    XCTAssertEqual(sent.first?.1, true)
  }

  func testClosingAnswersOnceItIsGone() async throws {
    let (sheet, root, gone) = try await present(try spec("donate"))
    sheet.dismiss(animated: true)
    await fulfillment(of: [gone], timeout: 10)
    XCTAssertFalse(root.presentedViewController is SheetController)
  }

  func testAnUpdateCanLockTheSheet() async throws {
    let (sheet, _, gone) = try await present(try spec("withdraw"))
    XCTAssertFalse(sheet.isModalInPresentation)
    var busy = try XCTUnwrap(samples.first { $0.name == "withdraw" }?.spec)
    busy["dismissible"] = false
    sheet.update(try XCTUnwrap(SheetSpec(busy)))
    XCTAssertTrue(sheet.isModalInPresentation)
    XCTAssertEqual(sheet.viewControllers.first?.navigationItem.rightBarButtonItem?.isEnabled, false)
    sheet.dismiss(animated: false)
    await fulfillment(of: [gone], timeout: 10)
  }

  func testPictures() async throws {
    // Donate pulled up to full height, too.
    var tall = samples[0]
    tall.name = "donate-full"
    tall.spec["tall"] = true
    for sample in samples + [tall] {
      let (sheet, root, gone) = try await present(try XCTUnwrap(SheetSpec(sample.spec)))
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
        try XCTUnwrap(image.pngData()).write(to: folder.appendingPathComponent("\(sample.name)-\(name).png"))
      }
      window.overrideUserInterfaceStyle = before
      sheet.dismiss(animated: false)
      await fulfillment(of: [gone], timeout: 10)
    }
  }

  private func present(_ spec: SheetSpec) async throws -> (SheetController, UIViewController, XCTestExpectation) {
    var root: UIViewController?
    for _ in 0..<50 where root == nil {
      root = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap { $0.windows }
        .first { $0.rootViewController != nil }?.rootViewController
      if root == nil { try await Task.sleep(nanoseconds: 200_000_000) }
    }
    let over = try XCTUnwrap(root)
    let gone = XCTestExpectation(description: "Flutter heard the sheet is gone")
    let sheet = SheetController.make(spec, reply: SheetReply { gone.fulfill() }) { _, _ in }
    let shown = XCTestExpectation(description: "the sheet is up")
    over.present(sheet, animated: false) { shown.fulfill() }
    await fulfillment(of: [shown], timeout: 10)
    return (sheet, over, gone)
  }
}
