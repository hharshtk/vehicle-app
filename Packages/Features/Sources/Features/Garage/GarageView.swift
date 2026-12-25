import DesignSystem
import Garage3D
import SwiftUI
import VehicleCore

struct GarageView: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router

  var body: some View {
    NavigationStack {
      Group {
        if let snapshot = model.current {
          GarageContent(snapshot: snapshot)
        } else {
          NoVehicleInUse().navigationTitle(String(localized: "Garage"))
        }
      }
      .navigationBarTitleDisplayMode(.inline)
      .toolbarTitleMenu { VehicleMenu() }
      .toolbar {
        if let vehicle = model.current?.vehicle {
          let kind = StationKind(vehicle.primaryEnergy)
          ToolbarItem(placement: .topBarTrailing) { Button(kind.nearby, systemImage: kind.barSymbol) { router.sheet = .stations } }
        }
        ToolbarItem(placement: .topBarTrailing) {
          Button("Settings", systemImage: "gearshape") { router.sheet = .settings }
        }
      }
    }
  }
}

private struct VehicleMenu: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router

  var body: some View {
    Picker("Vehicle", selection: Binding { model.current?.id } set: { model.preferences.vehicleOnStage = $0 }) {
      ForEach(model.vehicles) { Text($0.vehicle.name).tag(Optional($0.id)) }
    }
    .pickerStyle(.inline)
    Button("Add vehicle", systemImage: "plus") { router.sheet = .newVehicle }
  }
}

