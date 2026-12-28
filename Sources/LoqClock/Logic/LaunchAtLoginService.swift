import Foundation
import ServiceManagement

enum LaunchAtLoginError: LocalizedError {
    case registrationFailed(String)
    case unsupportedRuntime

    var errorDescription: String? {
        switch self {
        case .registrationFailed(let message):
            return message
        case .unsupportedRuntime:
            return "Launch at login is only available from the packaged LoqClock app, not from a debug command-line build."
        }
    }
}

struct LaunchAtLoginService {
    let currentState: () -> Bool
    let setEnabled: (Bool) throws -> Bool

    static func live() -> LaunchAtLoginService {
        LaunchAtLoginService(
            currentState: {
                if !isRunningFromAppBundle {
                    unregisterMainAppIfNeeded()
                    return false
                }

                return SMAppService.mainApp.status == .enabled
            },
            setEnabled: { enabled in
                if enabled && !isRunningFromAppBundle {
                    throw LaunchAtLoginError.unsupportedRuntime
                }

                do {
                    if enabled {
                        try SMAppService.mainApp.register()
                    } else if SMAppService.mainApp.status != .notRegistered {
                        try SMAppService.mainApp.unregister()
                    }
                } catch {
                    throw LaunchAtLoginError.registrationFailed(error.localizedDescription)
                }

                return SMAppService.mainApp.status == .enabled
            }
        )
    }

    static var isRunningFromAppBundle: Bool {
        isAppBundleURL(Bundle.main.bundleURL)
    }

    static func isAppBundleURL(_ url: URL) -> Bool {
        url.pathExtension == "app"
    }

    private static func unregisterMainAppIfNeeded() {
        guard SMAppService.mainApp.status != .notRegistered else {
            return
        }

        try? SMAppService.mainApp.unregister()
    }
}
