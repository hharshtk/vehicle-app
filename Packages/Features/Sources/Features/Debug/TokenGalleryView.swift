import DesignSystem
import SwiftUI

/// Every design token on one screen, in whichever appearance is chosen.
struct TokenGalleryView: View {
  private enum Appearance: String, CaseIterable {
    case system, light, dark

    var scheme: ColorScheme? {
      switch self {
      case .system: nil
      case .light: .light
      case .dark: .dark
      }
    }
  }

  @State private var appearance = Appearance.system

  var body: some View {
    ScrollViewReader { proxy in
      ScrollView {
        VStack(alignment: .leading, spacing: Spacing.l) {
          GallerySection("colours") { ColorTokens() }
          GallerySection("accents") { AccentTokens() }
          GallerySection("categories") { CategoryTokens() }
          GallerySection("type") { TypeTokens() }
          GallerySection("layout") { LayoutTokens() }
          GallerySection("motion") { MotionTokens() }
          GallerySection("haptics") { HapticTokens() }
        }
        .padding(Spacing.m)
      }
      .task {
        guard let section = UserDefaults.standard.string(forKey: "debugSection") else { return }
        proxy.scrollTo(section, anchor: .top)
      }
    }
    .background(Palette.background.color)
    .navigationTitle(Text(verbatim: "Design tokens"))
    .toolbar {
      Menu {
        Picker(selection: $appearance) {
          ForEach(Appearance.allCases, id: \.self) { Text(verbatim: $0.rawValue.capitalized) }
        } label: {
          Text(verbatim: "Appearance")
        }
      } label: {
        Label { Text(verbatim: "Appearance") } icon: { Image(systemName: "circle.lefthalf.filled") }
      }
    }
    .preferredColorScheme(appearance.scheme)
  }
}

private struct GallerySection<Content: View>: View {
  let title: String
  let content: Content

  init(_ title: String, @ViewBuilder content: () -> Content) {
    self.title = title
    self.content = content()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      Text(verbatim: title.capitalized).font(.title3.bold()).accessibilityAddTraits(.isHeader)
      Card { content }
    }
    .id(title)
  }
}

private struct ColorTokens: View {
  @Environment(\.colorScheme) private var scheme

  private let colors: [(String, ThemeColor)] = [
    ("Background", Palette.background), ("Card", Palette.card), ("Text", Palette.text),
    ("Secondary text", Palette.secondaryText), ("Fuel and energy", Palette.energy),
    ("Service and repair", Palette.service), ("Insurance and documents", Palette.documents),
    ("Cleaning", Palette.cleaning), ("Accessories", Palette.accessories), ("Overdue", Palette.overdue),
  ]

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.s) {
      ForEach(colors, id: \.0) { name, color in
        let rgb = scheme == .dark ? color.dark : color.light
        let card = scheme == .dark ? Palette.card.dark : Palette.card.light
        let isSurface = color == Palette.background || color == Palette.card
        HStack(spacing: Spacing.s) {
          Swatch(color: color.color)
          VStack(alignment: .leading) {
            Text(verbatim: name).foregroundStyle(isSurface ? Palette.text.color : color.color)
            Text(verbatim: isSurface ? rgb.hex : "\(rgb.hex), \(ratio(rgb.contrast(with: card))) on card")
              .font(.caption)
              .foregroundStyle(Palette.secondaryText.color)
          }
        }
        .accessibilityElement(children: .combine)
      }
    }
  }

  private func ratio(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) + ":1" }
}

private struct Swatch: View {
  let color: Color
  @ScaledMetric private var size = 36.0

  var body: some View {
    RoundedRectangle(cornerRadius: Radius.control)
      .fill(color)
      .strokeBorder(Palette.secondaryText.color.opacity(0.4))
      .frame(width: size, height: size)
      .accessibilityHidden(true)
  }
}

private struct AccentTokens: View {
  @ScaledMetric private var width = 132.0

  var body: some View {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: width), alignment: .leading)], alignment: .leading, spacing: Spacing.s) {
      ForEach(Paint.allCases, id: \.self) { paint in
        HStack(spacing: Spacing.xs) {
          Swatch(color: Color(red: paint.rgb.red, green: paint.rgb.green, blue: paint.rgb.blue))
          Text(verbatim: paint.rawValue.capitalized)
            .fontWeight(.semibold)
            .foregroundStyle(paint.accent.color)
        }
      }
    }
  }
}

