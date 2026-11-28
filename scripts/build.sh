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

LOCAL_CERT="GlobeSwitch Local Signing"
local_identity() {
  security find-identity -p codesigning | awk -v name="\"$LOCAL_CERT\"" 'index($0, name) {print $2; exit}'
}
# Самоподписанный сертификат только для подписи программ: ключ — в связке ключей «Вход», доступ — у codesign.
create_local_cert() {
  local tmp pass
  tmp=$(mktemp -d)
  pass=$(uuidgen)  # пароль временного файла на время импорта
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=$LOCAL_CERT" \
    -addext "basicConstraints=critical,CA:false" -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=critical,codeSigning" -keyout "$tmp/key.pem" -out "$tmp/cert.pem" 2>/dev/null
  /usr/bin/openssl pkcs12 -export -name "$LOCAL_CERT" -inkey "$tmp/key.pem" -in "$tmp/cert.pem" \
    -passout "pass:$pass" -out "$tmp/identity.p12"
  security import "$tmp/identity.p12" -k "$HOME/Library/Keychains/login.keychain-db" -P "$pass" \
    -T /usr/bin/codesign >/dev/null
  rm -rf "$tmp"
  echo "Создан сертификат подписи «$LOCAL_CERT» в связке ключей «Вход»."
}

IDENTITY=$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')
# macOS 15 без Apple Development — свой сертификат (создаётся при первой сборке): подпись постоянная, и разрешение
# «Мониторинг ввода» не слетает после пересборки. На macOS 26 — как было.
if [ -z "$IDENTITY" ] && [ "$(sw_vers -productVersion | cut -d. -f1)" -le 15 ]; then
  [ -n "$(local_identity)" ] || create_local_cert
  IDENTITY=$(local_identity)
fi
if [ -n "$IDENTITY" ]; then
  codesign --force --options runtime --sign "$IDENTITY" "$APP" 2>/dev/null
else
  codesign --force --sign - "$APP" 2>/dev/null
  echo "Внимание: нет подписи Apple Development — после каждой пересборки разрешение «Мониторинг ввода» придётся включать заново." >&2
fi
echo "Собрано: $APP"
