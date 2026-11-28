#!/bin/bash
# Установка: собирает переключатель, кладёт в ~/Applications и ставит на автозапуск при входе (LaunchAgent).
# Повторный запуск — обновление. Удаление — ./scripts/uninstall.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/common.sh

APP="$HOME/Applications/GlobeSwitch.app"
BIN="$APP/Contents/MacOS/GlobeSwitch"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

./scripts/build.sh

# Прежний запуск — установленный и ручной (scripts/run.sh) — останавливаем: новый запомнит «Нажатие клавиши 🌐»
# заново. Два переключателя разом переключали бы раскладку дважды.
stop_switcher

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

SINCE=$(date '+%Y-%m-%d %H:%M:%S')
launchctl bootstrap "$DOMAIN" "$PLIST"

# Проверка: процесс запущен, а по его журналу — слушает 🌐 или ждёт разрешения. По «Нажатие клавиши 🌐» этого
# не понять: у человека там и до установки могло стоять «Ничего не делать».
for _ in $(seq 1 25); do
  pgrep -f "$BIN" >/dev/null && break
  sleep 0.2
done
if ! pgrep -f "$BIN" >/dev/null; then
  echo "Переключатель не запустился. Журнал: log show --last 2m --info --predicate 'subsystem == \"$LABEL\"'" >&2
  exit 1
fi
STATE=""
for _ in $(seq 1 10); do
  STATE=$(/usr/bin/log show --start "$SINCE" --info --style compact --predicate "subsystem == \"$LABEL\"" 2>/dev/null \
    | grep -o -E "работаю|жду разрешения" | tail -1 || true)
  [ -n "$STATE" ] && break
  sleep 0.3
done
if [ "$STATE" = "работаю" ]; then
  echo "Установлено: 🌐 переключает раскладку в момент нажатия. Автозапуск при входе включён."
else
  echo "Установлено. Осталось включить GlobeSwitch: Настройки → Конфиденциальность и безопасность → Мониторинг ввода."
  if [ "$(sw_vers -productVersion | cut -d. -f1)" -le 15 ]; then
    # macOS 15: включённое разрешение переключатель замечает только после перезапуска.
    echo "После включения запустите ./scripts/install.sh ещё раз — тогда 🌐 заработает."
  else
    echo "После включения 🌐 заработает сама, за пару секунд."
  fi
fi
