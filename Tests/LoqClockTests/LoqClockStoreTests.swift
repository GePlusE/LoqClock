import Foundation
import Testing
@testable import LoqClock

@MainActor
struct LoqClockStoreTests {
    @Test
    func defaultsLoadWhenNoStateExists() {
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )

        #expect(store.settings == .default)
        #expect(store.entries.isEmpty)
    }

    @Test
    func createUpdateAndDeleteEntryRoundTrips() {
        let persistence = LoqClockPersistence.memory()
        let store = LoqClockStore(
            persistence: persistence,
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )
        let day = LocalDay(year: 2026, month: 5, day: 4)

        var entry = store.ensureEntry(for: day, now: referenceDate)
        entry.startTime = referenceDate
        entry.endTime = referenceDate.addingTimeInterval(8 * 60 * 60)
        entry.targetWorkDurationMinutes = 240
        entry.lunchDurationMinutes = 15
        store.createOrUpdateEntry(entry, now: referenceDate)

        let reloaded = LoqClockStore(
            persistence: persistence,
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )

        #expect(reloaded.entry(for: day)?.targetWorkDurationMinutes == 240)
        #expect(reloaded.entry(for: day)?.lunchDurationMinutes == 15)

        reloaded.deleteEntry(for: day)

        let afterDelete = LoqClockStore(
            persistence: persistence,
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )

        #expect(afterDelete.entry(for: day) == nil)
    }

    @Test
    func updatingSettingsPersistsDefaults() {
        let persistence = LoqClockPersistence.memory()
        let store = LoqClockStore(
            persistence: persistence,
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )

        store.updateSettings(
            AppSettings(
                defaultTargetWorkDurationMinutes: 360,
                defaultLunchDurationMinutes: 30,
                launchAtLoginEnabled: false,
                launchAtLoginPromptHandled: false
            )
        )

        let reloaded = LoqClockStore(
            persistence: persistence,
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )

        #expect(reloaded.settings.defaultTargetWorkDurationMinutes == 360)
        #expect(reloaded.settings.defaultLunchDurationMinutes == 30)
    }

    @Test
    func editingOneDaysBreakDoesNotChangeDefaultOrRecordedSessions() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let day = LocalDay(year: 2026, month: 5, day: 4)
        let next = LocalDay(year: 2026, month: 5, day: 5)
        let store = LoqClockStore(persistence: .live(directory: folder), calendar: testCalendar, launchAtLoginService: .mock(), backupService: .disabled())
        store.updateSettings(AppSettings(defaultTargetWorkDurationMinutes: 480, defaultLunchDurationMinutes: 60))
        let first = WorkSession(assignedWorkDayDate: day, startTimestamp: referenceDate, endTimestamp: referenceDate.addingTimeInterval(3 * 3600))
        let second = WorkSession(assignedWorkDayDate: day, startTimestamp: referenceDate.addingTimeInterval(3 * 3600 + 15 * 60), endTimestamp: nil)
        store.createOrUpdateEntry(WorkDayEntry(date: day, targetWorkDurationMinutes: 480, lunchDurationMinutes: 60, sessions: [first, second]))
        store.upsertEntry(for: day) { $0.lunchDurationMinutes = 45 }
        let reopened = LoqClockStore(persistence: .live(directory: folder), calendar: testCalendar, launchAtLoginService: .mock(), backupService: .disabled())
        #expect(reopened.entry(for: day)?.lunchDurationMinutes == 45)
        #expect(reopened.entry(for: day)?.sessions.map(\.id) == [first.id, second.id])
        #expect(reopened.settings.defaultLunchDurationMinutes == 60)
        #expect(reopened.ensureEntry(for: next).lunchDurationMinutes == 60)
    }

    @Test
    func newEntriesUseCurrentSettingsAsPrefill() {
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )
        let day = LocalDay(year: 2026, month: 5, day: 7)

        store.updateSettings(
            AppSettings(
                defaultTargetWorkDurationMinutes: 300,
                defaultLunchDurationMinutes: 45,
                launchAtLoginEnabled: false,
                launchAtLoginPromptHandled: false
            )
        )

        let entry = store.ensureEntry(for: day, now: referenceDate)

        #expect(entry.targetWorkDurationMinutes == 300)
        #expect(entry.lunchDurationMinutes == 45)
    }

    @Test
    func perDayOverridesFeedIntoCalculations() {
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )
        let day = LocalDay(year: 2026, month: 5, day: 8)

        store.upsertEntry(for: day, now: referenceDate) { entry in
            entry.startTime = referenceDate
            entry.endTime = referenceDate.addingTimeInterval(4 * 60 * 60)
            entry.targetWorkDurationMinutes = 240
            entry.lunchDurationMinutes = 0
        }

        let savedEntry = store.entry(for: day)

        #expect(savedEntry?.targetWorkDurationMinutes == 240)
        #expect(savedEntry?.lunchDurationMinutes == 0)
        #expect(savedEntry.map { store.calculator.dailyBalanceMinutes(for: $0) } == 0)
    }

    @Test
    func notesAreSanitizedBeforeSaving() {
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )
        let day = LocalDay(year: 2026, month: 5, day: 8)
        let longNote = String(repeating: "a", count: 150)

        store.createOrUpdateEntry(
            WorkDayEntry(
                date: day,
                targetWorkDurationMinutes: 480,
                lunchDurationMinutes: 60,
                notes: "First line\n\(longNote)"
            ),
            now: referenceDate
        )

        #expect(store.entry(for: day)?.notes?.contains("\n") == false)
        #expect(store.entry(for: day)?.notes?.filter(\.isLetter).count == WorkDayNote.maxCountedCharacters)
    }

    @Test
    func startAndEndTodayActionsPersistSessionState() {
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )
        let start = referenceDate
        let end = referenceDate.addingTimeInterval(8 * 60 * 60)
        let day = LocalDay(date: start, calendar: testCalendar)

        store.startToday(now: start)

        #expect(store.entry(for: day)?.startTime == start)
        #expect(store.entry(for: day)?.endTime == nil)

        store.endToday(now: end)

        #expect(store.entry(for: day)?.endTime == end)

        store.clearTodayEndTime(now: end)

        #expect(store.entry(for: day)?.endTime == nil)
        #expect(store.entry(for: day)?.sessions.count == 2)
        #expect(store.entry(for: day)?.sessions.filter { $0.endTimestamp == nil }.count == 1)
    }

    @Test
    func startAndEndActionsNormalizeMinutesAndDiscardZeroMinuteSessions() {
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )
        let start = Date(timeIntervalSince1970: 1_777_680_030)
        let stop = Date(timeIntervalSince1970: 1_777_680_031)
        let day = LocalDay(date: start, calendar: testCalendar)

        store.startToday(now: start)
        store.endToday(now: stop)

        #expect(store.entry(for: day)?.sessions.count == 1)
        #expect(store.entry(for: day)?.sessions.first?.startTimestamp == Date(timeIntervalSince1970: 1_777_680_000))
        #expect(store.entry(for: day)?.sessions.first?.endTimestamp == Date(timeIntervalSince1970: 1_777_680_060))
    }

    @Test
    func accidentalStartStopWithinSameNormalizedMinuteIsDiscarded() {
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )
        let start = Date(timeIntervalSince1970: 1_777_680_000)
        let stop = Date(timeIntervalSince1970: 1_777_680_000)
        let day = LocalDay(date: start, calendar: testCalendar)

        store.startToday(now: start)
        store.endToday(now: stop)

        #expect(store.entry(for: day) == nil)
    }

    @Test
    func startingWorkDoesNotCreateSecondActiveSession() {
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )
        let start = referenceDate
        let later = referenceDate.addingTimeInterval(30 * 60)
        let day = LocalDay(date: start, calendar: testCalendar)

        store.startToday(now: start)
        store.startToday(now: later)

        #expect(store.entry(for: day)?.sessions.count == 1)
        #expect(store.entry(for: day)?.sessions.filter { $0.endTimestamp == nil }.count == 1)
    }

    @Test
    func stoppedSessionCanBeUndoneWithoutCreatingAnotherActiveSession() {
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )
        let day = LocalDay(date: referenceDate, calendar: testCalendar)

        store.startToday(now: referenceDate)
        let stoppedSession = store.endToday(now: referenceDate.addingTimeInterval(60 * 60))

        #expect(store.hasActiveSession == false)

        if let stoppedSession {
            store.undoStop(stoppedSession, now: referenceDate.addingTimeInterval(61 * 60))
        }

        #expect(store.hasActiveSession == true)
        #expect(store.entry(for: day)?.sessions.count == 1)
        #expect(store.entry(for: day)?.sessions.first?.endTimestamp == nil)
    }

    @Test
    func importConflictStrategyCanReplaceOrSkipExistingDates() {
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )
        let day = LocalDay(year: 2026, month: 5, day: 9)

        store.createOrUpdateEntry(
            WorkDayEntry(
                date: day,
                startTime: referenceDate,
                endTime: referenceDate.addingTimeInterval(8 * 60 * 60),
                targetWorkDurationMinutes: 480,
                lunchDurationMinutes: 60,
                notes: "Original"
            ),
            now: referenceDate
        )

        let imported = ImportedEntryPayload(
            settings: nil,
            entries: [
                WorkDayEntry(
                    date: day,
                    startTime: referenceDate,
                    endTime: referenceDate.addingTimeInterval(4 * 60 * 60),
                    targetWorkDurationMinutes: 240,
                    lunchDurationMinutes: 0,
                    notes: "Imported"
                )
            ]
        )

        let skipSummary = store.applyImportedPayload(imported, strategy: .skipExisting)
        #expect(skipSummary.importedCount == 0)
        #expect(skipSummary.skippedCount == 1)
        #expect(store.entry(for: day)?.notes == "Original")

        let replaceSummary = store.applyImportedPayload(imported, strategy: .replaceExisting)
        #expect(replaceSummary.importedCount == 1)
        #expect(replaceSummary.replacedCount == 1)
        #expect(store.entry(for: day)?.notes == "Imported")
        #expect(store.entry(for: day)?.targetWorkDurationMinutes == 240)
    }

    @Test
    func deletingEntryCreatesRecoveryBackup() {
        let backupRecorder = BackupRecorder()
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: backupRecorder.service
        )
        let day = LocalDay(year: 2026, month: 5, day: 9)

        store.createOrUpdateEntry(
            WorkDayEntry(
                date: day,
                startTime: referenceDate,
                endTime: referenceDate.addingTimeInterval(8 * 60 * 60),
                targetWorkDurationMinutes: 480,
                lunchDurationMinutes: 60
            ),
            now: referenceDate
        )

        store.deleteEntry(for: day)

        #expect(backupRecorder.reasons == ["delete-2026-05-09"])
    }

    @Test
    func importingPayloadCreatesRecoveryBackup() {
        let backupRecorder = BackupRecorder()
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: backupRecorder.service
        )
        let day = LocalDay(year: 2026, month: 5, day: 9)

        _ = store.applyImportedPayload(
            ImportedEntryPayload(
                settings: nil,
                entries: [
                    WorkDayEntry(
                        date: day,
                        startTime: referenceDate,
                        endTime: referenceDate.addingTimeInterval(8 * 60 * 60),
                        targetWorkDurationMinutes: 480,
                        lunchDurationMinutes: 60
                    )
                ]
            ),
            strategy: .replaceExisting
        )

        #expect(backupRecorder.reasons == ["before-import"])
    }

    @Test
    func resetTrackingDataCreatesBackupAndClearsEntries() {
        let backupRecorder = BackupRecorder()
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: backupRecorder.service
        )
        let day = LocalDay(year: 2026, month: 5, day: 9)

        store.createOrUpdateEntry(
            WorkDayEntry(
                date: day,
                startTime: referenceDate,
                endTime: referenceDate.addingTimeInterval(8 * 60 * 60),
                targetWorkDurationMinutes: 480,
                lunchDurationMinutes: 60
            ),
            now: referenceDate
        )

        store.resetTrackingData(now: referenceDate)

        #expect(store.entries.isEmpty)
        #expect(backupRecorder.reasons == ["reset-tracking-data"])
    }

    @Test
    func loadingDemoHistoryCreatesBackupAndValidEntries() {
        let backupRecorder = BackupRecorder()
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: backupRecorder.service
        )
        let validator = WorkDayEntryValidator(calendar: testCalendar)

        store.loadDemoHistory(now: referenceDate)

        #expect(store.entries.isEmpty == false)
        #expect(backupRecorder.reasons == ["load-demo-history"])
        #expect(store.entries == store.entries.sorted { $0.date < $1.date })
        #expect(store.entries.contains { $0.additionalBreaks.isEmpty == false })
        #expect(store.entries.contains { $0.notes != nil })
        #expect(store.entries.allSatisfy { validator.primaryReviewIssue(for: $0, now: referenceDate) == nil })
    }

    @Test
    func resetEverythingCreatesBackupAndRestoresDefaults() {
        let backupRecorder = BackupRecorder()
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: backupRecorder.service
        )

        store.updateSettings(
            AppSettings(
                defaultTargetWorkDurationMinutes: 300,
                defaultLunchDurationMinutes: 30
            )
        )
        _ = store.ensureEntry(for: LocalDay(year: 2026, month: 5, day: 9), now: referenceDate)

        store.resetEverything(now: referenceDate)

        #expect(store.entries.isEmpty)
        #expect(store.settings.defaultTargetWorkDurationMinutes == AppSettings.default.defaultTargetWorkDurationMinutes)
        #expect(backupRecorder.reasons == ["reset-everything"])
    }

    @Test
    func completingOnboardingPersistsChoices() {
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )

        store.completeOnboarding(
            launchAtLoginEnabled: false,
            notificationsEnabled: true,
            remindersEnabled: true
        )

        #expect(store.settings.onboardingCompleted == true)
        #expect(store.settings.notificationsEnabled == true)
        #expect(store.settings.remindersEnabled == true)
        #expect(store.settings.launchAtLoginPromptHandled == true)
    }

    @Test
    func skippingOnboardingDisablesOptionalChoices() {
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )

        store.skipOnboarding()

        #expect(store.settings.onboardingCompleted == true)
        #expect(store.settings.notificationsEnabled == false)
        #expect(store.settings.remindersEnabled == false)
    }

    @Test
    func restoreLatestBackupCreatesRecoveryBackupAndLoadsState() {
        let restoredDay = LocalDay(year: 2026, month: 5, day: 10)
        let backupRecorder = BackupRecorder(
            latestBackupURL: URL(fileURLWithPath: "/tmp/loqclock-test-backup.json"),
            restoredState: AppState(
                settings: AppSettings(
                    defaultTargetWorkDurationMinutes: 300,
                    defaultLunchDurationMinutes: 30
                ),
                entries: [
                    WorkDayEntry(
                        date: restoredDay,
                        startTime: referenceDate,
                        endTime: referenceDate.addingTimeInterval(5 * 60 * 60),
                        targetWorkDurationMinutes: 300,
                        lunchDurationMinutes: 30
                    )
                ]
            )
        )
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: backupRecorder.service
        )

        let restored = store.restoreLatestBackup(now: referenceDate)

        #expect(restored == true)
        #expect(store.settings.defaultTargetWorkDurationMinutes == 300)
        #expect(store.entry(for: restoredDay) != nil)
        #expect(backupRecorder.reasons == ["before-restore"])
    }

    @Test
    func restoreLatestBackupReturnsFalseWhenNoBackupExists() {
        let backupRecorder = BackupRecorder()
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: backupRecorder.service
        )

        let restored = store.restoreLatestBackup(now: referenceDate)

        #expect(restored == false)
        #expect(backupRecorder.reasons.isEmpty)
    }

    @Test
    func launchAtLoginPromptAppearsAfterMeaningfulUseAndCanBeHandled() {
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(),
            backupService: .disabled()
        )

        #expect(store.shouldShowLaunchAtLoginPrompt == false)

        _ = store.ensureEntry(for: LocalDay(year: 2026, month: 5, day: 4), now: referenceDate)

        #expect(store.shouldShowLaunchAtLoginPrompt == true)

        store.handleLaunchAtLoginPrompt(enable: false)

        #expect(store.shouldShowLaunchAtLoginPrompt == false)
        #expect(store.settings.launchAtLoginPromptHandled == true)
    }

    @Test
    func launchAtLoginToggleTracksActualOutcome() {
        let store = LoqClockStore(
            persistence: .memory(),
            calendar: testCalendar,
            launchAtLoginService: .mock(initiallyEnabled: false)
        )

        let enabled = store.setLaunchAtLoginEnabled(true)

        #expect(enabled == true)
        #expect(store.settings.launchAtLoginEnabled == true)
        #expect(store.launchAtLoginErrorMessage == nil)
    }


}

