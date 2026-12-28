import Foundation
import Testing
@testable import LoqClock

struct LaunchAtLoginServiceTests {
    @Test
    func detectsPackagedAppBundleURLs() {
        #expect(LaunchAtLoginService.isAppBundleURL(URL(fileURLWithPath: "/Applications/LoqClock.app")))
        #expect(LaunchAtLoginService.isAppBundleURL(URL(fileURLWithPath: "/Users/example/LoqClock.app")))
    }

    @Test
    func rejectsRawExecutableURLsForLaunchAtLoginRegistration() {
        #expect(!LaunchAtLoginService.isAppBundleURL(URL(fileURLWithPath: "/Users/example/Coding/LoqClock/.build/debug/LoqClock")))
        #expect(!LaunchAtLoginService.isAppBundleURL(URL(fileURLWithPath: "/usr/local/bin/LoqClock")))
    }
}
