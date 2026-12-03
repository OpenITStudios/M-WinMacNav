import XCTest
import ApplicationServices
@testable import WinMacNav

final class ShortcutRouterTests: XCTestCase {
    func testContextFastPathDoesNotRejectExistingRoutes() {
        let modifiers: [CGEventFlags] = [.maskControl, .maskCommand, .maskAlternate, .maskShift]
        let bundles = ShortcutRouter.gui.union(ShortcutRouter.browsers).union(["com.apple.TextEdit"])
        for bits in 0..<16 {
            var flags: CGEventFlags = []
            for (index, modifier) in modifiers.enumerated() where bits & (1 << index) != 0 {
                flags.insert(modifier)
            }
            for key in Int64(0)...Int64(127) {
                for bundle in bundles {
                    if ShortcutRouter.route(key: key, flags: flags, bundle: bundle) != nil {
                        XCTAssertTrue(ShortcutRouter.requiresContext(key: key, flags: flags), "\(bundle): \(key), \(flags.rawValue)")
                    }
                }
            }
        }
    }
    func testFinderFocusCandidatesReachLiveCheck() {
        for key in [36, 51, 117, 120] as [Int64] {
            XCTAssertTrue(ShortcutRouter.requiresContext(key: key, flags: []))
        }
        XCTAssertTrue(ShortcutRouter.requiresContext(key: 9, flags: [.maskControl, .maskShift]))
    }
    func testOrdinaryTypingAndUnknownContextPassThrough() {
        XCTAssertFalse(ShortcutRouter.requiresContext(key: 0, flags: []))
        XCTAssertFalse(ShortcutRouter.requiresContext(key: 0, flags: .maskShift))
        XCTAssertNil(ShortcutRouter.route(key: 8, flags: .maskControl, bundle: "com.apple.Terminal"))
        XCTAssertNil(ShortcutRouter.route(key: 8, flags: .maskControl, bundle: nil))
    }
    func testGlobalScreenshotDoesNotRequireApplication() {
        let action = ShortcutRouter.globalRoute(key: 1, flags: [.maskCommand, .maskShift])
        XCTAssertEqual(action?.key, 21)
        XCTAssertEqual(action?.flags, [.maskCommand, .maskControl, .maskShift])
    }
}
