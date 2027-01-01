import SwiftUI
import UIKit

/// What a sheet shows, as lib/ui/native/native_sheet.dart sends it: translated
/// texts, SF Symbol names, ids. Flutter keeps the state and sends the whole
/// thing again when it changes.
struct SheetSpec {
  enum Kind: String {
    /// Opens something: title and an arrow.
    case link
    /// Reads only: title with a value beside or under it.
    case info
    case toggle
    /// One of several: a check on the selected one, maybe a play button.
    case choice
    case button
    case field
    case text
  }

  struct Row {
    let id: String
    let kind: Kind
    let title: String
    let icon: String?
    let value: String?
    let detail: String?
    /// The small button at the row's end (Copy).
    let action: String?
    var on: Bool
    let enabled: Bool
    /// Choices that can be heard: whether this one is playing, and what
    /// VoiceOver calls the button.
    let playing: Bool?
    let playLabel: String?
  }

  struct Section {
    let header: String?
    let footer: String?
    var rows: [Row]
  }

  struct Action {
    let id: String
    let title: String
    let style: String
    let enabled: Bool
    let busy: Bool
  }

  /// A day to pick, in the sheet's middle. Days travel as "2027-01-31" and are
  /// midnight UTC here, so no time zone can move them.
  struct DateField {
    let value: Date
    let range: ClosedRange<Date>
    let wheels: Bool
    let locale: String

    static let calendar: Calendar = {
      var calendar = Calendar(identifier: .gregorian)
      calendar.timeZone = TimeZone(identifier: "UTC")!
      return calendar
    }()

    private static let format: DateFormatter = {
      let format = DateFormatter()
      format.calendar = calendar
      format.timeZone = calendar.timeZone
      format.locale = Locale(identifier: "en_US_POSIX")
      format.dateFormat = "yyyy-MM-dd"
      return format
    }()

    static func text(_ day: Date) -> String { format.string(from: day) }

    init?(_ value: Any?) {
      guard let map = value as? [String: Any] else { return nil }
      let days = ["value", "first", "last"].compactMap { key in
        (map[key] as? String).flatMap { DateField.format.date(from: $0) }
      }
      guard days.count == 3, days[1] <= days[2] else { return nil }
      self.value = days[0]
      range = days[1]...days[2]
      wheels = map["wheels"] as? Bool ?? false
      locale = map["locale"] as? String ?? "en"
    }
  }

  let title: String
  let date: DateField?
  /// Icon, title and text in the middle, for a question.
  let icon: String?
  let heading: String?
  let message: String?
  let danger: Bool
  var sections: [Section]
  let actions: [Action]
  let error: String?
  /// False while something must finish: no drag down, no close button.
  let dismissible: Bool
  /// Opens at full height.
  let tall: Bool

  init?(_ value: Any?) {
    guard let map = value as? [String: Any], let title = map["title"] as? String else { return nil }
    self.title = title
    date = DateField(map["date"])
    icon = map["icon"] as? String
    heading = map["heading"] as? String
    message = map["message"] as? String
    danger = map["danger"] as? Bool ?? false
    error = map["error"] as? String
    dismissible = map["dismissible"] as? Bool ?? true
    tall = map["tall"] as? Bool ?? false
    sections = (map["sections"] as? [[String: Any]] ?? []).map { section in
      Section(
        header: section["header"] as? String,
        footer: section["footer"] as? String,
        rows: (section["rows"] as? [[String: Any]] ?? []).compactMap(SheetSpec.row)
      )
    }
    actions = (map["actions"] as? [[String: Any]] ?? []).compactMap { action in
      guard let id = action["id"] as? String, let title = action["title"] as? String else { return nil }
      return Action(
        id: id,
        title: title,
        style: action["style"] as? String ?? "primary",
        enabled: action["enabled"] as? Bool ?? true,
        busy: action["busy"] as? Bool ?? false
      )
    }
  }

  private static func row(_ map: [String: Any]) -> Row? {
    guard let id = map["id"] as? String,
          let title = map["title"] as? String,
          let kind = (map["kind"] as? String).flatMap(Kind.init(rawValue:))
    else { return nil }
    return Row(
      id: id,
      kind: kind,
      title: title,
      icon: map["icon"] as? String,
      value: map["value"] as? String,
      detail: map["detail"] as? String,
      action: map["action"] as? String,
      on: map["on"] as? Bool ?? false,
      enabled: map["enabled"] as? Bool ?? true,
      playing: map["playing"] as? Bool,
      playLabel: map["playLabel"] as? String
    )
  }
}

/// Tells Flutter exactly once that the sheet is gone, even if it never came up.
final class SheetReply {
  private var send: (() -> Void)?

  init(_ send: @escaping () -> Void) {
    self.send = send
  }

  func callAsFunction() {
    let send = self.send
    self.send = nil
    send?()
  }

