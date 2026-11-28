#!/bin/bash
# Замер: N секунд (по умолчанию 60) печатайте как обычно и переключайте раскладку 🌐 — потом таблица:
# через сколько мс после отпускания 🌐 сменилась раскладка и сколько букв ушло в старую.
# Какие клавиши нажаты, замер не записывает — только моменты нажатий и смены раскладки.
set -euo pipefail
cd "$(dirname "$0")/.."
DURATION="${1:-60}"

swift build -c release --product globe-measure-watch >/dev/null
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "Запись $DURATION с: печатайте и переключайте 🌐, в том числе быстро — переключили и сразу пишете."
.build/release/globe-measure-watch "$DURATION" > "$TMP/changes.txt" &
/usr/bin/log stream --level info --style ndjson --timeout "$DURATION" \
  --predicate '(process == "WindowServer" AND (eventMessage CONTAINS "kCGSEventKeyDown" OR eventMessage CONTAINS "Globe key is dispatched")) OR subsystem == "local.macbook-fix-keyboard.globe-switch"' \
  > "$TMP/events.ndjson" &
wait
python3 scripts/measure_report.py "$TMP/events.ndjson" "$TMP/changes.txt"
