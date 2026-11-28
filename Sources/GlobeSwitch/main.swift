// Переключатель раскладки на 🌐: раскладка меняется в момент нажатия 🌐, напрямую, без меню macOS;
// сочетание с fn (стрелка, F-клавиша…) или долгое удержание возвращает её. Смотрит только на 🌐 и на вид других
// клавиш (текст или сочетание) — какие клавиши нажаты, не записывает и в сеть не ходит (ТЗ, П14).
// Журнал — только системный (Console, подсистема ниже).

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

    /// Включает раскладку с данным идентификатором; `false` — такой раскладки больше нет.
    static func select(id target: String) -> Bool {
        guard let source = selectable().first(where: { id($0) == target }) else { return false }
        TISSelectInputSource(source)
        return true
    }
}

// MARK: - Настройка macOS «Нажатие клавиши 🌐»

/// Пока переключатель работает, у «Нажатие клавиши 🌐» стоит «Ничего не делать» — иначе macOS тоже переключит
/// раскладку через своё меню. Прежнее значение запоминается один раз и возвращается при остановке (П9, П11, П12).
enum GlobeKeySetting {
    static let domain = "com.apple.HIToolbox" as CFString
    static let key = "AppleFnUsageType" as CFString
    static let doNothing = 0
    static let changeInputSource = 1
    static let absent = -1  // ключа не было — значение macOS по умолчанию
    static let savedKey = "previousAppleFnUsageType"
    static let savedDefaultKey = "previousFnUsageDefault"  // macOS 15: что 🌐 делала по умолчанию, когда ключа не было
    // Свои настройки приложения (~/Library/Preferences/<id приложения>.plist). Не `UserDefaults(suiteName:)`:
    // с именем, равным идентификатору самого приложения, он возвращает nil.
    static let store = UserDefaults.standard

    // macOS 15 и раньше: меню 🌐 (TextInputSwitcher) не замечает запись в настройки — помнит прежнее значение и
    // переключает раскладку само, вдобавок к переключателю. Там значение ставится ещё и системной функцией, как в
    // Настройках: она сообщает о смене всем. На macOS 26 запись замечается сразу — там всё как было. Порог — 15:
    // программам, собранным со старым SDK, macOS 26 называет себя версией 16.
    private static let toolbox: UnsafeMutableRawPointer? =
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion <= 15
        ? dlopen("/System/Library/Frameworks/Carbon.framework/Frameworks/HIToolbox.framework/HIToolbox", RTLD_NOW)
        : nil
    private static let systemGet = toolbox.flatMap { dlsym($0, "TISGetFnUsageType") }
        .map { unsafeBitCast($0, to: (@convention(c) () -> Int32).self) }
    private static let systemUpdate = toolbox.flatMap { dlsym($0, "TISUpdateFnUsageType") }
        .map { unsafeBitCast($0, to: (@convention(c) (Int32) -> Int32).self) }

    static func read() -> Int? {
        CFPreferencesAppSynchronize(domain)
        return (CFPreferencesCopyAppValue(key, domain) as? NSNumber)?.intValue
    }

    static func write(_ value: Int?) {
        if let value, let systemUpdate { _ = systemUpdate(Int32(value)) }  // macOS 15
        CFPreferencesSetAppValue(key, value.map { NSNumber(value: $0) }, domain)
        CFPreferencesAppSynchronize(domain)
    }

    /// Запоминает прежнее значение — только если ещё не запомнено — и ставит «Ничего не делать».
    static func takeOver() {
        if store.object(forKey: savedKey) == nil {
            let previous = read()
            store.set(previous ?? absent, forKey: savedKey)
            if previous == nil, let systemGet { store.set(Int(systemGet()), forKey: savedDefaultKey) }  // macOS 15
        }
        write(doNothing)
        log.info("«Нажатие клавиши 🌐» — «Ничего не делать», прежнее значение \(store.integer(forKey: savedKey), privacy: .public)")
    }

