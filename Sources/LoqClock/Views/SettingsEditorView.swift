import AppKit
import SwiftUI

struct SettingsEditorView: View {
    let settings: AppSettings
    let launchAtLoginErrorMessage: String?
    let recoveryErrorMessage: String?
    let onCancel: () -> Void
    let onSave: (AppSettings) -> Void
    let onToggleLaunchAtLogin: (Bool) -> Bool
    let onResetTrackingData: () -> Void
    let onResetEverything: () -> Void
    let onRestoreLatestBackup: () -> Void
    let onLoadDemoHistory: () -> Void

    @State private var defaultTargetWorkDurationMinutes: Int
    @State private var defaultLunchDurationMinutes: Int
    @State private var launchAtLoginEnabled: Bool
    @State private var liveBreakDeductionThresholdMinutes: Int
    @State private var notificationsEnabled: Bool
    @State private var remindersEnabled: Bool
    @State private var selectedSection: SettingsSection = .general

    private enum SettingsSection: String, CaseIterable, Identifiable {
        case general = "General"
        case timeTracking = "Time Tracking"
        case notifications = "Notifications"
        case backupExport = "Backup & Export"
        case analytics = "Analytics"
        case permissions = "Permissions"
        case advanced = "Advanced / Data Reset"

        var id: String { rawValue }
    }

