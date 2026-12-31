import UIKit

/// Builds a UIMenu from what lib/ui/native/native_menu.dart sends: sections of
/// items, a separator between sections. An item with its own sections is a
/// submenu. Texts arrive translated; `icon` is an SF Symbol name.
enum MenuBuilder {
  static func menu(_ sections: [[[String: Any]]], onSelect: @escaping (String) -> Void) -> UIMenu {
    UIMenu(title: "", children: children(sections, onSelect: onSelect))
  }

  /// The channel's untyped value as sections; anything malformed is no items.
  static func sections(_ value: Any?) -> [[[String: Any]]] {
    value as? [[[String: Any]]] ?? []
  }

  private static func children(
    _ sections: [[[String: Any]]],
    onSelect: @escaping (String) -> Void
  ) -> [UIMenuElement] {
    let groups = sections.map { section in
      section.compactMap { element($0, onSelect: onSelect) }
    }
    if groups.count == 1 { return groups[0] }
    // iOS draws the separators between inline groups.
    return groups.map { UIMenu(title: "", options: .displayInline, children: $0) }
  }

  private static func element(
    _ item: [String: Any],
    onSelect: @escaping (String) -> Void
  ) -> UIMenuElement? {
    guard let title = item["title"] as? String else { return nil }
    let image = (item["icon"] as? String).flatMap { UIImage(systemName: $0) }

    if let submenu = item["sections"] {
      return UIMenu(
        title: title,
        image: image,
        children: children(sections(submenu), onSelect: onSelect)
      )
    }

    guard let id = item["id"] as? String else { return nil }
    let action = UIAction(
      title: title,
      image: image,
      attributes: item["destructive"] as? Bool == true ? .destructive : [],
      state: item["selected"] as? Bool == true ? .on : .off
    ) { _ in onSelect(id) }
    // iOS 15 menus have no second line.
    if #available(iOS 16.0, *) {
      action.subtitle = item["subtitle"] as? String
    }
    return action
  }
}
