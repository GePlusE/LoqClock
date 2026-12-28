import SwiftUI

struct SettingsWindowView: View {
    @Bindable var store: LoqClockStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SettingsEditorView(
            settings: store.settings,
            launchAtLoginErrorMessage: store.launchAtLoginErrorMessage,
            recoveryErrorMessage: store.recoveryErrorMessage,
            onCancel: { dismiss() }
        ) { settings in
            store.updateSettings(settings)
        } onToggleLaunchAtLogin: { enabled in
            store.setLaunchAtLoginEnabled(enabled)
        } onResetTrackingData: {
            store.resetTrackingData()
        } onResetEverything: {
            store.resetEverything()
        } onRestoreLatestBackup: {
            _ = store.restoreLatestBackup()
        } onLoadDemoHistory: {
            store.loadDemoHistory()
        }
    }
}
