#if DEBUG
import SwiftUI

// One of each kind. Change the scenario to see a screen with other data.
#Preview("Garage") { GaragePreview { GarageView() } }
#Preview("Garage, first fill-up") { GaragePreview(.one) { GarageView() } }
#Preview("Log, missing data") { GaragePreview(.gaps) { LogView() } }
#Preview("Stats, eight years") { GaragePreview(.history) { StatsView() } }
#Preview("Due, everything overdue") { GaragePreview(.overdue) { DueView() } }
#Preview("Due, reminders ahead") { GaragePreview(.upcoming) { DueView() } }
#Preview("Due, loans") { GaragePreview(.loans) { DueView() } }
#Preview("Settings, large family") { GaragePreview(.fleet) { SettingsView() } }
#Preview("First launch") { GaragePreview(.empty) { VehicleSetupView(isFirst: true) } }
#endif
