import Foundation
import GRDB

/// Recovery points are private database records, not automatically exported files.
/// Old JSON recovery files remain untouched and can still be restored explicitly.
struct LoqClockBackupService {
    var createBackup: (AppState, String, Date) throws -> URL?
    var latestBackup: () throws -> URL?
    var loadBackup: (URL) throws -> AppState

    static func live(fileManager: FileManager = .default, directory: URL? = nil) -> LoqClockBackupService {
        let root = directory ?? applicationDirectory(fileManager: fileManager)
        let databaseURL = root.appending(path: "Recovery.sqlite", directoryHint: .notDirectory)
        let legacyDirectory = root.appending(path: "Backups", directoryHint: .isDirectory)

        return LoqClockBackupService(
            createBackup: { state, reason, now in
                try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .iso8601
                let payload = try encoder.encode(state)
                let queue = try DatabaseQueue(path: databaseURL.path)
                try queue.write { db in
                    try db.create(table: "recovery_snapshots", ifNotExists: true) { table in
                        table.autoIncrementedPrimaryKey("id")
                        table.column("reason", .text).notNull()
                        table.column("created_at", .double).notNull()
                        table.column("payload", .blob).notNull()
                    }
                    try db.execute(
                        sql: "INSERT INTO recovery_snapshots (reason, created_at, payload) VALUES (?, ?, ?)",
                        arguments: [reason, now.timeIntervalSince1970, payload]
                    )
                    try db.execute(sql: """
                        DELETE FROM recovery_snapshots
                        WHERE id NOT IN (SELECT id FROM recovery_snapshots ORDER BY id DESC LIMIT 5)
                        """)
                }
                return databaseURL
            },
            latestBackup: {
                if fileManager.fileExists(atPath: databaseURL.path) {
                    let queue = try DatabaseQueue(path: databaseURL.path)
                    let hasSnapshot = try queue.read { db in
                        try Int.fetchOne(db, sql: "SELECT 1 FROM recovery_snapshots ORDER BY id DESC LIMIT 1") != nil
                    }
                    if hasSnapshot { return databaseURL }
                }
                return try legacyBackups(in: legacyDirectory, fileManager: fileManager).first
            },
            loadBackup: { url in
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                let payload: Data
                if url.standardizedFileURL.resolvingSymlinksInPath() == databaseURL.standardizedFileURL.resolvingSymlinksInPath() {
                    let queue = try DatabaseQueue(path: databaseURL.path)
                    guard let saved = try queue.read({ db in
                        try Data.fetchOne(db, sql: "SELECT payload FROM recovery_snapshots ORDER BY id DESC LIMIT 1")
                    }) else {
                        throw CocoaError(.fileReadNoSuchFile)
                    }
                    payload = saved
                } else {
                    // Read-only compatibility with older recovery files.
                    payload = try Data(contentsOf: url)
                }
                return try decoder.decode(AppState.self, from: payload)
            }
        )
    }

    static func disabled() -> LoqClockBackupService {
        LoqClockBackupService(
            createBackup: { _, _, _ in nil },
            latestBackup: { nil },
            loadBackup: { _ in AppState() }
        )
    }

    private static func applicationDirectory(fileManager: FileManager) -> URL {
        let baseURL = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser
        return baseURL.appending(path: "LoqClock", directoryHint: .isDirectory)
    }

    private static func legacyBackups(in directory: URL, fileManager: FileManager) throws -> [URL] {
        guard fileManager.fileExists(atPath: directory.path) else { return [] }
        return try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension == "json" && $0.lastPathComponent.hasPrefix("LoqClock-backup-") }
        .sorted { lhs, rhs in
            let lhsDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let rhsDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return lhsDate > rhsDate
        }
    }
}
