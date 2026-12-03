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
    func testDefaultAndSwappedLayout() {
        XCTAssertEqual(ShortcutRouter.logicalFlags(.maskCommand, swapped: false), .maskCommand)
        XCTAssertEqual(ShortcutRouter.logicalFlags(.maskControl, swapped: true), .maskCommand)
        XCTAssertEqual(ShortcutRouter.logicalFlags(.maskCommand, swapped: true), .maskControl)
        XCTAssertEqual(ShortcutRouter.logicalFlags([.maskControl, .maskShift], swapped: true), [.maskCommand, .maskShift])
        XCTAssertEqual(ShortcutRouter.logicalFlags([.maskCommand, .maskControl, .maskAlternate], swapped: true), [.maskCommand, .maskControl, .maskAlternate])
        let win = ShortcutRouter.logicalFlags([.maskControl, .maskShift], swapped: true)
        XCTAssertEqual(ShortcutRouter.globalRoute(key: 1, flags: win)?.flags, [.maskCommand, .maskControl, .maskShift])
        let ctrl = ShortcutRouter.logicalFlags(.maskCommand, swapped: true)
        XCTAssertEqual(ShortcutRouter.route(key: 8, flags: ctrl, bundle: "com.apple.finder")?.flags, .maskCommand)
        XCTAssertNil(ShortcutRouter.route(key: 8, flags: ctrl, bundle: "com.apple.Terminal"))
    }
    func testRepeatRequiresOriginalModifiers() {
        XCTAssertTrue(ShortcutRouter.permitsRepeat(repeatable: true, original: .maskControl, current: .maskControl))
        XCTAssertFalse(ShortcutRouter.permitsRepeat(repeatable: true, original: .maskControl, current: []))
        XCTAssertFalse(ShortcutRouter.permitsRepeat(repeatable: true, original: .maskControl, current: [.maskControl, .maskShift]))
        XCTAssertFalse(ShortcutRouter.permitsRepeat(repeatable: false, original: .maskControl, current: .maskControl))
    }

    func testOneShotRoutes() {
        XCTAssertEqual(ShortcutRouter.globalRoute(key: 37, flags: .maskCommand)?.repeats, false)
        XCTAssertEqual(ShortcutRouter.route(key: 45, flags: [.maskControl, .maskShift], bundle: "com.apple.finder")?.repeats, false)
        XCTAssertEqual(ShortcutRouter.route(key: 123, flags: .maskControl, bundle: "com.apple.TextEdit")?.repeats, true)
        XCTAssertEqual(ShortcutRouter.route(key: 13, flags: .maskControl, bundle: "com.apple.Safari")?.repeats, false)
        XCTAssertEqual(ShortcutRouter.route(key: 17, flags: [.maskControl, .maskShift], bundle: "com.google.Chrome")?.repeats, false)
        XCTAssertEqual(ShortcutRouter.route(key: 24, flags: .maskControl, bundle: "org.mozilla.firefox")?.repeats, true)
    }

    func testGlobalScreenshotDoesNotRequireApplication() {
        let action = ShortcutRouter.globalRoute(key: 1, flags: [.maskCommand, .maskShift])
        XCTAssertEqual(action?.key, 21)
        XCTAssertEqual(action?.repeats, false)
        XCTAssertEqual(action?.flags, [.maskCommand, .maskControl, .maskShift])
    }
}
