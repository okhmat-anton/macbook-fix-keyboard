#!/bin/bash
# Замер: запустите и печатайте как обычно, переключая раскладку 🌐. Запись начинается с первого нажатия 🌐
# и идёт минуту (или N секунд: ./scripts/measure.sh N), потом — итог: через сколько мс после нажатия 🌐
# сменилась раскладка, успела ли до отпускания и сколько букв ушло в старую. Какие клавиши нажаты,
# замер не записывает — только моменты нажатий и смены раскладки.
set -euo pipefail
cd "$(dirname "$0")/.."
DURATION="${1:-60}"
WAIT_FIRST="${WAIT_FIRST:-600}"  # сколько ждать первого нажатия 🌐, секунд
# Только записи журнала (строки JSON): в первой строке потока стоит текст фильтра, и в нём есть те же слова.
PRESS='^\{.*(switch pressed|Globe key is dispatched)'

swift build -c release --product globe-measure-watch >/dev/null
TMP=$(mktemp -d)
WATCH_PID=""
LOG_PID=""
stop_recording() {
  [ -n "$WATCH_PID" ] && kill "$WATCH_PID" 2>/dev/null || true
  [ -n "$LOG_PID" ] && kill "$LOG_PID" 2>/dev/null || true
  WATCH_PID=""
  LOG_PID=""
}
trap stop_recording EXIT

.build/release/globe-measure-watch $((WAIT_FIRST + DURATION)) > "$TMP/changes.txt" &
WATCH_PID=$!
disown "$WATCH_PID"
/usr/bin/log stream --level info --style ndjson \
  --predicate '(process == "WindowServer" AND (eventMessage CONTAINS "kCGSEventKeyDown" OR eventMessage CONTAINS "Globe key is dispatched")) OR subsystem == "local.macbook-fix-keyboard.globe-switch"' \
  > "$TMP/events.ndjson" &
LOG_PID=$!
disown "$LOG_PID"

echo "Печатайте как обычно и переключайте раскладку 🌐 — запись начнётся с первого нажатия 🌐 и продлится $DURATION с."
for _ in $(seq 1 "$WAIT_FIRST"); do
  grep -q -E "$PRESS" "$TMP/events.ndjson" && break
  sleep 1
done
if ! grep -q -E "$PRESS" "$TMP/events.ndjson"; then
  stop_recording
  rm -rf "$TMP"
  echo "За $((WAIT_FIRST / 60)) минут ни одного нажатия 🌐 — замер остановлен."
  exit 1
fi
echo "Первое нажатие 🌐 есть — пишу ещё $DURATION с, продолжайте печатать и переключаться."
sleep "$DURATION"
stop_recording

if python3 scripts/measure_report.py "$TMP/events.ndjson" "$TMP/changes.txt"; then
  rm -rf "$TMP"
else
  echo "Отчёт не собрался — данные замера сохранены в $TMP" >&2
  exit 1
fi
