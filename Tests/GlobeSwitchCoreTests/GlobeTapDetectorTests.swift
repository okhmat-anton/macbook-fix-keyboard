import XCTest
@testable import GlobeSwitchCore

final class GlobeTapDetectorTests: XCTestCase {
    private func tap(_ d: inout GlobeTapDetector, at t: TimeInterval, held: TimeInterval = 0.15) -> Bool {
        _ = d.handle(.globeDown(time: t, otherModifiersHeld: false))
        return d.handle(.globeUp(time: t + held))
    }

    // П1: короткое нажатие и отпускание 🌐 переключает.
    func testShortTapSwitches() {
        var d = GlobeTapDetector()
        XCTAssertTrue(tap(&d, at: 10))
    }

    // Нажатие самой 🌐 ещё ничего не переключает — только отпускание.
    func testGlobeDownAloneDoesNothing() {
        var d = GlobeTapDetector()
        XCTAssertFalse(d.handle(.globeDown(time: 1, otherModifiersHeld: false)))
    }

    // П3: другая клавиша, нажатая во время удержания 🌐, — это fn, без переключения.
    func testOtherKeyDuringHoldMeansFn() {
        var d = GlobeTapDetector()
        _ = d.handle(.globeDown(time: 1, otherModifiersHeld: false))
        _ = d.handle(.otherKey)
        XCTAssertFalse(d.handle(.globeUp(time: 1.1)))
    }

    // П3: Shift, Ctrl, ⌥ или ⌘ уже держат, когда нажали 🌐, — без переключения.
    func testModifierHeldAtGlobeDownMeansFn() {
        var d = GlobeTapDetector()
        _ = d.handle(.globeDown(time: 1, otherModifiersHeld: true))
        XCTAssertFalse(d.handle(.globeUp(time: 1.1)))
    }

    // П4: дольше 0,5 с — без переключения; ровно 0,5 с — ещё переключает.
    func testLongHoldDoesNotSwitch() {
        var d = GlobeTapDetector()
        XCTAssertFalse(tap(&d, at: 1, held: 0.51))
        XCTAssertTrue(tap(&d, at: 5, held: 0.5))
    }

    // П5: два нажатия подряд, даже через 0,1 с, — два переключения.
    func testTwoQuickTapsSwitchTwice() {
        var d = GlobeTapDetector()
        XCTAssertTrue(tap(&d, at: 1, held: 0.05))
        XCTAssertTrue(tap(&d, at: 1.15, held: 0.05))
    }

    // Клавиши до нажатия 🌐 не мешают следующему короткому нажатию.
    func testKeysBeforeGlobeDoNotSpoilTap() {
        var d = GlobeTapDetector()
        _ = d.handle(.otherKey)
        _ = d.handle(.otherKey)
        XCTAssertTrue(tap(&d, at: 2))
    }

    // После «🌐 + клавиша» следующее короткое нажатие снова переключает.
    func testTapAfterFnComboWorks() {
        var d = GlobeTapDetector()
        _ = d.handle(.globeDown(time: 1, otherModifiersHeld: false))
        _ = d.handle(.otherKey)
        _ = d.handle(.globeUp(time: 1.2))
        XCTAssertTrue(tap(&d, at: 3))
    }

    // Отпускание без нажатия (пропущенное событие) и время назад — без переключения.
    func testBrokenSequencesDoNotSwitch() {
        var d = GlobeTapDetector()
        XCTAssertFalse(d.handle(.globeUp(time: 1)))
        _ = d.handle(.globeDown(time: 5, otherModifiersHeld: false))
        XCTAssertFalse(d.handle(.globeUp(time: 4.9)))
    }
}
