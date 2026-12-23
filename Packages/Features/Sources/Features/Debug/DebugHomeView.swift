import DesignSystem
import SwiftUI

/// The whole app for milestone 1. From milestone 2 it is reached only from debug builds.
///
/// Text here is for the owner and developers, so it is not translated.
public struct DebugHomeView: View {
  enum Tab: String { case checks, tokens }

  // Launch with `-debugTab tokens -debugSection motion` to open a section directly.
  @State private var tab = Tab(rawValue: UserDefaults.standard.string(forKey: "debugTab") ?? "") ?? .checks

  public init() {}

  public var body: some View {
    TabView(selection: $tab) {
      SwiftUI.Tab(value: Tab.checks) {
        NavigationStack { FoundationCheckView() }
      } label: {
        Label { Text(verbatim: "Checks") } icon: { Image(systemName: "checklist") }
      }
      SwiftUI.Tab(value: Tab.tokens) {
        NavigationStack { TokenGalleryView() }
      } label: {
        Label { Text(verbatim: "Tokens") } icon: { Image(systemName: "paintpalette") }
      }
    }
    .foregroundStyle(Palette.text.color)
    .tint(Paint.blue.accent.color)
  }
}
