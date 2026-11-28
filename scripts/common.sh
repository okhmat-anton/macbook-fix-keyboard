# Общее для install.sh, uninstall.sh и run.sh — подключается через source.

LABEL=local.macbook-fix-keyboard.globe-switch
DOMAIN="gui/$(id -u)"

# Останавливает переключатель штатно — установленный и запущенный вручную — и ждёт выхода (до 5 с).
# Штатно остановленный переключатель сам возвращает «Нажатие клавиши 🌐».
stop_switcher() {
  launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
  pkill -TERM -f "GlobeSwitch.app/Contents/MacOS/GlobeSwitch" 2>/dev/null || true
  for _ in $(seq 1 25); do
    pgrep -f "GlobeSwitch.app/Contents/MacOS/GlobeSwitch" >/dev/null || return 0
    sleep 0.2
  done
}
