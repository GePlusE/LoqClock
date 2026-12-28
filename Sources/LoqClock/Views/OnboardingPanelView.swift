import SwiftUI

struct OnboardingPanelView: View {
    let onComplete: (_ launchAtLogin: Bool, _ notifications: Bool, _ reminders: Bool) -> Void
    let onSkip: () -> Void

    @State private var launchAtLogin = false
    @State private var notifications = false
    @State private var reminders = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Welcome to LoqClock")
                        .font(.title3.weight(.semibold))

                    Text("Work-time tracking entirely on this Mac. No network connections, accounts, cloud sync, or telemetry.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Launch at login", isOn: $launchAtLogin)
                    Toggle("Enable notifications", isOn: $notifications)
                    Toggle("Enable reminders", isOn: $reminders)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Text("You can change these choices later in Settings. Exports are always initiated manually.")
                .font(.footnote)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button("Skip All") {
                    onSkip()
                }

                Spacer()

                Button("Start Using LoqClock") {
                    onComplete(launchAtLogin, notifications, reminders)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