/// The figures with the vehicle beside them. A tap brings the vehicle forward, and everything else makes room.
/// A swipe to the side goes to the next vehicle.
private struct GarageContent: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.layoutDirection) private var direction
  @State private var controls = ControlShelf()
  @State private var isExploring = false
  /// A vehicle that was just added is still where setup left it, large and in the middle.
  @State private var isArriving = false
  /// With Reduce Motion the vehicle fades out and in again instead of moving.
  @State private var isSwapping = false
  @State private var scroll = ScrollPosition(edge: .top)
  @State private var paging = Paging()
  /// The vehicle swiped to, while its page is still sliding into place. The rest of the app hears of it once it is
  /// there, so that nothing heavy happens while the pages move.
  @State private var turnedTo: UUID?
  /// The pages beside are made once the one on screen has had its turn.
  @State private var hasNeighbours = false
  let snapshot: VehicleSnapshot

  private var isForward: Bool { isExploring || isArriving }

  /// The vehicle on screen.
  private var shown: VehicleSnapshot { turnedTo.flatMap { model.vehicle($0) } ?? snapshot }

  private var control: StageControl { controls[shown.id] }

  var body: some View {
    GeometryReader { proxy in
      let width = max(proxy.size.width, 1)
      ScrollView {
        ZStack(alignment: .top) {
          ForEach(pages) { page in
            let isShown = page.vehicle.id == shown.id
            content(page, isShown: isShown, in: proxy)
              // Only the page on screen says how far it scrolls.
              .fixedSize(horizontal: false, vertical: true)
              .frame(height: isShown ? nil : 0, alignment: .top)
              .allowsHitTesting(isShown)
              .modifier(Slides(paging: paging, place: page.place, width: width, isStill: reduceMotion))
              .transition(.opacity)
          }
        }
        // For a vehicle picked any other way than by swiping.
        .animation(Motion.move.animation(reduceMotion: reduceMotion), value: snapshot.id)
        .overlay(alignment: .top) { pageDots.modifier(MakesRoom(isAway: isForward)) }
      }
      .scrollIndicators(.hidden)
      .scrollPosition($scroll)
      .scrollDisabled(isForward)
      .gesture(
        SidewaysPan(isEnabled: canSwipe, began: settle) { follow(towardsTrailing($0)) } ended: {
          letGo(towardsTrailing($0), velocity: towardsTrailing($1), width: width)
        })
    }
    .overlay(alignment: .bottom) {
      if isExploring {
        StageControls(vehicle: shown.vehicle, control: control) {
          router.sheet = .plate(shown.id)
        } openDetails: {
          router.sheet = .vehicle(shown.id)
        }
        .padding(.horizontal, Spacing.margin)
        .padding(.bottom, Spacing.xs)
        .transition(.opacity)
      }
    }
    .background(Palette.canvas.color.ignoresSafeArea())
    .navigationTitle(shown.vehicle.name)
    .toolbar {
      if isExploring {
        ToolbarItem(placement: .topBarLeading) {
          Button("Back to the overview", systemImage: "arrow.down.right.and.arrow.up.left") { bringForward(false) }
        }
      }
    }
    .haptic(.stage, trigger: isExploring)
    .haptic(.selection, trigger: shown.id)
    .onChange(of: snapshot.id, initial: true) {
      turnedTo = nil
      isArriving = model.lights.level > 0
    }
    // The headlights go off once the garage has settled, because an animation that starts with the first layout would
    // move everything in it. Then the vehicle takes its place beside the figures.
    .task(id: snapshot.id) {
      guard isArriving else { return }
      try? await Task.sleep(for: .seconds(Motion.count.duration))
      model.lights.turnOff()
      withAnimation(Motion.stage.animation(reduceMotion: reduceMotion)) { isArriving = false }
    }
    .task {
      try? await Task.sleep(for: .seconds(1))
      hasNeighbours = true
      // Built now, while nothing moves, so that no swipe has to wait for a model.
      await ModelStage.prepare(model.vehicles.map(\.vehicle.bodyType))
      // The small picture on the page of a loan.
      for vehicle in model.vehicles where vehicle.currentLoan != nil { _ = await VehiclePicture.side(vehicle.vehicle.bodyType, paint: vehicle.paint) }
    }
    #if DEBUG
      .onAppear { if UserDefaults.standard.bool(forKey: "explore") { isExploring = true } }
    #endif
  }

  // MARK: Swiping between vehicles

  private var canSwipe: Bool { model.vehicles.count > 1 && !isForward && !isSwapping }

  private func index(of id: UUID) -> Int { model.vehicles.firstIndex { $0.id == id } ?? 0 }

  /// The page on screen, and those of the vehicles beside the one the app is on.
  private var pages: [Page] {
    let centre = index(of: shown.id)
    let known = index(of: snapshot.id)
    return model.vehicles.enumerated()
      .filter { $0.offset == centre || (hasNeighbours && abs($0.offset - known) <= 1) }
      .map { Page(vehicle: $0.element, place: $0.offset - centre) }
  }

  private func neighbour(_ step: Int) -> VehicleSnapshot? {
    let index = index(of: shown.id) + step
    return model.vehicles.indices.contains(index) ? model.vehicles[index] : nil
  }

  /// The next vehicle waits on the trailing side, which is on the left in a right-to-left layout.
  private func towardsTrailing(_ distance: CGFloat) -> CGFloat { direction == .rightToLeft ? -distance : distance }

  /// Tells the app about the vehicle swiped to. A new swipe may begin before the last one has come to rest.
  private func settle() {
    hasNeighbours = true
    guard let turnedTo else { return }
    model.preferences.vehicleOnStage = turnedTo
    self.turnedTo = nil
  }

  private func follow(_ distance: CGFloat) {
    guard !reduceMotion else { return }
    // Past the first and the last vehicle the page gives only a little.
    paging.offset = neighbour(distance < 0 ? 1 : -1) == nil ? distance / 4 : distance
  }

  private func letGo(_ distance: CGFloat, velocity: CGFloat, width: CGFloat) {
    // Where the finger was heading, so that a short flick counts too.
    let aim = distance + velocity * 0.2
    let step = aim < 0 ? 1 : -1
    let next = abs(aim) > width / 3 && (aim < 0) == (distance < 0) ? neighbour(step) : nil
    let way = (next == nil ? 0 : -CGFloat(step) * width) - paging.offset
    let speed = abs(way) < 1 ? 0 : min(max(velocity / way, 0), 12)
    withAnimation(Motion.move.animation(reduceMotion: reduceMotion, velocity: speed)) {
      paging.offset = 0
      if let next { turnedTo = next.id }
    } completion: {
      if let next, turnedTo == next.id { settle() }
    }
  }

  @ViewBuilder private var pageDots: some View {
    if model.vehicles.count > 1 { PageDots(count: model.vehicles.count, current: index(of: shown.id)) }
  }

  // MARK: The page

  private func content(_ page: Page, isShown: Bool, in proxy: GeometryProxy) -> some View {
    let vehicle = page.vehicle
    let placement = StagePlacement(
      page: proxy.size, beyond: proxy.safeAreaInsets.trailing, isStacked: typeSize.isAccessibilitySize,
      isDrawn: !ModelStage.canShow(vehicle.vehicle.bodyType), isTwoWheeler: vehicle.vehicle.bodyType.isTwoWheeler)
    return VStack(spacing: Spacing.xl) {
      figures(page, placement, isShown: isShown, width: max(proxy.size.width, 1))
      if !vehicle.log.isEmpty { recent(vehicle).modifier(MakesRoom(isAway: isForward && isShown, isBeside: !isShown)) }
    }
    .monospacedDigit()
    .padding(.horizontal, Spacing.margin)
    .padding(.bottom, Spacing.xl)
    .frame(maxWidth: StagePlacement.contentWidth)
    .frame(maxWidth: .infinity)
  }

  private func figures(_ page: Page, _ placement: StagePlacement, isShown: Bool, width: CGFloat) -> some View {
    let vehicle = page.vehicle
    let isForward = isForward && isShown
    return VStack(alignment: .leading, spacing: Spacing.l) {
      if placement.isStacked { Color.clear.frame(height: placement.slot) }
      MileageCard(snapshot: vehicle)
      OdometerRow(snapshot: vehicle)
      if !vehicle.log.isEmpty || vehicle.nextDue != nil || vehicle.currentLoan != nil { GarageSummary(snapshot: vehicle) }
    }
    .frame(width: placement.isStacked ? nil : placement.half - Spacing.margin, alignment: .leading)
    .frame(maxWidth: .infinity, minHeight: placement.isStacked ? nil : min(placement.half * 1.3, placement.size.height), alignment: .topLeading)
    .padding(.top, Spacing.m)
    .modifier(MakesRoom(isAway: isForward, isBeside: !isShown))
    .background(alignment: isForward || placement.isStacked ? .top : .center) {
      StageView(
        snapshot: vehicle, placement: placement, isForward: isForward, control: controls[vehicle.id], isBeside: !isShown,
        explore: { bringForward(true) }, leave: { bringForward(false) }
      )
      .opacity(isSwapping ? 0 : 1)
      .modifier(FadesEarly(paging: paging, place: page.place, width: width, isStill: reduceMotion))
    }
  }

  private func bringForward(_ forward: Bool) {
    guard forward != isExploring, !isSwapping else { return }
    if !forward { control.reset() }
    let animation = Motion.stage.animation(reduceMotion: reduceMotion)
    guard reduceMotion else {
      return withAnimation(animation) {
        isExploring = forward
        if forward { scroll.scrollTo(edge: .top) }
      }
    }
    withAnimation(animation) { isSwapping = true } completion: {
      isExploring = forward
      if forward { scroll.scrollTo(edge: .top) }
      withAnimation(animation) { isSwapping = false }
    }
  }

  private func recent(_ snapshot: VehicleSnapshot) -> some View {
    VStack(spacing: Spacing.xs) {
      HStack {
        Text("Recent").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
        Spacer()
        Button { router.tab = .log } label: {
          HStack(spacing: Spacing.xxs) {
            Text("See all")
            Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
          }
        }
        .font(.subheadline)
        .buttonStyle(.quiet(Palette.textSecondary))
      }
      ForEach(snapshot.log.prefix(3)) { item in
        if item.id != snapshot.log.first?.id { Palette.hairline.frame(height: 1) }
        Button { router.sheet = .detail(item) } label: {
          LogRow(item: item).padding(.vertical, Spacing.xxs)
        }
        .buttonStyle(.plain)
        .zoomSource(ZoomID(tab: .garage, item: item.id.uuidString))
      }
    }
  }
}