    init(
        settings: AppSettings,
        launchAtLoginErrorMessage: String?,
        recoveryErrorMessage: String?,
        onCancel: @escaping () -> Void,
        onSave: @escaping (AppSettings) -> Void,
        onToggleLaunchAtLogin: @escaping (Bool) -> Bool,
        onResetTrackingData: @escaping () -> Void,
        onResetEverything: @escaping () -> Void,
        onRestoreLatestBackup: @escaping () -> Void,
        onLoadDemoHistory: @escaping () -> Void
    ) {
        self.settings = settings
        self.launchAtLoginErrorMessage = launchAtLoginErrorMessage
        self.recoveryErrorMessage = recoveryErrorMessage
        self.onCancel = onCancel
        self.onSave = onSave
        self.onToggleLaunchAtLogin = onToggleLaunchAtLogin
        self.onResetTrackingData = onResetTrackingData
        self.onResetEverything = onResetEverything
        self.onRestoreLatestBackup = onRestoreLatestBackup
        self.onLoadDemoHistory = onLoadDemoHistory
        _defaultTargetWorkDurationMinutes = State(initialValue: settings.defaultTargetWorkDurationMinutes)
        _defaultLunchDurationMinutes = State(initialValue: settings.defaultLunchDurationMinutes)
        _launchAtLoginEnabled = State(initialValue: settings.launchAtLoginEnabled)
        _liveBreakDeductionThresholdMinutes = State(initialValue: settings.liveBreakDeductionThresholdMinutes)
        _notificationsEnabled = State(initialValue: settings.notificationsEnabled)
        _remindersEnabled = State(initialValue: settings.remindersEnabled)
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Settings")
                    .font(.title3.weight(.semibold))
                    .padding(.bottom, 8)

                ForEach(SettingsSection.allCases) { section in
                    Button {
                        selectedSection = section
                    } label: {
                        Text(section.rawValue)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                selectedSection == section ? Color.primary.opacity(0.10) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button("Close") {
                    onCancel()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(18)
            .frame(width: 190)
            .background(.thinMaterial)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    settingsContent

                    if let launchAtLoginErrorMessage {
                        Text(launchAtLoginErrorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }

                    if let recoveryErrorMessage {
                        Text(recoveryErrorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }

                    Text("Changes are saved automatically.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: 700, height: 470)
        .onChange(of: defaultTargetWorkDurationMinutes) { _, newValue in
            defaultTargetWorkDurationMinutes = max(0, min(960, newValue))
            persist()
        }
        .onChange(of: defaultLunchDurationMinutes) { _, newValue in
            defaultLunchDurationMinutes = max(0, min(240, newValue))
            persist()
        }
        .onChange(of: launchAtLoginEnabled) { _, newValue in
            launchAtLoginEnabled = onToggleLaunchAtLogin(newValue)
        }
        .onChange(of: liveBreakDeductionThresholdMinutes) { _, newValue in
            liveBreakDeductionThresholdMinutes = max(0, min(960, newValue))
            persist()
        }
        .onChange(of: notificationsEnabled) { _, _ in
            persist()
        }
        .onChange(of: remindersEnabled) { _, _ in
            persist()
        }
    }

    @ViewBuilder
    private var settingsContent: some View {
        switch selectedSection {
        case .general:
            SettingsSectionContent(title: "General") {
                Toggle("Launch LoqClock automatically at login", isOn: $launchAtLoginEnabled)
                Text("LoqClock works entirely offline and uses an icon-only menu bar presence. New versions must be installed manually.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .timeTracking:
            SettingsSectionContent(title: "Time Tracking") {
                DurationAdjusterRow(
                    title: "Default Target Work",
                    minutes: $defaultTargetWorkDurationMinutes,
                    range: 0...960
                )

                DurationAdjusterRow(
                    title: "Default Planned Break",
                    minutes: $defaultLunchDurationMinutes,
                    range: 0...240
                )

                DurationAdjusterRow(
                    title: "Live Break Threshold",
                    minutes: $liveBreakDeductionThresholdMinutes,
                    range: 0...960
                )

                Text("Single active sessions subtract the planned break only after this threshold. Multi-session days use gaps as breaks.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .notifications:
            SettingsSectionContent(title: "Notifications") {
                Toggle("Enable notifications", isOn: $notificationsEnabled)
                Toggle("Enable reminders", isOn: $remindersEnabled)
                Text("Scheduling hooks are stored locally here; delivery rules are the next notifications layer.")
                    .foregroundStyle(.secondary)
            }
        case .backupExport:
            SettingsSectionContent(title: "Backup & Export") {
                Text("Files are exported only when you choose Import / Export. Before destructive changes, LoqClock keeps up to five private recovery snapshots in its local database.")
                    .foregroundStyle(.secondary)

                Button("Restore Latest Backup…") {
                    confirmRestoreLatestBackup()
                }
                .buttonStyle(.bordered)
            }
        case .analytics:
            SettingsSectionContent(title: "Analytics") {
                Text("Load a realistic demo history when you want to preview analytics without entering months of workdays by hand.")
                    .foregroundStyle(.secondary)

                Button("Load Demo History…") {
                    confirmLoadDemoHistory()
                }
                .buttonStyle(.bordered)
            }
        case .permissions:
            SettingsSectionContent(title: "Permissions") {
                Text("LoqClock has no online features, account, cloud sync, or telemetry. Time tracking is local.")
                    .foregroundStyle(.secondary)
            }
        case .advanced:
            SettingsSectionContent(title: "Advanced / Data Reset") {
                Text("Reset actions create a local recovery backup first and require typing RESET.")
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    Button("Reset Tracking Data", role: .destructive) {
                        confirmReset(
                            title: "Reset tracking data?",
                            message: "This removes all workdays and sessions after creating a recovery backup.",
                            onConfirm: onResetTrackingData
                        )
                    }

                    Button("Reset Everything", role: .destructive) {
                        confirmReset(
                            title: "Reset everything?",
                            message: "This removes tracking data and restores app settings after creating a recovery backup.",
                            onConfirm: onResetEverything
                        )
                    }
                }
            }
        }
    }

    private func persist() {
        onSave(
            AppSettings(
                defaultTargetWorkDurationMinutes: defaultTargetWorkDurationMinutes,
                defaultLunchDurationMinutes: defaultLunchDurationMinutes,
                launchAtLoginEnabled: launchAtLoginEnabled,
                launchAtLoginPromptHandled: settings.launchAtLoginPromptHandled,
                liveBreakDeductionThresholdMinutes: liveBreakDeductionThresholdMinutes,
                onboardingCompleted: settings.onboardingCompleted,
                notificationsEnabled: notificationsEnabled,
                remindersEnabled: remindersEnabled
            )
        )
    }

    private func confirmReset(title: String, message: String, onConfirm: () -> Void) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = "\(message)\n\nType RESET to continue."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Reset")

        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        alert.accessoryView = textField

        guard alert.runModal() == .alertSecondButtonReturn,
              textField.stringValue == "RESET" else {
            return
        }

        onConfirm()
    }

    private func confirmRestoreLatestBackup() {
        let alert = NSAlert()
        alert.messageText = "Restore latest backup?"
        alert.informativeText = "LoqClock will create a recovery backup of the current state first, then restore the newest local recovery snapshot."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Restore")

        guard alert.runModal() == .alertSecondButtonReturn else {
            return
        }

        onRestoreLatestBackup()
    }

    private func confirmLoadDemoHistory() {
        let alert = NSAlert()
        alert.messageText = "Load demo history?"
        alert.informativeText = "LoqClock will create a local recovery backup, then replace the current tracking history with realistic sample workdays for analytics testing."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Load Demo History")

        guard alert.runModal() == .alertSecondButtonReturn else {
            return
        }

        onLoadDemoHistory()
    }
}

private struct SettingsSectionContent<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.title3.weight(.semibold))

            GroupBox {
                VStack(alignment: .leading, spacing: 14) {
                    content
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