private struct CategoryTokens: View {
  @ScaledMetric private var width = 132.0

  var body: some View {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: width), alignment: .leading)], alignment: .leading, spacing: Spacing.s) {
      ForEach(CategoryStyle.all, id: \.self) { CategoryLabel($0) }
    }
  }
}

private struct TypeTokens: View {
  private let styles: [(String, Font)] = [
    ("Title 3", .title3), ("Headline", .headline), ("Body", .body), ("Subheadline", .subheadline), ("Caption", .caption),
  ]

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.s) {
      sample("12,345.67", "Hero number", .heroNumber)
      sample("14.62", "Card number", .cardNumber)
      ForEach(styles, id: \.0) { name, font in Text(verbatim: name).font(font) }
    }
  }

  private func sample(_ number: String, _ name: String, _ font: Font) -> some View {
    VStack(alignment: .leading) {
      Text(verbatim: number).font(font)
      Text(verbatim: name).font(.caption).foregroundStyle(Palette.secondaryText.color)
    }
  }
}

private struct LayoutTokens: View {
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.m) {
      HStack(alignment: .bottom, spacing: Spacing.m) {
        ForEach(Spacing.all, id: \.self) { value in
          VStack(spacing: Spacing.xxs) {
            Rectangle().fill(Palette.service.color).frame(width: value, height: value)
            Text(verbatim: "\(Int(value))").font(.caption).foregroundStyle(Palette.secondaryText.color)
          }
        }
      }
      HStack(spacing: Spacing.m) {
        radius(Radius.card, "Card 20")
        radius(Radius.control, "Control 12")
      }
    }
  }

  private func radius(_ value: CGFloat, _ name: String) -> some View {
    Text(verbatim: name)
      .font(.caption)
      .padding(Spacing.m)
      .background(Palette.background.color, in: .rect(cornerRadius: value))
  }
}

private struct MotionTokens: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var moved: Set<Motion> = []

  var body: some View {
    VStack(spacing: Spacing.xs) {
      ForEach(Motion.allCases, id: \.self) { motion in
        Button {
          withAnimation(motion.animation(reduceMotion: reduceMotion)) { moved.formSymmetricDifference([motion]) }
        } label: {
          row(motion)
        }
        .buttonStyle(.plain)
      }
      Text(verbatim: reduceMotion ? "Reduce Motion is on, so these fade." : "Tap a row to play it.")
        .font(.caption)
        .foregroundStyle(Palette.secondaryText.color)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private func row(_ motion: Motion) -> some View {
    let isMoved = moved.contains(motion)
    return VStack(alignment: .leading, spacing: Spacing.xxs) {
      Text(verbatim: "\(motion.rawValue), \(motion.duration.formatted(.number.precision(.fractionLength(2)))) s")
      Circle()
        .fill(Palette.energy.color)
        .frame(width: Spacing.l, height: Spacing.l)
        .opacity(reduceMotion && isMoved ? 0.3 : 1)
        .frame(maxWidth: .infinity, alignment: isMoved && !reduceMotion ? .trailing : .leading)
    }
    .frame(minHeight: minimumTouchTarget)
    .contentShape(.rect)
  }
}

private struct HapticTokens: View {
  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.xs) {
      ForEach(Haptic.allCases, id: \.self) { HapticButton(haptic: $0) }
      Text(verbatim: "Haptics can be felt only on a real iPhone.")
        .font(.caption)
        .foregroundStyle(Palette.secondaryText.color)
    }
  }
}

private struct HapticButton: View {
  let haptic: Haptic
  @State private var plays = 0

  var body: some View {
    Button { plays += 1 } label: {
      Text(verbatim: haptic.rawValue.capitalized).frame(maxWidth: .infinity, minHeight: minimumTouchTarget - Spacing.m)
    }
    .buttonStyle(.bordered)
    .tint(Palette.text.color)
    .haptic(haptic, trigger: plays)
  }
}

#Preview { NavigationStack { TokenGalleryView() } }
