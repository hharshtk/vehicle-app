import SwiftUI

/// A plain content surface. Glass is for bars, never for cards.
public struct Card<Content: View>: View {
  private let content: Content

  public init(@ViewBuilder content: () -> Content) { self.content = content() }

  public var body: some View {
    content
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Spacing.m)
      .background(Palette.card.color, in: .rect(cornerRadius: Radius.card))
  }
}
