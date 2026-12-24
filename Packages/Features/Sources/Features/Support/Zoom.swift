import SwiftUI

extension EnvironmentValues {
  /// Shared by the rows and the details that grow out of them.
  @Entry var zoomNamespace: Namespace.ID?
}

/// Names a row on one tab. The same entry can be on two tabs at once, so the tab is part of the name.
struct ZoomID: Hashable {
  let tab: AppTab
  let item: String
}

extension View {
  /// Marks the row that its detail grows from.
  func zoomSource(_ id: ZoomID) -> some View { modifier(ZoomSource(id: id)) }

  /// Opens from the row, and goes back into it. With Reduce Motion the system's own transition stays.
  func zooms(from id: ZoomID) -> some View { modifier(ZoomDestination(id: id)) }
}

private struct ZoomSource: ViewModifier {
  @Environment(\.zoomNamespace) private var namespace
  let id: ZoomID

  func body(content: Content) -> some View {
    if let namespace { content.matchedTransitionSource(id: id, in: namespace) } else { content }
  }
}

private struct ZoomDestination: ViewModifier {
  @Environment(\.zoomNamespace) private var namespace
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let id: ZoomID

  func body(content: Content) -> some View {
    if let namespace, !reduceMotion { content.navigationTransition(.zoom(sourceID: id, in: namespace)) } else { content }
  }
}