  deinit {
    send?()
  }
}

@MainActor
final class SheetModel: ObservableObject {
  @Published var spec: SheetSpec
  @Published var fullHeight: Bool
  /// An id, and a value where there is one: a switch's Bool, a field's text.
  let send: (String, Any?) -> Void

  init(spec: SheetSpec, send: @escaping (String, Any?) -> Void) {
    self.spec = spec
    fullHeight = spec.tall
    self.send = send
  }

  /// Moves the switch now; Flutter's answer follows and has the last word.
  func toggle(_ id: String, _ on: Bool) {
    for section in spec.sections.indices {
      for row in spec.sections[section].rows.indices where spec.sections[section].rows[row].id == id {
        spec.sections[section].rows[row].on = on
      }
    }
    send(id, on)
  }
}

/// The sheet itself. UIKit gives it its grabber, heights, drag to dismiss and,
/// on iOS 26, its glass.
final class SheetController: UINavigationController, UISheetPresentationControllerDelegate {
  private var reply: SheetReply?
  private var model: SheetModel?

  static func make(
    _ spec: SheetSpec,
    reply: SheetReply,
    send: @escaping (String, Any?) -> Void
  ) -> SheetController {
    let sheet = SheetController()
    let model = SheetModel(spec: spec, send: send)
    sheet.reply = reply
    sheet.model = model

    let page = UIHostingController(rootView: SheetView(model: model))
    page.navigationItem.rightBarButtonItem = UIBarButtonItem(
      systemItem: .close,
      primaryAction: UIAction { [weak sheet] _ in sheet?.dismiss(animated: true) }
    )
    if #available(iOS 26.0, *) {
      // Lets the sheet's own glass through.
      page.view.backgroundColor = .clear
    }
    sheet.setViewControllers([page], animated: false)

    sheet.modalPresentationStyle = .pageSheet
    if let presentation = sheet.sheetPresentationController {
      if let date = spec.date {
        // As high as the picker: the calendar doesn't fit half a small phone.
        if #available(iOS 16.0, *) {
          presentation.detents = [.custom { context in
            min(date.wheels ? 380 : 500, context.maximumDetentValue)
          }]
        } else {
          presentation.detents = [date.wheels ? .medium() : .large()]
        }
      } else {
        presentation.detents = [.medium(), .large()]
      }
      presentation.prefersGrabberVisible = true
      presentation.delegate = sheet
      if spec.tall { presentation.selectedDetentIdentifier = .large }
    }
    sheet.update(spec)
    return sheet
  }

  func sheetPresentationControllerDidChangeSelectedDetentIdentifier(
    _ presentation: UISheetPresentationController
  ) {
    model?.fullHeight = presentation.selectedDetentIdentifier == .large
  }

  func update(_ spec: SheetSpec) {
    model?.spec = spec
    isModalInPresentation = !spec.dismissible
    viewControllers.first?.navigationItem.title = spec.title
    viewControllers.first?.navigationItem.rightBarButtonItem?.isEnabled = spec.dismissible
  }

  /// Every way out ends here: Flutter closing it, the close button, a drag.
  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    if isBeingDismissed {
      reply?()
      reply = nil
    }
  }
}

private let appGreen = Color(NativeUIBridge.green)
/// Under white text, in both modes.
private let buttonGreen = Color(red: 14 / 255, green: 117 / 255, blue: 80 / 255)

struct SheetView: View {
  @ObservedObject var model: SheetModel

  var body: some View {
    content
      .safeAreaInset(edge: .bottom) { actions }
      .tint(appGreen)
  }