    /// Возвращает прежнее значение и забывает его. Нечего возвращать — ничего не делает.
    static func restore() {
        guard let saved = store.object(forKey: savedKey) as? Int else { return }
        if saved == absent, let systemUpdate {
            // macOS 15: ключа не было — сначала ставим действовавшее по умолчанию, чтобы меню 🌐 узнало о смене;
            // ключ убирается ниже, как было до установки.
            _ = systemUpdate(Int32(store.object(forKey: savedDefaultKey) as? Int ?? changeInputSource))
        }
        write(saved == absent ? nil : saved)
        store.removeObject(forKey: savedKey)
        store.removeObject(forKey: savedDefaultKey)
        log.info("«Нажатие клавиши 🌐» возвращено: \(saved, privacy: .public)")
    }
}

// MARK: - Перехват 🌐

/// Коды 🌐: 63 — fn (kVK_Function); 179 — 🌐 на части клавиатур Apple.
let globeKeyCodes: Set<Int64> = [63, 179]
let otherModifiers: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskCommand]
/// Клавиши-сочетания с fn (П3): стрелки, F1–F20, Delete, ⌦, Esc, Return, Enter, Tab, Home, End, PageUp, PageDown, Help.
let comboKeyCodes: Set<Int64> = [
    123, 124, 125, 126,                                      // стрелки
    122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111,  // F1–F12
    105, 107, 113, 106, 64, 79, 80, 90,                      // F13–F20
    51, 117, 53, 36, 76, 48, 115, 119, 116, 121, 114,        // Delete, ⌦, Esc, Return, Enter, Tab, Home…Help
]
/// Shift (левый и правый) во время удержания 🌐 — набор текста (П15); Ctrl, ⌥, ⌘, Caps Lock — сочетание.
let shiftKeyCodes: Set<Int64> = [56, 60]
let eventsOfInterest: CGEventMask =
    (1 << CGEventType.flagsChanged.rawValue) | (1 << CGEventType.keyDown.rawValue)

var detector = GlobeTapDetector()
var tap: CFMachPort?
var tapSource: CFRunLoopSource?
var active = false
/// Раскладка до нажатия 🌐 — её возвращает откат (П3, П4).
var layoutBeforePress: String?
/// На этом нажатии 🌐 раскладку переключали — тогда в журнал пишется и отпускание (для замера, П6).
var switchedThisPress = false

func uptime() -> TimeInterval { ProcessInfo.processInfo.systemUptime }

func stamp(_ date: Date = Date()) -> String { String(format: "%.3f", date.timeIntervalSince1970) }

func handle(type: CGEventType, event: CGEvent) {
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
        log.info("перехват выключала система — включён обратно")
    case .flagsChanged:
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        if globeKeyCodes.contains(code) {
            if event.flags.contains(.maskSecondaryFn) {
                let held = !event.flags.intersection(otherModifiers).isEmpty
                perform(detector.handle(.globeDown(time: uptime(), otherModifiersHeld: held)))
            } else {
                perform(detector.handle(.globeUp(time: uptime())))
                if switchedThisPress {
                    log.info("release released=\(stamp(), privacy: .public)")
                    switchedThisPress = false
                }
            }
        } else {
            let kind: GlobeTapDetector.KeyKind = shiftKeyCodes.contains(code) ? .text : .combo
            perform(detector.handle(.key(time: uptime(), kind: kind)))
        }
    case .keyDown:
        let code = event.getIntegerValueField(.keyboardEventKeycode)
        let kind: GlobeTapDetector.KeyKind = comboKeyCodes.contains(code) ? .combo : .text
        perform(detector.handle(.key(time: uptime(), kind: kind)))
    default:
        break
    }
}

func perform(_ action: GlobeTapDetector.Action) {
    switch action {
    case .none:
        break
    case .switchLayout:
        let pressed = Date()
        guard let (from, to) = InputSources.selectNext() else {
            log.error("переключать не на что: включена одна раскладка")
            return
        }
        layoutBeforePress = from
        switchedThisPress = true
        let ms = Date().timeIntervalSince(pressed) * 1000
        log.info("switch pressed=\(stamp(pressed), privacy: .public) from=\(from, privacy: .public) to=\(to, privacy: .public) took_ms=\(ms, format: .fixed(precision: 1), privacy: .public)")
    case .revert:
        guard let previous = layoutBeforePress, InputSources.select(id: previous) else { return }
        log.info("revert at=\(stamp(), privacy: .public) to=\(previous, privacy: .public)")
    }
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