/// A vehicle's page, and how many places it is from the one on screen.
private struct Page: Identifiable {
  let vehicle: VehicleSnapshot
  let place: Int
  var id: UUID { vehicle.id }
}

/// How far a finger has taken the pages, towards the trailing side.
@MainActor @Observable
private final class Paging {
  var offset: CGFloat = 0
}

/// Puts a page a screen's width aside for each place from the middle, and wherever the finger has taken it. Only this
/// reads the finger, so a swipe moves the pages without making any of them again.
private struct Slides: ViewModifier {
  let paging: Paging
  let place: Int
  let width: CGFloat
  /// With Reduce Motion one page fades into the other.
  let isStill: Bool

  func body(content: Content) -> some View {
    let distance = isStill ? 0 : CGFloat(place) * width + paging.offset
    content
      .offset(x: distance)
      .opacity(isStill ? (place == 0 ? 1 : 0) : Double(max(0, 1 - abs(distance) / width)))
  }
}

/// A vehicle stays whole while its page is pulled a little, and is gone by the time the page is half way out. So two
/// never cross, and none shows through the figures that arrive.
private struct FadesEarly: ViewModifier {
  let paging: Paging
  let place: Int
  let width: CGFloat
  let isStill: Bool

  func body(content: Content) -> some View {
    let distance = abs(CGFloat(place) * width + paging.offset)
    content.opacity(isStill ? 1 : Double(min(1, max(0, 2 - 4 * distance / width))))
  }
}

