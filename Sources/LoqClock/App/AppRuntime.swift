import Foundation

/// The packaged review build deliberately uses a different identity and database.
/// Production builds cannot activate the review runtime.
@MainActor
enum AppRuntime {
    static let reviewBundleIdentifier = "com.gepluse.loqclock.review"

    static var isReview: Bool {
        #if DEBUG
        Bundle.main.bundleIdentifier == reviewBundleIdentifier
        #else
        false
        #endif
    }

    static var displayName: String { isReview ? "LoqClock Test" : "LoqClock" }

    static func makeStore() -> LoqClockStore {
        #if DEBUG
        if isReview {
            let home = FileManager.default.homeDirectoryForCurrentUser.resolvingSymlinksInPath()
            let directory = home.appending(path: "Coding", directoryHint: .isDirectory)
                .appending(path: "LoqClock-Test", directoryHint: .isDirectory)
            // Never silently redirect a review build through a symlink.
            precondition(directory.resolvingSymlinksInPath() == directory.standardizedFileURL, "Review storage must be a separate local folder.")
            return makeReviewStore(directory: directory)
        }
        #endif
        return LoqClockStore()
    }

    #if DEBUG
    static func makeReviewStore(directory: URL) -> LoqClockStore {
        LoqClockStore(
            persistence: .live(directory: directory),
            launchAtLoginService: LaunchAtLoginService(
                currentState: { false },
                setEnabled: { _ in false }
            ),
            backupService: .live(directory: directory)
        )
    }
    #endif
}