  @ViewBuilder
  private var content: some View {
    if let date = model.spec.date {
      SheetDateView(date: date, model: model)
    } else if model.spec.sections.isEmpty {
      question
    } else if #available(iOS 26.0, *) {
      // Glass shows through at half height. At full height iOS makes the sheet
      // plain white, where the list's white cards need their grey ground.
      list.scrollContentBackground(model.fullHeight ? .visible : .hidden)
    } else {
      list
    }
  }

  private var question: some View {
    ScrollView {
      VStack(spacing: 12) {
        if let icon = model.spec.icon {
          Image(systemName: icon)
            .font(.system(size: 40))
            .foregroundColor(model.spec.danger ? .red : appGreen)
            .accessibilityHidden(true)
        }
        if let heading = model.spec.heading {
          Text(heading)
            .font(.title2.weight(.bold))
            .accessibilityAddTraits(.isHeader)
        }
        if let message = model.spec.message {
          Text(message).foregroundColor(.secondary)
        }
      }
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, 24)
      .padding(.bottom, 16)
    }
  }

  private var list: some View {
    List {
      ForEach(model.spec.sections.indices, id: \.self) { index in
        let section = model.spec.sections[index]
        Section {
          ForEach(section.rows, id: \.id) { row in
            SheetRowView(row: row, model: model)
              .disabled(!row.enabled)
          }
        } header: {
          if let header = section.header { Text(header) }
        } footer: {
          if let footer = section.footer { Text(footer) }
        }
      }
    }
    .listStyle(.insetGrouped)
  }

  @ViewBuilder
  private var actions: some View {
    if !model.spec.actions.isEmpty {
      VStack(spacing: 10) {
        if let error = model.spec.error {
          Text(error)
            .font(.footnote)
            .foregroundColor(.red)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        ForEach(model.spec.actions, id: \.id) { action in
          button(action)
        }
      }
      .padding(.horizontal, 20)
      .padding(.vertical, 12)
    }
  }

  @ViewBuilder
  private func button(_ action: SheetSpec.Action) -> some View {
    let base = Button {
      model.send(action.id, nil)
    } label: {
      HStack(spacing: 8) {
        if action.busy { ProgressView() }
        Text(action.title).fontWeight(.semibold)
      }
      .frame(maxWidth: .infinity)
    }
    .controlSize(.large)
    .disabled(!action.enabled)

    if action.style == "secondary" {
      base.buttonStyle(.bordered)
    } else {
      base
        .buttonStyle(.borderedProminent)
        .tint(action.style == "destructive" ? .red : buttonGreen)
    }
  }
}

/// iOS's date picker, in the app's language.
struct SheetDateView: View {
  let date: SheetSpec.DateField
  let model: SheetModel
  @State private var day: Date

  init(date: SheetSpec.DateField, model: SheetModel) {
    self.date = date
    self.model = model
    _day = State(initialValue: date.value)
  }

  var body: some View {
    ScrollView {
      picker
        .labelsHidden()
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
    }
    .environment(\.locale, Locale(identifier: date.locale))
    .environment(\.calendar, calendar)
    .environment(\.timeZone, SheetSpec.DateField.calendar.timeZone)
    .onChange(of: day) { model.send("date", SheetSpec.DateField.text($0)) }
  }

  /// With the language's first day of the week.
  private var calendar: Calendar {
    var calendar = SheetSpec.DateField.calendar
    calendar.locale = Locale(identifier: date.locale)
    return calendar
  }

  @ViewBuilder
  private var picker: some View {
    let picker = DatePicker("", selection: $day, in: date.range, displayedComponents: .date)
    if date.wheels {
      picker.datePickerStyle(.wheel)
    } else {
      picker.datePickerStyle(.graphical)
    }
  }
}

struct SheetRowView: View {
  let row: SheetSpec.Row
  let model: SheetModel
  @State private var text = ""

  var body: some View {
    switch row.kind {
    case .link:
      Button {
        model.send(row.id, nil)
      } label: {
        HStack {
          label
          Spacer()
          Image(systemName: "arrow.up.right")
            .font(.footnote.weight(.semibold))
            .foregroundColor(.secondary)
            .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
      }
    case .info:
      HStack {
        label
        Spacer()
        if let value = row.value {
          Text(value).foregroundColor(.secondary)
        }
        if let action = row.action {
          Button(action) { model.send(row.id, nil) }
            .buttonStyle(.borderless)
        }
      }
    case .toggle:
      Toggle(isOn: Binding(get: { row.on }, set: { model.toggle(row.id, $0) })) { label }
    case .choice:
      choice
    case .button:
      Button(row.title) { model.send(row.id, nil) }
    case .field:
      TextField(row.title, text: $text)
        .textContentType(.name)
        .submitLabel(.done)
        .onChange(of: text) { model.send(row.id, $0) }
        .onSubmit { model.send("submit", nil) }
    case .text:
      Text(row.title)
    }
  }

  @ViewBuilder
  private var label: some View {
    if let icon = row.icon {
      Label {
        titles
      } icon: {
        Image(systemName: icon).foregroundColor(appGreen)
      }
    } else {
      titles
    }
  }

  private var titles: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(row.title).foregroundColor(.primary)
      if let detail = row.detail {
        Text(detail)
          .font(.subheadline)
          .foregroundColor(.secondary)
          .textSelection(.enabled)
      }
    }
  }

  private var choice: some View {
    HStack(spacing: 14) {
      Button {
        model.send(row.id, nil)
      } label: {
        HStack {
          label
          Spacer()
          if row.on {
            Image(systemName: "checkmark")
              .font(.body.weight(.semibold))
              .foregroundColor(appGreen)
          }
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.borderless)
      .accessibilityAddTraits(row.on ? .isSelected : [])

      if let playing = row.playing {
        Button {
          model.send("play:\(row.id)", nil)
        } label: {
          Image(systemName: playing ? "stop.circle.fill" : "play.circle.fill").font(.title2)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(row.playLabel ?? "")
      }
    }
  }
}
