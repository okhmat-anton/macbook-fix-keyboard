import XCTest
@testable import GlobeSwitchCore

final class GlobeTapDetectorTests: XCTestCase {
    typealias A = GlobeTapDetector.Action

    private func down(_ d: inout GlobeTapDetector, _ t: TimeInterval, held: Bool = false) -> A {
        d.handle(.globeDown(time: t, otherModifiersHeld: held))
    }

    private func up(_ d: inout GlobeTapDetector, _ t: TimeInterval) -> A {
        d.handle(.globeUp(time: t))
    }

    private func key(_ d: inout GlobeTapDetector, _ t: TimeInterval, _ kind: GlobeTapDetector.KeyKind) -> A {
        d.handle(.key(time: t, kind: kind))
    }

    // П1: раскладка меняется в момент нажатия 🌐, короткое отпускание ничего не возвращает.
    func testSwitchesOnPressAndKeepsOnShortRelease() {
        var d = GlobeTapDetector()
        XCTAssertEqual(down(&d, 1), .switchLayout)
        XCTAssertEqual(up(&d, 1.15), .none)
    }

    // П3: стрелка, F-клавиша, Ctrl, ⌥, ⌘ во время удержания — сочетание, раскладка возвращается.
    func testComboKeyRevertsOnce() {
        var d = GlobeTapDetector()
        XCTAssertEqual(down(&d, 1), .switchLayout)
        XCTAssertEqual(key(&d, 1.1, .combo), .revert)
        XCTAssertEqual(key(&d, 1.2, .combo), .none)
        XCTAssertEqual(up(&d, 1.3), .none)
    }

    // П3: Shift, Ctrl, ⌥ или ⌘ держали до нажатия 🌐 — раскладка не меняется вовсе.
    func testModifierHeldBeforeGlobeDoesNothing() {
        var d = GlobeTapDetector()
        XCTAssertEqual(down(&d, 1, held: true), .none)
        XCTAssertEqual(key(&d, 1.1, .combo), .none)
        XCTAssertEqual(up(&d, 1.2), .none)
    }

    // П4: держали дольше 0,5 с и отпустили — раскладка возвращается; ровно 0,5 с — остаётся.
    func testLongHoldReverts() {
        var d = GlobeTapDetector()
        XCTAssertEqual(down(&d, 1), .switchLayout)
        XCTAssertEqual(up(&d, 1.51), .revert)
        XCTAssertEqual(down(&d, 5), .switchLayout)
        XCTAssertEqual(up(&d, 5.5), .none)
    }

    // П4: буква позже 0,5 с после 🌐 — это сочетание 🌐 + буква, раскладка возвращается.
    func testLateTextKeyReverts() {
        var d = GlobeTapDetector()
        XCTAssertEqual(down(&d, 1), .switchLayout)
        XCTAssertEqual(key(&d, 1.6, .text), .revert)
        XCTAssertEqual(up(&d, 1.7), .none)
    }

    // П15: буква в первые 0,5 с удержания — набор внахлёст, раскладка остаётся новой.
    func testRolloverTextKeepsNewLayout() {
        var d = GlobeTapDetector()
        XCTAssertEqual(down(&d, 1), .switchLayout)
        XCTAssertEqual(key(&d, 1.08, .text), .none)
        XCTAssertEqual(key(&d, 1.2, .combo), .none)  // дальше уже ничего не меняем
        XCTAssertEqual(up(&d, 1.9), .none)           // и долгое отпускание не возвращает
    }

    // П5: два нажатия подряд, даже через 0,1 с, — два переключения.
    func testTwoQuickPressesSwitchTwice() {
        var d = GlobeTapDetector()
        XCTAssertEqual(down(&d, 1), .switchLayout)
        XCTAssertEqual(up(&d, 1.05), .none)
        XCTAssertEqual(down(&d, 1.15), .switchLayout)
        XCTAssertEqual(up(&d, 1.2), .none)
    }

    // Клавиши без нажатой 🌐 ни на что не влияют.
    func testKeysWithoutGlobeDoNothing() {
        var d = GlobeTapDetector()
        XCTAssertEqual(key(&d, 1, .text), .none)
        XCTAssertEqual(key(&d, 2, .combo), .none)
    }

    // Отпускание без нажатия (пропущенное событие) — ничего.
    func testReleaseWithoutPressDoesNothing() {
        var d = GlobeTapDetector()
        XCTAssertEqual(up(&d, 1), .none)
    }

    // Пропущенное отпускание: новое нажатие снова переключает.
    func testPressAfterMissedReleaseSwitches() {
        var d = GlobeTapDetector()
        XCTAssertEqual(down(&d, 1), .switchLayout)
        XCTAssertEqual(down(&d, 2), .switchLayout)
    }
}
