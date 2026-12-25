#if DEBUG
import DesignSystem
import GarageFixtures
import SwiftUI

/// Shows the owner's garage or the test garage. Both models stay, so notifications and the daily refresh always reach
/// the owner's, whichever is on screen.
struct GarageSwitch<Content: View>: View {
  let own: GarageModel
  @ViewBuilder let content: (GarageModel) -> Content
  @State private var testGarage = TestGarage.current

  var body: some View {
    ZStack {
      if testGarage.isOpen {
        content(testGarage.model).safeAreaInset(edge: .top, spacing: 0) { TestGarageStrip() }.id(testGarage.round)
      } else {
        content(own)
      }
    }
    .environment(testGarage)
    // A notification is about the owner's garage.
    .onChange(of: own.opened != nil) { _, isOpened in if isOpened { testGarage.close() } }
  }
}

/// Always there, so nobody logs a real fill-up in the wrong garage. Also the way out where there are no settings yet.
private struct TestGarageStrip: View {
  @Environment(TestGarage.self) private var testGarage
  @State private var showsTools = false

  var body: some View {
    Button { showsTools = true } label: {
      Label { Text(verbatim: "Test garage") } icon: { Image(systemName: "hammer.fill") }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(Palette.canvas.color)
        .frame(maxWidth: .infinity, minHeight: minimumTouchTarget)
        .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .background(Palette.textPrimary.color, ignoresSafeAreaEdges: .horizontal)
    .accessibilityHint(Text(verbatim: "Opens Developer Tools"))
    .sheet(isPresented: $showsTools) {
      NavigationStack { DeveloperToolsView().toolbar { CloseButton() } }.environment(testGarage).tint(Palette.textPrimary.color)
    }
  }
}

/// The way in from Settings. Its words are not translated, because nobody else sees them.
struct DeveloperSection: View {
  /// `nil` in previews of single screens.
  @Environment(TestGarage.self) private var testGarage: TestGarage?

  var body: some View {
    if testGarage != nil {
      Section {
        NavigationLink { DeveloperToolsView() } label: { Text(verbatim: "Developer Tools") }
      } header: {
        Text(verbatim: "Debug builds only")
      }
    }
  }
}

struct DeveloperToolsView: View {
  @Environment(TestGarage.self) private var testGarage

  var body: some View {
    @Bindable var testGarage = testGarage
    GarageForm {
      Section {
        Button { testGarage.isOpen ? testGarage.close() : testGarage.open() } label: {
          Text(verbatim: testGarage.isOpen ? "Back to my garage" : "Open the test garage")
        }
      } header: {
        Text(verbatim: "Test garage")
      } footer: {
        note("Made-up entries live in a garage of their own, with separate settings and silent reminders. Your own entries are never changed from here.")
      }

      Section {
        Picker(selection: Binding { testGarage.scenario.id } set: { testGarage.scenario = FixtureScenario.named($0) ?? .sample }) {
          ForEach(FixtureScenario.all) { Text(verbatim: $0.title).tag($0.id) }
        } label: {
          Text(verbatim: "Scenario")
        }
        LabeledContent {
          TextField(value: $testGarage.seed, format: .number.grouping(.never)) { Text(verbatim: "Seed") }
            .keyboardType(.numberPad)
            .multilineTextAlignment(.trailing)
        } label: {
          Text(verbatim: "Seed")
        }
        Button { testGarage.seed = .random(in: 1...99_999) } label: { Text(verbatim: "Another seed") }
      } header: {
        Text(verbatim: "Entries")
      } footer: {
        note(testGarage.scenario.summary + " The same seed always gives the same entries. Dates count from today.")
      }

      Section {
        action("Generate", .generating) { await testGarage.generate() }
        action("Replace", .replacing) { await testGarage.replace() }
        action("Reset", .resetting) { await testGarage.reset() }
      } footer: {
        note("Generate adds the scenario to the test garage. Replace empties it first. Reset empties it and goes back to your garage.")
      }

      Section {
        NavigationLink { TokenGalleryView() } label: { Text(verbatim: "Colours, type and motion") }
      }
    }
    .foregroundStyle(Palette.textPrimary.color)
    .disabled(testGarage.work != nil)
    .navigationTitle(Text(verbatim: "Developer Tools"))
    .navigationBarTitleDisplayMode(.inline)
    .alert(Text(verbatim: "That did not work"), isPresented: $testGarage.hasFailed) {
      Button { } label: { Text(verbatim: "OK") }
    } message: {
      Text(verbatim: "Your own garage was not touched. The log has the reason.")
    }
  }

  private func note(_ text: String) -> some View { Text(verbatim: text).foregroundStyle(Palette.textSecondary.color) }

  private func action(_ title: String, _ work: TestGarage.Work, _ run: @escaping () async -> Void) -> some View {
    Button { Task { await run() } } label: {
      HStack {
        Text(verbatim: title)
        Spacer()
        if testGarage.work == work { ProgressView() }
      }
    }
  }
}

#Preview { NavigationStack { DeveloperToolsView() }.environment(TestGarage(.temporary)) }
#endif
