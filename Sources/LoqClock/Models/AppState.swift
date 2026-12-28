import Foundation

struct AppState: Codable, Equatable, Sendable {
    var settings: AppSettings
    var entries: [WorkDayEntry]

    init(
        settings: AppSettings = .default,
        entries: [WorkDayEntry] = []
    ) {
        self.settings = settings
        self.entries = entries
    }
}
