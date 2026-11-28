#!/bin/bash
# Удаление: убирает переключатель из автозапуска и с диска, возвращает «Нажатие клавиши 🌐» как было до установки.
set -euo pipefail

LABEL=local.macbook-fix-keyboard.globe-switch
APP="$HOME/Applications/GlobeSwitch.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DOMAIN="gui/$(id -u)"

# Штатная остановка — переключатель сам вернёт «Нажатие клавиши 🌐».
launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
pkill -TERM -f "GlobeSwitch.app/Contents/MacOS/GlobeSwitch" 2>/dev/null || true
for _ in $(seq 1 25); do
  pgrep -f "GlobeSwitch.app/Contents/MacOS/GlobeSwitch" >/dev/null || break
  sleep 0.2
done

# Если переключатель упал и не успел вернуть настройку — возвращаем по запомненному им значению.
if SAVED=$(defaults read "$LABEL" previousAppleFnUsageType 2>/dev/null); then
  if [ "$SAVED" = "-1" ]; then
    defaults delete com.apple.HIToolbox AppleFnUsageType 2>/dev/null || true
  else
    defaults write com.apple.HIToolbox AppleFnUsageType -int "$SAVED"
  fi
fi
defaults delete "$LABEL" 2>/dev/null || true

rm -f "$PLIST"
rm -rf "$APP"

echo "Удалено: автозапуска и программы нет, «Нажатие клавиши 🌐» — как до установки."
echo "Строку GlobeSwitch в Настройки → Конфиденциальность и безопасность → Мониторинг ввода можно убрать кнопкой «−»."
