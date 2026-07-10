import XCTest
@testable import CodexPetEnergyBars

final class EnergyModelTests: XCTestCase {
    func testFiveEnergyBands() {
        XCTAssertEqual(EnergyLevel(remainingPercent: 100), .energized)
        XCTAssertEqual(EnergyLevel(remainingPercent: 80), .energized)
        XCTAssertEqual(EnergyLevel(remainingPercent: 79.9), .steady)
        XCTAssertEqual(EnergyLevel(remainingPercent: 60), .steady)
        XCTAssertEqual(EnergyLevel(remainingPercent: 40), .tired)
        XCTAssertEqual(EnergyLevel(remainingPercent: 20), .drained)
        XCTAssertEqual(EnergyLevel(remainingPercent: 19.9), .exhausted)
        XCTAssertEqual(EnergyLevel(remainingPercent: 0), .exhausted)
    }

    func testParserMapsShortAndLongWindows() throws {
        let response: [String: Any] = [
            "result": ["rateLimits": [
                "primary": ["usedPercent": 11, "windowDurationMins": 300, "resetsAt": 1234],
                "secondary": ["usedPercent": 61, "windowDurationMins": 10080, "resetsAt": 5678]
            ]]
        ]
        let snapshot = try QuotaParser.snapshot(from: response, now: Date(timeIntervalSince1970: 10))
        XCTAssertEqual(snapshot.fiveHour.remainingPercent, 89)
        XCTAssertEqual(snapshot.weekly.remainingPercent, 39)
        XCTAssertEqual(snapshot.energyLevel, .energized)
    }

    func testOverlayGeometryKeepsPetAligned() {
        let anchor = PetAnchor(
            x: 1236, y: 492, width: 113, height: 123,
            displayX: 0, displayY: 0, displayWidth: 1470, displayHeight: 956
        )
        let frame = OverlayGeometry.panelFrame(for: anchor)
        XCTAssertEqual(frame.origin.x, 1232)
        XCTAssertEqual(frame.origin.y, 341)
        XCTAssertEqual(frame.width, 121)
        XCTAssertEqual(frame.height, 151)
    }

    func testRejectsOlderRateLimitWindow() {
        let current = QuotaSnapshot(
            fiveHour: QuotaWindow(usedPercent: 40, windowDurationMins: 300, resetsAt: 200),
            weekly: QuotaWindow(usedPercent: 60, windowDurationMins: 10080, resetsAt: 500),
            fetchedAt: Date()
        )
        let stale = QuotaSnapshot(
            fiveHour: QuotaWindow(usedPercent: 10, windowDurationMins: 300, resetsAt: 100),
            weekly: QuotaWindow(usedPercent: 10, windowDurationMins: 10080, resetsAt: 400),
            fetchedAt: Date()
        )
        XCTAssertFalse(stale.isNotOlder(than: current))
        XCTAssertTrue(current.isNotOlder(than: stale))

        let sameWindowWithClockJitter = QuotaSnapshot(
            fiveHour: QuotaWindow(usedPercent: 41, windowDurationMins: 300, resetsAt: 199),
            weekly: QuotaWindow(usedPercent: 61, windowDurationMins: 10080, resetsAt: 499),
            fetchedAt: Date()
        )
        XCTAssertTrue(sameWindowWithClockJitter.isNotOlder(than: current))
    }
}
