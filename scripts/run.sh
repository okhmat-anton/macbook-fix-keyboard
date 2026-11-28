#!/bin/bash
# Запуск переключателя вручную: работает, пока открыто это окно Терминала.
# Ctrl+C — остановить; «Нажатие клавиши 🌐» в Настройках вернётся как было.
set -euo pipefail
cd "$(dirname "$0")/.."

# Установленный переключатель уже работает сам; второй переключал бы раскладку дважды на одно нажатие.
if launchctl print "gui/$(id -u)/local.macbook-fix-keyboard.globe-switch" >/dev/null 2>&1; then
  echo "Переключатель уже установлен и работает сам — run.sh не нужен. Удалить: ./scripts/uninstall.sh" >&2
  exit 1
fi

./scripts/build.sh
APP="$PWD/build/GlobeSwitch.app"
BIN="$APP/Contents/MacOS/GlobeSwitch"

if pkill -TERM -f "$BIN" 2>/dev/null; then sleep 1; fi
open -n "$APP"
PID=""
for _ in $(seq 1 20); do
  PID=$(pgrep -f "$BIN" | head -1 || true)
  [ -n "$PID" ] && break
  sleep 0.2
done
if [ -z "$PID" ]; then
  echo "Переключатель не запустился." >&2
  exit 1
fi

/usr/bin/log stream --level info --style compact --predicate 'subsystem == "local.macbook-fix-keyboard.globe-switch"' &
LOG_PID=$!

stop() {
  kill -TERM "$PID" 2>/dev/null || true
  for _ in $(seq 1 25); do
    kill -0 "$PID" 2>/dev/null || break
    sleep 0.2
  done
  kill "$LOG_PID" 2>/dev/null || true
  echo
  echo "Остановлен: «Нажатие клавиши 🌐» вернулось как было."
  exit 0
}
trap stop INT TERM

echo "Переключатель работает (pid $PID). Коротко нажимайте 🌐. Ctrl+C — остановить."
echo "Первый запуск: включите GlobeSwitch в Настройки → Конфиденциальность и безопасность → Мониторинг ввода."
while kill -0 "$PID" 2>/dev/null; do sleep 1; done
kill "$LOG_PID" 2>/dev/null || true
echo "Переключатель завершился сам — причина в журнале выше." >&2
exit 1
