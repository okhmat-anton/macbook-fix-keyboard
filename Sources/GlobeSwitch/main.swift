// Переключатель раскладки на 🌐: короткое нажатие включает следующую раскладку напрямую,
// без меню macOS. Слушает только 🌐 и факт нажатия других клавиш — какие клавиши нажаты, не записывает
// и в сеть не ходит (ТЗ, П14). Журнал — только системный (Console, подсистема ниже).

import Carbon
import CoreGraphics
import Foundation
import GlobeSwitchCore
import os

let subsystem = "local.macbook-fix-keyboard.globe-switch"
let log = Logger(subsystem: subsystem, category: "switch")

// MARK: - Раскладки

enum InputSources {
    /// Включённые раскладки, которые можно выбрать, в порядке списка «Источники ввода».
    static func selectable() -> [TISInputSource] {
        let filter = [
            kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
            kTISPropertyInputSourceIsSelectCapable as String: true,
        ] as CFDictionary
        return (TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource]) ?? []
    }

    static func id(_ source: TISInputSource) -> String {
        guard let value = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return "?" }
        return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String
    }

    static func currentID() -> String {
        id(TISCopyCurrentKeyboardInputSource().takeRetainedValue())
    }

    /// Включает следующую раскладку по кругу. `nil` — переключать не на что.
    static func selectNext() -> (from: String, to: String)? {
        let sources = selectable()
        guard sources.count > 1 else { return nil }
        let current = currentID()
        let index = sources.map(id).firstIndex(of: current) ?? -1
        let next = sources[(index + 1) % sources.count]
        TISSelectInputSource(next)
        return (current, id(next))
    }
}

// MARK: - Настройка macOS «Нажатие клавиши 🌐»

/// Пока переключатель работает, у «Нажатие клавиши 🌐» стоит «Ничего не делать» — иначе macOS тоже переключит
/// раскладку через своё меню. Прежнее значение запоминается один раз и возвращается при остановке (П9, П11, П12).
enum GlobeKeySetting {
    static let domain = "com.apple.HIToolbox" as CFString
    static let key = "AppleFnUsageType" as CFString
    static let doNothing = 0
    static let absent = -1  // ключа не было — значение macOS по умолчанию
    static let savedKey = "previousAppleFnUsageType"
    // Свои настройки приложения (~/Library/Preferences/<id приложения>.plist). Не `UserDefaults(suiteName:)`:
    // с именем, равным идентификатору самого приложения, он возвращает nil.
    static let store = UserDefaults.standard

    static func read() -> Int? {
        CFPreferencesAppSynchronize(domain)
        return (CFPreferencesCopyAppValue(key, domain) as? NSNumber)?.intValue
    }

    static func write(_ value: Int?) {
        CFPreferencesSetAppValue(key, value.map { NSNumber(value: $0) }, domain)
        CFPreferencesAppSynchronize(domain)
    }

    /// Запоминает прежнее значение — только если ещё не запомнено — и ставит «Ничего не делать».
    static func takeOver() {
        if store.object(forKey: savedKey) == nil {
            store.set(read() ?? absent, forKey: savedKey)
        }
        write(doNothing)
        log.info("«Нажатие клавиши 🌐» — «Ничего не делать», прежнее значение \(store.integer(forKey: savedKey), privacy: .public)")
    }

    /// Возвращает прежнее значение и забывает его. Нечего возвращать — ничего не делает.
    static func restore() {
        guard let saved = store.object(forKey: savedKey) as? Int else { return }
        write(saved == absent ? nil : saved)
        store.removeObject(forKey: savedKey)
        log.info("«Нажатие клавиши 🌐» возвращено: \(saved, privacy: .public)")
    }
}

// MARK: - Перехват 🌐

/// Коды 🌐: 63 — fn (kVK_Function); 179 — 🌐 на части клавиатур Apple.
let globeKeyCodes: Set<Int64> = [63, 179]
let otherModifiers: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskCommand]
let eventsOfInterest: CGEventMask =
    (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)

