#!/usr/bin/env python3
"""Таблица замера для scripts/measure.sh (ТЗ, П6, П7).

Вход: события журнала (ndjson: нажатия клавиш от WindowServer; нажатие, отпускание и откат 🌐 — от переключателя;
нажатия 🌐, которые обработало меню macOS) и смены раскладки («<секунды с 1970> <раскладка>»).
Какие клавиши нажаты, во входе нет.
"""
import json
import re
import statistics
import sys
from datetime import datetime

MIN_PRESSES = 5
GAP = 0.6  # за сколько секунд после нажатия ищем смену раскладки и откаты
FLICK = 0.03  # щелчок короче 30 мс может отпустить 🌐 раньше смены — не замечание (ТЗ, П7, решение 4)


def parse_time(value: str) -> float:
    return datetime.strptime(value, "%Y-%m-%d %H:%M:%S.%f%z").timestamp()


def read_events(path):
    found = {"press": [], "release": [], "revert": [], "key": [], "macos": []}
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            if not line.startswith("{"):
                continue
            try:
                event = json.loads(line)
                message, when = event.get("eventMessage", ""), parse_time(event["timestamp"])
            except (ValueError, KeyError, TypeError):
                continue  # служебные строки журнала без времени
            if "kCGSEventKeyDown" in message:
                found["key"].append(when)
            elif "Globe key is dispatched" in message:
                found["macos"].append(when)
            else:
                for kind, pattern in (("press", r"switch pressed=([\d.]+)"),
                                      ("release", r"release released=([\d.]+)"),
                                      ("revert", r"revert at=([\d.]+)")):
                    match = re.search(pattern, message)
                    if match:
                        found[kind].append(float(match.group(1)))
    return {kind: sorted(times) for kind, times in found.items()}


def read_changes(path):
    changes = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            parts = line.split()
            if len(parts) == 2:
                changes.append((float(parts[0]), parts[1].rsplit(".", 1)[-1]))
    return sorted(changes)


def first(items, start, end):
    return next((x for x in items if start <= (x[0] if isinstance(x, tuple) else x) < end), None)


def clock(t):
    return datetime.fromtimestamp(t).strftime("%H:%M:%S.%f")[:-3]


def main():
    ev = read_events(sys.argv[1])
    changes = read_changes(sys.argv[2])
    presses = ev["press"]
    rows, problems = [], []
    kept = reverted = lost_total = doubles = late = 0
    delays = []

    for i, pressed in enumerate(presses):
        limit = presses[i + 1] if i + 1 < len(presses) else pressed + 2
        released = first(ev["release"], pressed, limit)
        if first(ev["revert"], pressed, limit) is not None:
            reverted += 1
            rows.append((pressed, "сочетание или долгое удержание — раскладка вернулась", False))
            continue
        kept += 1
        after = [c for c in changes if pressed - 0.005 <= c[0] < limit]
        if not after:
            problems.append(pressed)
            rows.append((pressed, "раскладка не сменилась", True))
            continue
        change_t, layout = after[0]
        delay = max(0.0, (change_t - pressed) * 1000)
        delays.append(delay)
        in_time = released is None or change_t <= released or released - pressed < FLICK
        lost = sum(1 for k in ev["key"] if pressed < k < change_t)
        lost_total += lost
        double = any(name != layout and t - pressed < GAP for t, name in after[1:])
        doubles += double
        late += not in_time
        bad = lost or double or not in_time
        if bad:
            problems.append(pressed)
        held = f"{(released - pressed) * 1000:.0f} мс" if released else "—"
        note = f"смена через {delay:.0f} мс, держали {held}, " + ("успела до отпускания" if in_time else "ПОСЛЕ отпускания")
        note += f", букв в старой раскладке: {lost}" + (", раскладка вернулась сама" if double else "") + f" → {layout}"
        rows.append((pressed, note, bad))

    # Нажатия, которые обработало меню macOS: переключатель тогда не работал. Строку «Globe key is dispatched»
    # WindowServer пишет и при работающем переключателе — такие (между нажатием и отпусканием) не считаем.
    spans = [(p, (first(ev["release"], p, p + 2) or p + GAP) + 0.05) for p in presses]
    macos = [d for d in ev["macos"] if not any(start - 0.05 <= d <= end for start, end in spans)]
    for d in macos:
        rows.append((d, "обработало меню macOS — переключатель не работал", True))

    if not presses and not macos:
        print("Нажатий 🌐 не записано. Запустите замер ещё раз и переключайте раскладку 🌐.")
        return

    rows.sort()
    show_all = len(rows) <= 12
    for t, note, bad in rows:
        if show_all or bad:
            print(f"{clock(t)}  {note}")
    hidden = sum(1 for _, _, bad in rows if not bad) if not show_all else 0
    if hidden:
        print(f"…и ещё {hidden} нажатий без замечаний.")
    print()

    summary = f"Нажатий 🌐: {len(presses) + len(macos)}; переключений: {kept}"
    if delays:
        summary += f" — смена раскладки через {statistics.median(delays):.0f} мс после нажатия (медиана), " \
                   f"максимум {max(delays):.0f} мс; после отпускания: {late}"
    summary += f"; букв в старой раскладке: {lost_total}"
    if reverted:
        summary += f"; сочетаний и долгих удержаний: {reverted}"
    if doubles:
        summary += f"; раскладка возвращалась сама: {doubles}"
    if macos:
        summary += f"; через меню macOS: {len(macos)}"
    print(summary + ".")
    if kept < MIN_PRESSES:
        print(f"Переключений меньше {MIN_PRESSES} — для приёмки повторите замер и переключайтесь чаще.")
    ok = kept >= MIN_PRESSES and not problems
    print("Цель ТЗ (П7): ни одной буквы в старой раскладке, и раскладка сменилась до отпускания 🌐 "
          "(кроме щелчков короче 30 мс) — " + ("выполнено." if ok else "не выполнено."))


if __name__ == "__main__":
    main()
