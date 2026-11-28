import Foundation

/// Решает, что делать с раскладкой при нажатиях 🌐 (fn): переключить её в момент нажатия 🌐 и вернуть,
/// если нажатие оказалось сочетанием с fn или долгим удержанием (ТЗ: П1, П3, П4, П15).
public struct GlobeTapDetector {
    /// Клавиша, нажатая, пока держат 🌐.
    public enum KeyKind: Equatable {
        /// Буква, цифра, знак, пробел или Shift — набор текста.
        case text
        /// Стрелка, F-клавиша, Delete, Esc, Return, Tab, Home/End/PageUp/PageDown, Ctrl, ⌥, ⌘ — сочетание с fn.
        case combo
    }

    public enum Event: Equatable {
        /// 🌐 нажата; `otherModifiersHeld` — в этот момент уже держат Shift, Ctrl, ⌥ или ⌘.
        case globeDown(time: TimeInterval, otherModifiersHeld: Bool)
        /// 🌐 отпущена.
        case globeUp(time: TimeInterval)
        /// Нажата другая клавиша.
        case key(time: TimeInterval, kind: KeyKind)
    }

    public enum Action: Equatable {
        case none
        /// Включить следующую раскладку.
        case switchLayout
        /// Вернуть раскладку, которая была до нажатия 🌐.
        case revert
    }

    public let maxTapDuration: TimeInterval

    private enum State: Equatable {
        case idle
        /// Раскладку переключили при нажатии 🌐, исход ещё не ясен.
        case switched(down: TimeInterval)
        /// Набор внахлёст: раскладка остаётся новой, дальше ничего не меняем.
        case kept
        /// Раскладку вернули или не трогали — до отпускания 🌐 больше ничего не делаем.
        case done
    }

    private var state: State = .idle

    public init(maxTapDuration: TimeInterval = 0.5) {
        self.maxTapDuration = maxTapDuration
    }

    public mutating func handle(_ event: Event) -> Action {
        switch event {
        case let .globeDown(time, otherModifiersHeld):
            if otherModifiersHeld {
                state = .done
                return .none
            }
            state = .switched(down: time)
            return .switchLayout

        case let .key(time, kind):
            guard case let .switched(down) = state else { return .none }
            if kind == .text, time - down <= maxTapDuration {
                state = .kept
                return .none
            }
            state = .done
            return .revert

        case let .globeUp(time):
            defer { state = .idle }
            if case let .switched(down) = state, time - down > maxTapDuration {
                return .revert
            }
            return .none
        }
    }
}
