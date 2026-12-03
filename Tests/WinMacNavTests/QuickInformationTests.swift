import XCTest
import Foundation
@testable import WinMacNav

final class QuickInformationTests: XCTestCase {
    func testAvailableMemoryAndBounds() throws {
        let memory = try XCTUnwrap(QuickInformation.Memory.estimate(total: 100, pageSize: 1,
            anonymous: 60, wired: 10, compressed: 10, purgeable: 5))
        XCTAssertEqual(memory.available, 25)
        XCTAssertEqual(memory.level, .normal)
        XCTAssertEqual(QuickInformation.Memory.estimate(total: 100, pageSize: 1,
            anonymous: 200, wired: 0, compressed: 0, purgeable: 0)?.available, 0)
        XCTAssertEqual(QuickInformation.Memory.estimate(total: 100, pageSize: 1,
            anonymous: 0, wired: 0, compressed: 0, purgeable: 200)?.available, 100)
        XCTAssertNil(QuickInformation.Memory.estimate(total: 0, pageSize: 1,
            anonymous: 0, wired: 0, compressed: 0, purgeable: 0))
    }

    func testPressureCanEscalateCapacityColor() {
        XCTAssertEqual(QuickInformation.memoryLevel(.normal, pressure: .warning), .warning)
        XCTAssertEqual(QuickInformation.memoryLevel(.normal, pressure: .critical), .critical)
        XCTAssertEqual(QuickInformation.memoryLevel(.critical, pressure: .normal), .critical)
        XCTAssertEqual(QuickInformation.memoryLevel(nil, pressure: .normal), .unavailable)
    }

    func testHysteresis() {
        XCTAssertEqual(QuickInformation.Memory(available: 11, total: 100).level(previous: .critical), .critical)
        XCTAssertEqual(QuickInformation.Memory(available: 12, total: 100).level(previous: .critical), .warning)
        XCTAssertEqual(QuickInformation.Memory(available: 21, total: 100).level(previous: .warning), .warning)
        XCTAssertEqual(QuickInformation.Memory(available: 22, total: 100).level(previous: .warning), .normal)
        XCTAssertEqual(QuickInformation.temperatureLevel(89, thermal: .nominal, previous: .critical), .critical)
        XCTAssertEqual(QuickInformation.temperatureLevel(87, thermal: .nominal, previous: .critical), .warning)
        XCTAssertEqual(QuickInformation.temperatureLevel(74, thermal: .nominal, previous: .warning), .warning)
        XCTAssertEqual(QuickInformation.temperatureLevel(72, thermal: .nominal, previous: .warning), .normal)
    }

    func testIndicatorComparesRoundedValueAndLevel() {
        typealias Indicator = QuickInformation.Indicator
        let first = Indicator(level: .normal, value: 47.1)
        XCTAssertEqual(first, Indicator(level: .normal, value: 47.4))
        XCTAssertNotEqual(first, Indicator(level: .normal, value: 48))
        XCTAssertNotEqual(first, Indicator(level: .warning, value: 47.1))
        XCTAssertNotEqual(first, Indicator(level: .normal, value: nil))
        XCTAssertEqual(Indicator(level: .normal, value: 6.21, scale: 10),
                       Indicator(level: .normal, value: 6.24, scale: 10))
        XCTAssertNotEqual(Indicator(level: .normal, value: 6.21, scale: 10),
                          Indicator(level: .normal, value: 6.31, scale: 10))
        XCTAssertEqual(Indicator(level: .unavailable, value: .nan),
                       Indicator(level: .unavailable, value: nil))
    }

    func testColorBoundaries() {
        XCTAssertEqual(QuickInformation.Memory(available: 20, total: 100).level, .normal)
        XCTAssertEqual(QuickInformation.Memory(available: 10, total: 100).level, .warning)
        XCTAssertEqual(QuickInformation.Memory(available: 9, total: 100).level, .critical)
        XCTAssertEqual(QuickInformation.temperatureLevel(74, thermal: .nominal), .normal)
        XCTAssertEqual(QuickInformation.temperatureLevel(75, thermal: .nominal), .warning)
        XCTAssertEqual(QuickInformation.temperatureLevel(90, thermal: .nominal), .critical)
        XCTAssertEqual(QuickInformation.temperatureLevel(nil, thermal: .nominal), .unavailable)
        XCTAssertEqual(QuickInformation.temperatureLevel(nil, thermal: .critical), .critical)
    }
}
