import SwiftUI

public enum Haptic: String, CaseIterable, Sendable {
  /// Moving between choices.
  case selection
  /// The nozzle click when a fill-up is saved.
  case save
  /// Something finished well.
  case success
  case warning
  /// The vehicle comes forward or goes back.
  case stage

  var feedback: SensoryFeedback {
    switch self {
    case .selection: .selection
    case .save: .impact(weight: .heavy, intensity: 1)
    case .success: .success
    case .warning: .warning
    case .stage: .impact(flexibility: .soft, intensity: 0.8)
    }
  }
}

/// A haptic to play once. Each new event plays, even when it is the same kind as the last.
public struct HapticEvent: Equatable, Sendable {
  fileprivate let haptic: Haptic
  private let id = UUID()

  public init(_ haptic: Haptic) { self.haptic = haptic }
}

extension EnvironmentValues {
  /// On by default. Settings can turn it off.
  @Entry public var hapticsEnabled = true
}

extension View {
  /// Plays when `trigger` changes, unless the owner turned haptics off.
  public func haptic(_ haptic: Haptic, trigger: some Equatable) -> some View {
    modifier(HapticModifier(haptic: haptic, trigger: trigger))
  }

  /// Plays each new event, unless the owner turned haptics off.
  public func haptic(_ event: HapticEvent?) -> some View { modifier(HapticEventModifier(event: event)) }
}

extension View {
  /// Ticks each time a finger on a chart reaches another value. Letting go is silent.
  public func hapticWhileScrubbing<Value: Equatable>(_ value: Value?) -> some View { modifier(ScrubModifier(value: value)) }
}

private struct ScrubModifier<Value: Equatable>: ViewModifier {
  @Environment(\.hapticsEnabled) private var isEnabled
  let value: Value?

  func body(content: Content) -> some View {
    content.sensoryFeedback(trigger: value) { _, new in isEnabled && new != nil ? Haptic.selection.feedback : nil }
  }
}

private struct HapticEventModifier: ViewModifier {
  @Environment(\.hapticsEnabled) private var isEnabled
  let event: HapticEvent?

  func body(content: Content) -> some View {
    content.sensoryFeedback(trigger: event) { _, new in isEnabled ? new?.haptic.feedback : nil }
  }
}

private struct HapticModifier<Trigger: Equatable>: ViewModifier {
  @Environment(\.hapticsEnabled) private var isEnabled
  let haptic: Haptic
  let trigger: Trigger

  func body(content: Content) -> some View {
    content.sensoryFeedback(haptic.feedback, trigger: trigger) { _, _ in isEnabled }
  }
}