/// Each vehicle's stage has its own control, as several are there at once.
@MainActor
private final class ControlShelf {
  private var controls: [UUID: StageControl] = [:]

  subscript(id: UUID) -> StageControl {
    if let control = controls[id] { return control }
    let control = StageControl()
    controls[id] = control
    return control
  }
}

/// Which of the vehicles this is, and that there are more to swipe to.
private struct PageDots: View {
  let count: Int
  let current: Int

  var body: some View {
    HStack(spacing: Spacing.xxs) {
      ForEach(0..<count, id: \.self) { index in
        // The current one is also longer, so it does not depend on colour.
        Capsule()
          .fill(index == current ? Palette.textPrimary.color : Palette.textSecondary.color.opacity(0.4))
          .frame(width: index == current ? 16 : 6, height: 6)
      }
    }
    .padding(.top, Spacing.xxs)
    .allowsHitTesting(false)
    // The vehicle itself says "vehicle 2 of 3".
    .accessibilityHidden(true)
  }
}

/// Fades out quickly while the vehicle comes forward, and returns once it is on its way back.
private struct MakesRoom: ViewModifier {
  let isAway: Bool
  /// On a page that waits beside the screen, which VoiceOver is not to find.
  var isBeside = false

  func body(content: Content) -> some View {
    content
      .opacity(isAway ? 0 : 1)
      .animation(isAway ? .easeOut(duration: Motion.tap.duration) : .easeIn(duration: Motion.move.duration).delay(0.15), value: isAway)
      .allowsHitTesting(!isAway)
      .accessibilityHidden(isAway || isBeside)
  }
}

private struct NoVehicleInUse: View {
  @Environment(Router.self) private var router

  var body: some View {
    ContentUnavailableView {
      Label("Every vehicle is archived", systemImage: "archivebox")
    } description: {
      Text("Add a vehicle, or bring one back from Settings.").foregroundStyle(Palette.textSecondary.color)
    } actions: {
      Button("Add vehicle") { router.sheet = .newVehicle }.buttonStyle(.primary).fixedSize()
    }
    .background(Palette.canvas.color)
  }
}

/// A small title with its value below. The whole of it is one button.
private struct Figure<Value: View>: View {
  let title: LocalizedStringKey
  let action: () -> Void
  @ViewBuilder let value: Value

  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        Text(title).font(.footnote).foregroundStyle(Palette.textSecondary.color)
        value
      }
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, minHeight: minimumTouchTarget, alignment: .leading)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }
}

