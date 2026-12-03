import XCTest
@testable import WinMacNav

final class WindowSwitcherTests: XCTestCase {
    func testSelectionWhenFocusedWindowWasOmitted() {
        XCTAssertEqual(WindowSwitcher.selectionIndex(offset: 1, count: 5, frontIndex: nil), 0)
        XCTAssertEqual(WindowSwitcher.selectionIndex(offset: -1, count: 5, frontIndex: nil), 4)
        XCTAssertEqual(WindowSwitcher.selectionIndex(offset: 1, count: 5, frontIndex: 2), 3)
        XCTAssertEqual(WindowSwitcher.selectionIndex(offset: -1, count: 5, frontIndex: 0), 4)
    }

    func testForwardAndReverseOffsets() {
        XCTAssertEqual(WindowSwitcher.wrappedIndex(1, count: 5), 1)
        XCTAssertEqual(WindowSwitcher.wrappedIndex(-1, count: 5), 4)
        XCTAssertEqual(WindowSwitcher.wrappedIndex(7, count: 5), 2)
        XCTAssertEqual(WindowSwitcher.wrappedIndex(-7, count: 5), 3)
        XCTAssertEqual(WindowSwitcher.wrappedIndex(0, count: 5), 0)
        XCTAssertEqual(WindowSwitcher.wrappedIndex(1, count: 1), 0)
        XCTAssertEqual(WindowSwitcher.wrappedIndex(-1, count: 0), 0)
    }
}
