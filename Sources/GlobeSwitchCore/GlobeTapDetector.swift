import Foundation

/// Распознаёт короткое нажатие 🌐 (fn) без других клавиш — сигнал переключить раскладку.
///
/// Нажатие не считается, если вместе с 🌐 держали или нажимали другую клавишу (тогда 🌐 работает как fn)
/// или если 🌐 держали дольше `maxTapDuration`.
public struct GlobeTapDetector {
    public enum Event: Equatable {
        /// 🌐 нажата; `otherModifiersHeld` — в этот момент уже держат Shift, Ctrl, ⌥ или ⌘.
        case globeDown(time: TimeInterval, otherModifiersHeld: Bool)
        /// 🌐 отпущена.
        case globeUp(time: TimeInterval)
        /// Нажата любая другая клавиша или модификатор.
        case otherKey
    }

    public let maxTapDuration: TimeInterval
    private var downTime: TimeInterval?
    private var spoiled = false

    public init(maxTapDuration: TimeInterval = 0.5) {
        self.maxTapDuration = maxTapDuration
    }

    /// Возвращает `true`, когда событие завершило короткое нажатие 🌐 — пора переключать раскладку.
    public mutating func handle(_ event: Event) -> Bool {
        switch event {
        case let .globeDown(time, otherModifiersHeld):
            downTime = time
            spoiled = otherModifiersHeld
            return false
        case .otherKey:
            if downTime != nil { spoiled = true }
            return false
        case let .globeUp(time):
            defer {
                downTime = nil
                spoiled = false
            }
            guard let down = downTime, !spoiled else { return false }
            let held = time - down
            return held >= 0 && held <= maxTapDuration
        }
    }
}
