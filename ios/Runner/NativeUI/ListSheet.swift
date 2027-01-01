import SwiftUI
import UIKit

/// A list of choices to show in a sheet, as lib/ui/native/native_sheet.dart
/// sends it: translated texts, SF Symbol names, ids.
struct ListSheetContent {
  struct Row {
    let id: String
    let title: String
    let icon: String
  }

  let title: String
  /// Small text under the last section.
  let note: String
  let sections: [[Row]]

  init?(_ value: Any?) {
    guard let map = value as? [String: Any],
          let title = map["title"] as? String,
          let sections = map["sections"] as? [[[String: Any]]]
    else { return nil }
    self.title = title
    note = map["note"] as? String ?? ""
    self.sections = sections.map { section in
      section.compactMap { row in
        guard let id = row["id"] as? String, let title = row["title"] as? String else { return nil }
        return Row(id: id, title: title, icon: row["icon"] as? String ?? "circle")
      }
    }
  }
}

/// Answers Flutter exactly once: with the chosen id, or nil when the sheet
/// closed (or never came up) without a choice.
final class SheetReply {
  private var send: ((String?) -> Void)?

  init(_ send: @escaping (String?) -> Void) {
    self.send = send
  }

  func callAsFunction(_ id: String?) {
    let send = self.send
    self.send = nil
    send?(id)
  }

  deinit {
    send?(nil)
  }
}

/// The sheet itself. UIKit gives it its grabber, heights, drag to dismiss and,
/// on iOS 26, its glass.
final class SheetController: UINavigationController {
  private var reply: SheetReply?
  private var choice: String?

  static func make(_ content: ListSheetContent, reply: SheetReply) -> SheetController {
    let sheet = SheetController()
    sheet.reply = reply

    let list = UIHostingController(
      rootView: ListSheetView(content: content) { [weak sheet] id in sheet?.choose(id) }
    )
    list.title = content.title
    list.navigationItem.rightBarButtonItem = UIBarButtonItem(
      systemItem: .close,
      primaryAction: UIAction { [weak sheet] _ in sheet?.dismiss(animated: true) }
    )
    if #available(iOS 26.0, *) {
      // Lets the sheet's own glass through.
      list.view.backgroundColor = .clear
    }
    sheet.setViewControllers([list], animated: false)

    sheet.modalPresentationStyle = .pageSheet
    if let presentation = sheet.sheetPresentationController {
      presentation.detents = [.medium(), .large()]
      presentation.prefersGrabberVisible = true
    }
    return sheet
  }

  /// Flutter hears the choice once the sheet is gone, so Safari doesn't open
  /// over it.
  func choose(_ id: String) {
    guard choice == nil else { return }
    choice = id
    dismiss(animated: true)
  }

  /// Every way out ends here: a choice, the close button, a drag down.
  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    if isBeingDismissed {
      reply?(choice)
      reply = nil
    }
  }
}

struct ListSheetView: View {
  let content: ListSheetContent
  let onSelect: (String) -> Void

  /// `green` in lib/theme/app_tokens.dart, light and dark.
  private static let green = Color(UIColor { traits in
    traits.userInterfaceStyle == .dark
      ? UIColor(red: 78 / 255, green: 207 / 255, blue: 160 / 255, alpha: 1)
      : UIColor(red: 14 / 255, green: 117 / 255, blue: 80 / 255, alpha: 1)
  })

  var body: some View {
    if #available(iOS 26.0, *) {
      list.scrollContentBackground(.hidden)
    } else {
      list
    }
  }

  private var list: some View {
    List {
      ForEach(content.sections.indices, id: \.self) { index in
        Section {
          ForEach(content.sections[index], id: \.id) { row in
            button(row)
          }
        } footer: {
          if index == content.sections.count - 1 && !content.note.isEmpty {
            Text(content.note)
          }
        }
      }
    }
    .listStyle(.insetGrouped)
  }

  private func button(_ row: ListSheetContent.Row) -> some View {
    Button {
      onSelect(row.id)
    } label: {
      HStack {
        Label {
          Text(row.title).foregroundColor(.primary)
        } icon: {
          Image(systemName: row.icon).foregroundColor(ListSheetView.green)
        }
        Spacer()
        Image(systemName: "arrow.up.right")
          .font(.footnote.weight(.semibold))
          .foregroundColor(.secondary)
          .accessibilityHidden(true)
      }
      .contentShape(Rectangle())
    }
  }
}
