#!/usr/bin/env bash
# Derlenmiş uygulamayı ios-hazirla.js'in aldığı sertifika ve profille Ad Hoc imzalar.
# GitHub'ın geçici makinesinde çalışır; anahtarlar makineyle birlikte yok olur.
set -euo pipefail
APP="$1"; OUT="$PWD/$2"
K="$RUNNER_TEMP/imza.keychain-db"; P="$(openssl rand -hex 16)"; echo "::add-mask::$P"
openssl x509 -inform DER -in "$RUNNER_TEMP/imza.cer" -out "$RUNNER_TEMP/imza.pem"
/usr/bin/openssl pkcs12 -export -inkey "$RUNNER_TEMP/imza.key" -in "$RUNNER_TEMP/imza.pem" -out "$RUNNER_TEMP/imza.p12" -passout "pass:$P"
security create-keychain -p "$P" "$K"; security set-keychain-settings -lut 3600 "$K"; security unlock-keychain -p "$P" "$K"
security import "$RUNNER_TEMP/imza.p12" -k "$K" -P "$P" -T /usr/bin/codesign > /dev/null
for N in G3 G6; do curl -fsSL "https://www.apple.com/certificateauthority/AppleWWDRCA$N.cer" -o "$RUNNER_TEMP/imza.w$N" && security import "$RUNNER_TEMP/imza.w$N" -k "$K" > /dev/null 2>&1 || true; done
security set-key-partition-list -S apple-tool:,apple: -s -k "$P" "$K" > /dev/null
security list-keychains -d user -s "$K" $(security list-keychains -d user | tr -d '"')
ID=$(security find-identity -v -p codesigning "$K" | awk '/[0-9]\)/{print $2; exit}'); test -n "$ID" || { echo "::error::Geçerli imza kimliği bulunamadı"; exit 1; }
W="$(mktemp -d)"; mkdir "$W/Payload"; cp -R "$APP" "$W/Payload/"; X="$W/Payload/$(basename "$APP")"
cp "$RUNNER_TEMP/uygulama.mobileprovision" "$X/embedded.mobileprovision"
# uygulama içi güncellemenin hangi yoldan kurulacağını belirler (imzadan önce yazılır)
/usr/libexec/PlistBuddy -c "Add :ZipaDagitim string adhoc" "$X/Info.plist"
cat > "$W/yetki.plist" <<Y
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>application-identifier</key><string>$TEAM_ID.com.mglabs.zipa</string>
<key>com.apple.developer.team-identifier</key><string>$TEAM_ID</string>
<key>get-task-allow</key><false/>
</dict></plist>
Y
codesign -f -s "$ID" --keychain "$K" --entitlements "$W/yetki.plist" --generate-entitlement-der "$X"
codesign --verify --deep --strict --verbose=1 "$X"
(cd "$W" && /usr/bin/zip -qry "$OUT" Payload)
echo "Ad Hoc imza doğrulandı"