private struct OdometerRow: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let snapshot: VehicleSnapshot

  var body: some View {
    let unit = snapshot.vehicle.distanceUnit
    let reading = snapshot.analysis.odometer ?? snapshot.vehicle.startingOdometer
    let value = model.format.number(reading.value(in: unit).rounded(0, .down)) + "\u{00A0}" + unit.symbol
    Figure(title: "Odometer") { router.sheet = .add(.odometer) } value: {
      HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
        Text(value)
          .font(.title3.weight(.medium))
          .foregroundStyle(Palette.textPrimary.color)
          .contentTransition(reduceMotion ? .opacity : .numericText())
          .animation(Motion.count.animation(reduceMotion: reduceMotion), value: value)
        Image(systemName: "pencil").font(.footnote).foregroundStyle(Palette.textSecondary.color)
      }
    }
    .accessibilityLabel("Update odometer")
    .accessibilityValue(value)
  }
}

private struct GarageSummary: View {
  @Environment(GarageModel.self) private var model
  @Environment(Router.self) private var router
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let snapshot: VehicleSnapshot

  var body: some View {
    Figure(title: "Spent this month") { router.tab = .log } value: {
      let spent = model.format.money(snapshot.monthSpend, main: snapshot.vehicle.currency)
      Text(spent)
        .font(.title3.weight(.medium))
        .foregroundStyle(Palette.textPrimary.color)
        .minimumScaleFactor(0.75)
        .contentTransition(reduceMotion ? .opacity : .numericText())
        .animation(Motion.count.animation(reduceMotion: reduceMotion), value: spent)
    }
    Figure(title: "Next due") { router.tab = .due } value: {
      if let item = snapshot.nextDue {
        let text = DueText(item, model)
        Text(text.title).font(.title3.weight(.medium)).foregroundStyle(Palette.textPrimary.color)
        Text(text.when)
          .font(.footnote)
          .foregroundStyle(item.urgency == .overdue ? Palette.critical.color :
            item.urgency == .week ? Palette.warning.color : Palette.textSecondary.color)
      } else {
        Text("Nothing due").font(.title3.weight(.medium)).foregroundStyle(Palette.textPrimary.color)
      }
    }
    if let report = snapshot.currentLoan {
      loan(report)
    } else if snapshot.loans.isEmpty, !model.preferences.vehiclesWithoutLoan.contains(snapshot.id) {
      loanOffer
    }
  }

  private var loanOffer: some View {
    HStack(alignment: .lastTextBaseline, spacing: 0) {
      Figure(title: "Loan") { router.sheet = .add(.loan) } value: {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
          Text("Add loan").font(.title3.weight(.medium)).foregroundStyle(Palette.textPrimary.color)
          Image(systemName: "plus").font(.footnote.weight(.semibold)).foregroundStyle(Palette.textSecondary.color)
        }
      }
      .fixedSize()
      .accessibilityLabel("Add loan")
      Button("This vehicle has no loan", systemImage: "xmark") { model.preferences.vehiclesWithoutLoan.insert(snapshot.id) }
        .labelStyle(.iconOnly)
        .font(.footnote)
        .buttonStyle(.quiet(Palette.textSecondary))
    }
  }

  private func loan(_ report: LoanReport) -> some View {
    let left = model.format.wholeMoney(report.balance)
    let steps = LoanClosingStep.allCases.count - report.loan.closingSteps.count
    return Figure(title: "Loan") { router.sheet = .loan(report.id) } value: {
      Text(report.isFinished ? String(localized: "Paid off") : String(localized: "\(left) left"))
        .font(.title3.weight(.medium))
        .foregroundStyle(Palette.textPrimary.color)
        .minimumScaleFactor(0.75)
        .contentTransition(reduceMotion ? .opacity : .numericText())
        .animation(Motion.count.animation(reduceMotion: reduceMotion), value: left)
      LoanBar(progress: report.progress).frame(maxWidth: 132)
      Text(report.isFinished ? String(localized: "\(steps) things left to do") : model.format.loanWords.left(report.openCount))
        .font(.footnote)
        .foregroundStyle(report.overdue.isEmpty ? Palette.textSecondary.color : Palette.critical.color)
    }
  }
}
