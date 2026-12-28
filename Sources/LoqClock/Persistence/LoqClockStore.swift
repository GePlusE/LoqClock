import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class LoqClockStore {
    private(set) var settings: AppSettings
    private(set) var entries: [WorkDayEntry]
    private(set) var launchAtLoginErrorMessage: String?
    private(set) var recoveryErrorMessage: String?

    private let persistence: LoqClockPersistence
    let calendar: Calendar
    let calculator: WorkTimeCalculator
    let transferService: EntryTransferService
    let launchAtLoginService: LaunchAtLoginService
    let backupService: LoqClockBackupService

    init(
        persistence: LoqClockPersistence = .live(),
        calendar: Calendar = .current,
        launchAtLoginService: LaunchAtLoginService = .live(),
        backupService: LoqClockBackupService = .live()
    ) {
        self.persistence = persistence
        self.calendar = calendar
        self.calculator = WorkTimeCalculator(calendar: calendar)
        self.transferService = EntryTransferService()
        self.launchAtLoginService = launchAtLoginService
        self.backupService = backupService

        let state = (try? persistence.load()) ?? AppState()
        var loadedSettings = state.settings
        loadedSettings.launchAtLoginEnabled = launchAtLoginService.currentState()
        self.settings = loadedSettings
        self.entries = state.entries.sorted { $0.date < $1.date }
    }

    var shouldShowLaunchAtLoginPrompt: Bool {
        !settings.launchAtLoginPromptHandled && !entries.isEmpty
    }

    var activeEntry: WorkDayEntry? {
        entries.first { entry in
            entry.activeSession != nil
        }
    }

    var hasActiveSession: Bool {
        activeEntry != nil
    }

    func entry(for day: LocalDay) -> WorkDayEntry? {
        entries.first(where: { $0.date == day })
    }

    @discardableResult
    func ensureEntry(for day: LocalDay, now: Date = .now) -> WorkDayEntry {
        if let existing = entry(for: day) {
            return existing
        }

        let entry = WorkDayEntry.makePlaceholder(for: day, settings: settings, now: now)
        createOrUpdateEntry(entry, now: now)
        return entry
    }

    func createOrUpdateEntry(_ entry: WorkDayEntry, now: Date = .now) {
        var entry = entry
        entry.note = WorkDayNote.sanitized(entry.note)
        entry.touch(now)

        if let index = entries.firstIndex(where: { $0.date == entry.date }) {
            entry = WorkDayEntry(
                id: entries[index].id,
                date: entry.date,
                timezoneIdentifier: entry.timezoneIdentifier,
                targetWorkDurationMinutes: entry.targetWorkDurationMinutes,
                lunchDurationMinutes: entry.lunchDurationMinutes,
                additionalBreaks: entry.additionalBreaks,
                notes: entry.notes,
                sessions: entry.sessions,
                isExplicitEmptyDay: entry.isExplicitEmptyDay,
                createdAt: entries[index].createdAt,
                updatedAt: now
            )
            entries[index] = entry
        } else {
            entries.append(entry)
        }

        entries.sort { $0.date < $1.date }
        save()
    }

    func upsertEntry(
        for day: LocalDay,
        now: Date = .now,
        mutate: (inout WorkDayEntry) -> Void
    ) {
        var entry = entry(for: day) ?? WorkDayEntry.makePlaceholder(for: day, settings: settings, now: now)
        mutate(&entry)
        createOrUpdateEntry(entry, now: now)
    }

    func deleteEntry(for day: LocalDay) {
        if entry(for: day) != nil {
            guard createRecoveryBackup(reason: "delete-\(day.id)") else { return }
        }

        entries.removeAll(where: { $0.date == day })
        save()
    }

    func updateSettings(_ settings: AppSettings) {
        self.settings = settings
        save()
    }

    func resetTrackingData(now: Date = .now) {
        guard createRecoveryBackup(reason: "reset-tracking-data", now: now) else { return }
        entries = []
        save()
    }

    func loadDemoHistory(now: Date = .now) {
        guard createRecoveryBackup(reason: "load-demo-history", now: now) else { return }
        entries = DemoHistory.entries(relativeTo: now, calendar: calendar, settings: settings)
        save()
    }

    func resetEverything(now: Date = .now) {
        guard createRecoveryBackup(reason: "reset-everything", now: now) else { return }
        settings = .default
        settings.launchAtLoginEnabled = launchAtLoginService.currentState()
        entries = []
        save()
    }

    @discardableResult
    func restoreLatestBackup(now: Date = .now) -> Bool {
        do {
            guard let backupURL = try backupService.latestBackup() else {
                recoveryErrorMessage = "No local recovery snapshot is available."
                return false
            }

            let restoredState = try backupService.loadBackup(backupURL)
            guard createRecoveryBackup(reason: "before-restore", now: now) else { return false }
            settings = restoredState.settings
            settings.launchAtLoginEnabled = launchAtLoginService.currentState()
            entries = restoredState.entries.sorted { $0.date < $1.date }
            save()
            return true
        } catch {
            recoveryErrorMessage = "Unable to restore the local recovery snapshot. No entries were changed."
            return false
        }
    }

    @discardableResult
    func setLaunchAtLoginEnabled(_ enabled: Bool) -> Bool {
        do {
            let actualEnabled = try launchAtLoginService.setEnabled(enabled)
            launchAtLoginErrorMessage = nil
            settings.launchAtLoginEnabled = actualEnabled
            save()
            return actualEnabled
        } catch {
            launchAtLoginErrorMessage = error.localizedDescription
            settings.launchAtLoginEnabled = launchAtLoginService.currentState()
            save()
            return settings.launchAtLoginEnabled
        }
    }

    func handleLaunchAtLoginPrompt(enable: Bool) {
        settings.launchAtLoginPromptHandled = true
        save()

        if enable {
            _ = setLaunchAtLoginEnabled(true)
        } else {
            launchAtLoginErrorMessage = nil
        }
    }

    func completeOnboarding(
        launchAtLoginEnabled: Bool,
        notificationsEnabled: Bool,
        remindersEnabled: Bool
    ) {
        settings.onboardingCompleted = true
        settings.notificationsEnabled = notificationsEnabled
        settings.remindersEnabled = remindersEnabled
        settings.launchAtLoginPromptHandled = true

        if launchAtLoginEnabled {
            _ = setLaunchAtLoginEnabled(true)
        } else {
            settings.launchAtLoginEnabled = launchAtLoginService.currentState()
            save()
        }
    }

    func skipOnboarding() {
        completeOnboarding(
            launchAtLoginEnabled: false,
            notificationsEnabled: false,
            remindersEnabled: false
        )
    }

    func startToday(now: Date = .now) {
        let today = LocalDay(date: now, calendar: calendar)
        let normalizedStart = TimeNormalizer.roundedDownToMinute(now)

        guard activeEntryIndex() == nil else {
            return
        }

        upsertEntry(for: today, now: now) { entry in
            entry.startNewSession(at: normalizedStart, now: now)
        }
    }

    @discardableResult
    func endToday(now: Date = .now) -> StoppedWorkSession? {
        let normalizedEnd = TimeNormalizer.roundedUpToMinuteIfNeeded(now)

        guard let index = activeEntryIndex() else {
            return nil
        }

        var entry = entries[index]
        guard let stoppedSession = entry.stopActiveSession(at: normalizedEnd, now: now) else {
            return nil
        }

        if calculator.sessionDurationMinutes(for: stoppedSession, now: now) < 1 {
            entry.sessions.removeAll { $0.id == stoppedSession.id }
            if entry.hasMeaningfulContent {
                createOrUpdateEntry(entry, now: now)
            } else {
                entries.remove(at: index)
                save()
            }
            return nil
        }

        if entry.hasMeaningfulContent {
            createOrUpdateEntry(entry, now: now)
        } else {
            entries.remove(at: index)
            save()
            return nil
        }

        return StoppedWorkSession(day: entry.date, sessionID: stoppedSession.id)
    }

    func clearTodayEndTime(now: Date = .now) {
        startToday(now: now)
    }

    func undoStop(_ stoppedSession: StoppedWorkSession, now: Date = .now) {
        guard activeEntryIndex() == nil,
              let index = entries.firstIndex(where: { $0.date == stoppedSession.day }) else {
            return
        }

        var entry = entries[index]
        entry.undoStop(sessionID: stoppedSession.sessionID, now: now)
        createOrUpdateEntry(entry, now: now)
    }

    func exportStateData(format: EntryTransferFormat) throws -> Data {
        try transferService.exportData(
            state: AppState(settings: settings, entries: entries),
            format: format
        )
    }

    func duplicateImportDates(for payload: ImportedEntryPayload) -> [LocalDay] {
        let existingDays = Set(entries.map(\.date))
        return payload.entries
            .map(\.date)
            .filter { existingDays.contains($0) }
            .sorted()
    }

    @discardableResult
    func applyImportedPayload(
        _ payload: ImportedEntryPayload,
        strategy: ImportConflictStrategy
    ) -> ImportApplicationSummary {
        guard createRecoveryBackup(reason: "before-import") else {
            return ImportApplicationSummary(importedCount: 0, replacedCount: 0, skippedCount: payload.entries.count, settingsUpdated: false)
        }

        var importedCount = 0
        var replacedCount = 0
        var skippedCount = 0

        for importedEntry in payload.entries {
            let alreadyExists = entry(for: importedEntry.date) != nil

            if alreadyExists {
                switch strategy {
                case .replaceExisting:
                    createOrUpdateEntry(importedEntry)
                    importedCount += 1
                    replacedCount += 1
                case .skipExisting:
                    skippedCount += 1
                }
            } else {
                createOrUpdateEntry(importedEntry)
                importedCount += 1
            }
        }

        let settingsUpdated: Bool
        if let importedSettings = payload.settings {
            updateSettings(importedSettings)
            settingsUpdated = true
        } else {
            settingsUpdated = false
        }

        return ImportApplicationSummary(
            importedCount: importedCount,
            replacedCount: replacedCount,
            skippedCount: skippedCount,
            settingsUpdated: settingsUpdated
        )
    }

    private func save() {
        let state = AppState(settings: settings, entries: entries)

        do {
            try persistence.save(state)
        } catch {
            assertionFailure("Failed to save LoqClock state: \(error)")
        }
    }

    private func createRecoveryBackup(reason: String, now: Date = .now) -> Bool {
        do {
            _ = try backupService.createBackup(
                AppState(settings: settings, entries: entries),
                reason,
                now
            )
            recoveryErrorMessage = nil
            return true
        } catch {
            recoveryErrorMessage = "Unable to create a local recovery snapshot. The operation was cancelled to protect your data."
            return false
        }
    }

    private func activeEntryIndex() -> Int? {
        entries.firstIndex { entry in
            entry.activeSession != nil
        }
    }
}

struct StoppedWorkSession: Equatable, Sendable {
    var day: LocalDay
    var sessionID: UUID
}
