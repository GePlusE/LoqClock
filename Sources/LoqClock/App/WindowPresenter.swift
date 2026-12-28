import AppKit

/// Opening a SwiftUI scene from an accessory app does not guarantee that the
/// new window becomes frontmost or moves to the currently active Space.
@MainActor
enum WindowPresenter {
    enum Destination: String, CaseIterable {
        case history, analytics, settings, about

        var title: String {
            switch self {
            case .history: "History"
            case .analytics: "Analytics"
            case .settings: "Settings"
            case .about: "About LoqClock"
            }
        }
    }

    static func show(_ destination: Destination, open: (String) -> Void) {
        open(destination.rawValue)
        NSApp.activate()

        // The scene is created asynchronously by SwiftUI. Make the *specific*
        // window key after that transaction, never another app's window.
        Task { @MainActor in
            for _ in 0..<10 {
                try? await Task.sleep(for: .milliseconds(50))
                if let target = NSApp.windows.first(where: { $0.title == destination.title }) {
                    target.collectionBehavior.remove(.canJoinAllSpaces)
                    target.collectionBehavior.insert(.moveToActiveSpace)
                    NSApp.activate()
                    target.makeKeyAndOrderFront(nil)
                    target.orderFrontRegardless()
                    return
                }
            }
        }
    }
}
