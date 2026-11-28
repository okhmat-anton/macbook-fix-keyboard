#!/bin/bash
# Установка: собирает переключатель, кладёт в ~/Applications и ставит на автозапуск при входе (LaunchAgent).
# Повторный запуск — обновление. Удаление — ./scripts/uninstall.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

LABEL=local.macbook-fix-keyboard.globe-switch
APP="$HOME/Applications/GlobeSwitch.app"
BIN="$APP/Contents/MacOS/GlobeSwitch"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"

./scripts/build.sh

# Прежний запуск — установленный и ручной (scripts/run.sh) — останавливаем штатно: он сам вернёт «Нажатие клавиши 🌐»,
# а новый запомнит его заново. Два переключателя разом переключали бы раскладку дважды.
launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
pkill -TERM -f "GlobeSwitch.app/Contents/MacOS/GlobeSwitch" 2>/dev/null || true
for _ in $(seq 1 25); do
  pgrep -f "GlobeSwitch.app/Contents/MacOS/GlobeSwitch" >/dev/null || break
  sleep 0.2
done

mkdir -p "$HOME/Applications" "$(dirname "$PLIST")"
rm -rf "$APP"
ditto build/GlobeSwitch.app "$APP"

cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$LABEL</string>
	<key>ProgramArguments</key>
	<array>
		<string>$BIN</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
	<key>ThrottleInterval</key>
	<integer>1</integer>
	<key>ProcessType</key>
	<string>Interactive</string>
</dict>
</plist>
PLIST

launchctl bootstrap "$DOMAIN" "$PLIST"

# Проверка: запущен и слушает 🌐 (тогда у «Нажатие клавиши 🌐» стоит «Ничего не делать»).
for _ in $(seq 1 25); do
  [ "$(defaults read com.apple.HIToolbox AppleFnUsageType 2>/dev/null)" = "0" ] && break
  sleep 0.2
done
if ! pgrep -f "$BIN" >/dev/null; then
  echo "Переключатель не запустился. Журнал: log show --last 2m --info --predicate 'subsystem == \"$LABEL\"'" >&2
  exit 1
fi
if [ "$(defaults read com.apple.HIToolbox AppleFnUsageType 2>/dev/null)" = "0" ]; then
  echo "Установлено: 🌐 переключает раскладку в момент нажатия. Автозапуск при входе включён."
else
  echo "Установлено. Осталось включить GlobeSwitch: Настройки → Конфиденциальность и безопасность → Мониторинг ввода."
  echo "После включения 🌐 заработает сама, за пару секунд."
fi
