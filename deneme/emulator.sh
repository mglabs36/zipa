#!/usr/bin/env bash
# İmzalı APK'yı gerçek Android'de dener: kurulum, açılış, "Güncelleme var", izin, güncelleme, verinin kalması
set -euo pipefail
P=com.mglabs.zipa.turdene; SDK="$ANDROID_HOME"; BT=$(ls -d "$SDK"/build-tools/*/ | grep -E '/[0-9.]+/$' | sort -V | tail -1); mkdir -p ekran
"$BT/apksigner" verify --verbose --print-certs --min-sdk-version 24 apk/web1.apk | grep -v WARNING | head -12; "$BT/apksigner" verify --print-certs --min-sdk-version 24 apk/web1.apk | grep -q "SHA-256 digest: $(cat apk/parmak.txt)"
"$BT/zipalign" -c -P 16 4 apk/web1.apk; echo "== imza geçerli"
yes | "$SDK/cmdline-tools/latest/bin/sdkmanager" --install emulator platform-tools "system-images;android-$API;google_apis;x86_64" > /dev/null 2>&1 || true
export PATH="$SDK/platform-tools:$SDK/emulator:$PATH"; echo no | "$SDK/cmdline-tools/latest/bin/avdmanager" create avd -f -n d -k "system-images;android-$API;google_apis;x86_64" > /dev/null
AV="$HOME/.android/avd"; [ -d "$AV/d.avd" ] || export ANDROID_AVD_HOME="$HOME/.config/.android/avd"
emulator -avd d -no-window -no-audio -no-boot-anim -gpu swiftshader_indirect -memory 3072 > emu.log 2>&1 &
timeout 400 adb wait-for-device; for i in $(seq 100); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break; sleep 4; done; sleep 10; echo "== Android $(adb shell getprop ro.build.version.release)"
cek() { adb exec-out screencap -p > "ekran/$1.png"; }
bul() { for i in $(seq "${2:-20}"); do adb shell uiautomator dump /sdcard/u.xml > /dev/null 2>&1 || true; adb pull /sdcard/u.xml u.xml > /dev/null 2>&1 || true
  X=$(python3 - "$1" <<'Q'
import re, sys
try: m = open("u.xml", encoding="utf-8").read()
except OSError: sys.exit()
for n in re.findall(r"<node [^>]*>", m):
    t = re.search(r' text="([^"]*)"', n)
    if t and " bounds=" in n and re.fullmatch(sys.argv[1], t[1], re.I): b = list(map(int, re.findall(r"\d+", re.search(r'bounds="([^"]*)"', n)[1]))); print((b[0] + b[2]) // 2, (b[1] + b[3]) // 2); break
Q
); [ -z "$X" ] || return 0; sleep 2; done; echo "bulunamadı: $1"; cek hata; grep -oE ' text="[^"]+"' u.xml | head -20; adb logcat -d | grep -E 'AndroidRuntime|com.mglabs' | tail -20; return 1; }
bas() { bul "$1" "${2:-20}"; adb shell input tap $X; echo "  basıldı: $1"; }
kod() { adb shell dumpsys package $P | grep -oE 'versionCode=[0-9]+' | head -1; }
adb install apk/web1.apk; kod; adb logcat -c; adb shell monkey -p $P -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
bul "Güncelleme var" 30; cek 1-soru; grep -oE ' text="[^"]+"' u.xml; bas "Güncelle"
bul "Bir kez izin ver" 30; cek 2-izin; adb shell appops set $P REQUEST_INSTALL_PACKAGES allow; sleep 1
if adb shell pidof $P > /dev/null; then bas "Ayarı aç"; sleep 4; cek 3-ayar; adb shell input keyevent BACK; else echo "izin değişince uygulama kapandı"; adb shell monkey -p $P -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1; bas "Güncelle" 30; fi
bul "update|install|güncelle|yükle" 40; cek 4-kur; adb shell input tap $X; for i in $(seq 30); do [ "$(kod)" = versionCode=29000002 ] && break; sleep 2; done; kod; [ "$(kod)" = versionCode=29000002 ]
sleep 3; adb shell monkey -p $P -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1; sleep 8; cek 5-yeni; adb shell pidof $P > /dev/null; ! adb logcat -d | grep 'FATAL EXCEPTION'; echo "== güncellendi ve açıldı"
adb emu kill || true
