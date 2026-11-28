#!/bin/bash
# Удаление: убирает переключатель из автозапуска и с диска, возвращает «Нажатие клавиши 🌐» как было до установки.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/common.sh

APP="$HOME/Applications/GlobeSwitch.app"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

stop_switcher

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
