#!/bin/bash
# Собирает build/GlobeSwitch.app и подписывает постоянной подписью Apple Development,
# чтобы разрешение «Мониторинг ввода» не слетало после пересборки.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product globe-switch >/dev/null

APP=build/GlobeSwitch.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/globe-switch "$APP/Contents/MacOS/GlobeSwitch"
cp packaging/Info.plist "$APP/Contents/Info.plist"

IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
if [ -n "$IDENTITY" ]; then
  codesign --force --options runtime --sign "$IDENTITY" "$APP" 2>/dev/null
else
  codesign --force --sign - "$APP" 2>/dev/null
  echo "Внимание: нет подписи Apple Development — после каждой пересборки разрешение «Мониторинг ввода» придётся включать заново." >&2
fi
echo "Собрано: $APP"
