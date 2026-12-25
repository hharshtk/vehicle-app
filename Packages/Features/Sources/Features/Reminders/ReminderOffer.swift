import DesignSystem
import SwiftUI
import VehicleCore

/// Explains reminders before iOS asks. Shown at the top of Due until the owner decides.
struct ReminderOffer: View {
  @Environment(GarageModel.self) private var model
  @Environment(\.openURL) private var openURL

  var body: some View {
    let isBlocked = model.preferences.remindersOn && model.reminders.permission == .denied
    if isBlocked || (!model.preferences.remindersOn && !model.preferences.hidReminderOffer) {
      Section {
        VStack(alignment: .leading, spacing: Spacing.s) {
          Label(isBlocked ? "Notifications are off" : "Get a reminder in time", systemImage: isBlocked ? "bell.slash.fill" : "bell.badge.fill")
            .font(.headline)
          Text(
            isBlocked
              ? "Reminders are on, but iOS does not let this app show them. This list still works."
              : "A notification at 9:00: 30, 7 and 1 days before a document ends, 14 and 3 days before a service, on the day of a payment, and 3 days before the bank takes one."
          )
          .font(.footnote)
          .foregroundStyle(Palette.secondaryText.color)
          HStack(spacing: Spacing.xs) {
            if isBlocked {
              Button("Open Settings") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
              }
              .buttonStyle(.rowAction)
            } else {
              Button("Turn on reminders") { Task { await model.turnOnReminders() } }.buttonStyle(.rowAction)
              Button("Not now") { model.preferences.hidReminderOffer = true }
                .font(.subheadline)
                .padding(.horizontal, Spacing.xs)
                .buttonStyle(.quiet(Palette.textSecondary))
            }
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.m)
        .background(Palette.surface.color, in: .rect(cornerRadius: Radius.card))
        .plainRow()
        .listRowSeparator(.hidden)
      }
    }
  }
}
