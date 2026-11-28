#!/usr/bin/env python3
"""Таблица замера для scripts/measure.sh.

Вход: события журнала (ndjson: нажатия клавиш от WindowServer, нажатия 🌐 — от переключателя или меню macOS)
и смены раскладки («<секунды с 1970> <раскладка>»). Какие клавиши нажаты, во входе нет.
"""
import json
import re
import statistics
import sys
from datetime import datetime

TARGET_MS = 30  # ТЗ, П7
MIN_PRESSES = 5


def parse_time(value: str) -> float:
    return datetime.strptime(value, "%Y-%m-%d %H:%M:%S.%f%z").timestamp()


def read_events(path):
    presses, key_downs = [], []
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
                key_downs.append(when)
            elif "Globe key is dispatched" in message:
                presses.append((when, "меню macOS"))
            else:
                match = re.search(r"switch released=([\d.]+)", message)
                if match:
                    presses.append((float(match.group(1)), "переключатель"))
    return sorted(presses), sorted(key_downs)


def read_changes(path):
    changes = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            parts = line.split()
            if len(parts) == 2:
                changes.append((float(parts[0]), parts[1].rsplit(".", 1)[-1]))
    return sorted(changes)


def main():
    presses, key_downs = read_events(sys.argv[1])
    changes = read_changes(sys.argv[2])
    if not presses:
        print("Нажатий 🌐 не записано. Запустите замер ещё раз и переключайте раскладку 🌐.")
        return

    print(f"{'Нажатие 🌐':<14}{'Кто переключил':<17}{'Смена через':>13}{'Букв в старой':>15}  Стала")
    delays, lost, misses = [], 0, 0
    for i, (released, who) in enumerate(presses):
        limit = presses[i + 1][0] if i + 1 < len(presses) else released + 2
        change = next(((t, name) for t, name in changes if released - 0.005 <= t < limit), None)
        stamp = datetime.fromtimestamp(released).strftime("%H:%M:%S.%f")[:-3]
        if change is None:
            misses += 1
            print(f"{stamp:<14}{who:<17}{'не сменилась':>13}{'—':>15}  —")
            continue
        delay_ms = max(0.0, (change[0] - released) * 1000)
        old = sum(1 for k in key_downs if released < k < change[0])
        delays.append(delay_ms)
        lost += old
        print(f"{stamp:<14}{who:<17}{delay_ms:>10.0f} мс{old:>15}  {change[1]}")

    print()
    summary = f"Нажатий: {len(presses)}"
    if delays:
        summary += f"; смена раскладки — медиана {statistics.median(delays):.0f} мс, максимум {max(delays):.0f} мс"
    summary += f"; букв в старой раскладке: {lost}"
    if misses:
        summary += f"; без смены раскладки: {misses}"
    print(summary + ".")
    if any(who == "меню macOS" for _, who in presses) and any(who == "переключатель" for _, who in presses):
        print("Внимание: раскладку переключало и меню macOS — «Нажатие клавиши 🌐» не стоит «Ничего не делать».")
    if len(presses) < MIN_PRESSES:
        print(f"Нажатий меньше {MIN_PRESSES} — для приёмки повторите замер и переключайтесь чаще.")
    ok = len(presses) >= MIN_PRESSES and not misses and lost == 0 and delays and max(delays) <= TARGET_MS
    print(f"Цель ТЗ (П7): смена не позже {TARGET_MS} мс и ни одной буквы в старой раскладке — "
          + ("выполнено." if ok else "не выполнено."))


if __name__ == "__main__":
    main()
