import Foundation
import GRDB
import Testing
@testable import LoqClock

struct OfflinePrivacyTests {
    @Test
    func legacyOnlineSettingsAreIgnoredAndNeverExportedAgain() throws {
        let data = Data("""
        {
            "defaultTargetWorkDurationMinutes": 360,
            "defaultLunchDurationMinutes": 30,
            "automaticallyCheckForUpdates": true,
            "lastSuccessfulUpdateCheckAt": "2026-05-04T09:00:00Z",
            "automaticBackupsEnabled": true
        }
        """.utf8)
        let settings = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(settings.defaultTargetWorkDurationMinutes == 360)
        #expect(settings.defaultLunchDurationMinutes == 30)
        let encoded = try JSONEncoder().encode(settings)
        let json = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        #expect(!json.keys.contains("automaticallyCheckForUpdates"))
        #expect(!json.keys.contains("lastSuccessfulUpdateCheckAt"))
        #expect(!json.keys.contains("automaticBackupsEnabled"))
    }

    @Test
    func automaticRecoveryUsesPrivateDatabaseWithoutNewJSONFiles() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = LoqClockBackupService.live(directory: directory)
        #expect(try service.latestBackup() == nil)
        for i in 1...7 {
            let state = AppState(settings: AppSettings(defaultTargetWorkDurationMinutes: 400 + i, defaultLunchDurationMinutes: 60))
            _ = try service.createBackup(state, "test", Date(timeIntervalSince1970: Double(i)))
        }
        let latest = try service.latestBackup()
        let url = try #require(latest)
        #expect(url.lastPathComponent == "Recovery.sqlite")
        #expect(try service.loadBackup(url).settings.defaultTargetWorkDurationMinutes == 407)
        let database = try DatabaseQueue(path: url.path)
        let count = try database.read { try Int.fetchOne($0, sql: "SELECT count(*) FROM recovery_snapshots") }
        #expect(count == 5)
        let paths = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(!paths.contains { $0.hasSuffix(".json") })
    }

    @Test
    func legacyRecoveryFilesRemainAvailableAndUnmodified() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let legacy = directory.appending(path: "Backups")
        try FileManager.default.createDirectory(at: legacy, withIntermediateDirectories: true)
        let url = legacy.appending(path: "LoqClock-backup-test.json")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let state = AppState(settings: AppSettings(defaultTargetWorkDurationMinutes: 300, defaultLunchDurationMinutes: 20))
        let original = try encoder.encode(state)
        try original.write(to: url)
        let service = LoqClockBackupService.live(directory: directory)
        #expect(try service.latestBackup()?.standardizedFileURL.resolvingSymlinksInPath() == url.standardizedFileURL.resolvingSymlinksInPath())
        #expect(try service.loadBackup(url) == state)
        _ = try service.createBackup(AppState(), "new", .now)
        #expect(try Data(contentsOf: url) == original)
    }

    @MainActor
    @Test
    func restoringSnapshotUsesSelectedRecordBeforeCreatingRecoveryPoint() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let recovery = LoqClockBackupService.live(directory: directory)
        let savedSettings = AppSettings(defaultTargetWorkDurationMinutes: 407, defaultLunchDurationMinutes: 60)
        let currentSettings = AppSettings(defaultTargetWorkDurationMinutes: 360, defaultLunchDurationMinutes: 30)
        _ = try recovery.createBackup(AppState(settings: savedSettings), "fixture", .distantPast)
        let store = LoqClockStore(
            persistence: .memory(initialState: AppState(settings: currentSettings)),
            launchAtLoginService: .mock(),
            backupService: recovery
        )
        #expect(store.restoreLatestBackup())
        #expect(store.settings.defaultTargetWorkDurationMinutes == 407)
        let latest = try recovery.latestBackup()
        let url = try #require(latest)
        #expect(try recovery.loadBackup(url).settings.defaultTargetWorkDurationMinutes == 360)
    }

    @MainActor
    @Test
    func recoveryWriteFailureCancelsDestructiveReset() {
        let unavailable = LoqClockBackupService(
            createBackup: { _, _, _ in throw CocoaError(.fileWriteNoPermission) },
            latestBackup: { nil },
            loadBackup: { _ in AppState() }
        )
        let guarded = LoqClockStore(
            persistence: .memory(),
            calendar: Calendar(identifier: .gregorian),
            launchAtLoginService: .mock(),
            backupService: unavailable
        )
        guarded.startToday(now: Date(timeIntervalSince1970: 1_777_680_000))
        let original = guarded.entries
        guarded.resetTrackingData()
        #expect(!original.isEmpty)
        #expect(guarded.entries == original)
        #expect(guarded.recoveryErrorMessage != nil)
    }

    @MainActor
    @Test
    func trackingPersistsAcrossRealSQLiteReopen() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = try #require(utc.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 8)))
        let end = start.addingTimeInterval(9 * 3600)
        let first = LoqClockStore(persistence: .live(directory: directory), calendar: utc, launchAtLoginService: .mock(), backupService: .disabled())
        first.startToday(now: start)
        let second = LoqClockStore(persistence: .live(directory: directory), calendar: utc, launchAtLoginService: .mock(), backupService: .disabled())
        #expect(second.hasActiveSession)
        #expect(second.activeEntry?.startTime == start)
        _ = second.endToday(now: end)
        let third = LoqClockStore(persistence: .live(directory: directory), calendar: utc, launchAtLoginService: .mock(), backupService: .disabled())
        #expect(!third.hasActiveSession)
        #expect(third.entries.count == 1)
        #expect(third.entries.first?.endTime == end)
        #expect(third.calculator.totalBalanceMinutes(for: third.entries, now: end) == 0)
    }
}

#if DEBUG
@MainActor
@Test
func reviewRuntimeUsesSeparateLocalStoreAndDisablesLoginIntegration() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = AppRuntime.makeReviewStore(directory: directory)
    #expect(store.entries.isEmpty)
    #expect(!store.setLaunchAtLoginEnabled(true))
    store.startToday(now: Date(timeIntervalSince1970: 1_798_016_400))
    #expect(FileManager.default.fileExists(atPath: directory.appending(path: "LoqClock.sqlite").path))
    let reopened = AppRuntime.makeReviewStore(directory: directory)
    #expect(reopened.hasActiveSession)
    #expect(!reopened.settings.launchAtLoginEnabled)
}
#endif
