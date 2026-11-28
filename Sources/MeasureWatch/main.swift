// Для замера (scripts/measure.sh): печатает время каждой смены раскладки — «<секунды с 1970> <раскладка>».
// Работает заданное число секунд (по умолчанию 60). Какие клавиши нажаты, не видит и не записывает.

import Carbon
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)

func currentID() -> String {
    let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
    guard let value = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return "?" }
    return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String
}

let seconds = Double(CommandLine.arguments.dropFirst().first ?? "60") ?? 60
DistributedNotificationCenter.default().addObserver(
    forName: Notification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"),
    object: nil, queue: nil
) { _ in
    print(String(format: "%.3f %@", Date().timeIntervalSince1970, currentID()))
}
RunLoop.main.run(until: Date().addingTimeInterval(seconds))