private let testCalendar = Calendar(identifier: .gregorian)
private let referenceDate = Date(timeIntervalSince1970: 1_777_680_000)

extension LaunchAtLoginService {
    static func mock(
        initiallyEnabled: Bool = false,
        failOnSet: Bool = false
    ) -> LaunchAtLoginService {
        final class Storage {
            var enabled: Bool

            init(enabled: Bool) {
                self.enabled = enabled
            }
        }

        let storage = Storage(enabled: initiallyEnabled)

        return LaunchAtLoginService(
            currentState: { storage.enabled },
            setEnabled: { enabled in
                if failOnSet {
                    throw LaunchAtLoginError.registrationFailed("Mock launch-at-login failure.")
                }

                storage.enabled = enabled
                return storage.enabled
            }
        )
    }
}

@MainActor
private final class BackupRecorder {
    var reasons: [String] = []
    var latestBackupURL: URL?
    var restoredState: AppState

    init(
        latestBackupURL: URL? = nil,
        restoredState: AppState = AppState()
    ) {
        self.latestBackupURL = latestBackupURL
        self.restoredState = restoredState
    }

    var service: LoqClockBackupService {
        LoqClockBackupService(
            createBackup: { _, reason, _ in
                self.reasons.append(reason)
                return nil
            },
            latestBackup: {
                self.latestBackupURL
            },
            loadBackup: { _ in
                self.restoredState
            }
        )
    }
}