var detector = GlobeTapDetector()
var tap: CFMachPort?
var tapSource: CFRunLoopSource?
var active = false

func handle(type: CGEventType, event: CGEvent) {
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        log.info("перехват выключала система — включён обратно")
    case .flagsChanged:
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        guard globeKeyCodes.contains(code) else {
            _ = detector.handle(.otherKey)
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        if event.flags.contains(.maskSecondaryFn) {
            let held = !event.flags.intersection(otherModifiers).isEmpty
            _ = detector.handle(.globeDown(time: now, otherModifiersHeld: held))
        } else if detector.handle(.globeUp(time: now)) {
            switchLayout(releasedAt: Date())
        }
    case .keyDown:
        _ = detector.handle(.otherKey)
    default:
        break
    }
}

func switchLayout(releasedAt released: Date) {
    guard let (from, to) = InputSources.selectNext() else {
        log.error("переключать не на что: включена одна раскладка")
        return
    }
    let ms = Date().timeIntervalSince(released) * 1000
    log.info("switch released=\(released.timeIntervalSince1970, format: .fixed(precision: 3), privacy: .public) from=\(from, privacy: .public) to=\(to, privacy: .public) took_ms=\(ms, format: .fixed(precision: 1), privacy: .public)")
}

func createTap() -> Bool {
    if tap != nil { return true }
    let callback: CGEventTapCallBack = { _, type, event, _ in
        handle(type: type, event: event)
        return Unmanaged.passUnretained(event)
    }
    guard let port = CGEvent.tapCreate(
        tap: .cghidEventTap, place: .headInsertEventTap, options: .listenOnly,
        eventsOfInterest: eventsOfInterest, callback: callback, userInfo: nil
    ) else { return false }
    tap = port
    tapSource = CFMachPortCreateRunLoopSource(nil, port, 0)
    CFRunLoopAddSource(CFRunLoopGetMain(), tapSource, .commonModes)
    CGEvent.tapEnable(tap: port, enable: true)
    return true
}

func removeTap() {
    if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
    if let tap { CFMachPortInvalidate(tap) }
    tap = nil
    tapSource = nil
}

// MARK: - Жизненный цикл

/// Раз в секунду: есть разрешение — слушаем 🌐 и держим «Ничего не делать»; нет — macOS переключает сама (П8, П12).
func tick() {
    if CGPreflightListenEventAccess() {
        guard !active else { return }
        if createTap() {
            active = true
            GlobeKeySetting.takeOver()
            log.info("работаю: 🌐 переключает раскладку напрямую")
        } else {
            log.error("не удалось включить перехват 🌐")
        }
    } else {
        if active {
            removeTap()
            active = false
            log.error("нет разрешения «Мониторинг ввода» — 🌐 снова переключает macOS")
        }
        GlobeKeySetting.restore()
    }
}

func stop() -> Never {
    removeTap()
    GlobeKeySetting.restore()
    log.info("остановлен")
    exit(0)
}

var signalSources: [DispatchSourceSignal] = []
for sig in [SIGTERM, SIGINT, SIGHUP] {
    signal(sig, SIG_IGN)
    let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
    source.setEventHandler { stop() }
    source.resume()
    signalSources.append(source)
}

log.info("запуск")
// Без этого macOS усыпляет фоновую программу (App Nap) и будит её с задержкой — переключение запаздывает.
let latencyActivity = ProcessInfo.processInfo.beginActivity(
    options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
    reason: "Мгновенное переключение раскладки по 🌐"
)
_ = InputSources.selectable()  // прогрев: первый запрос списка раскладок медленнее остальных
if !CGPreflightListenEventAccess() {
    log.info("жду разрешения «Мониторинг ввода»")
    _ = CGRequestListenEventAccess()
}
tick()
let timer = Timer(timeInterval: 1, repeats: true) { _ in tick() }
RunLoop.main.add(timer, forMode: .common)
RunLoop.main.run()
