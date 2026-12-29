#!/usr/bin/env bash
# Bir proje türünü Linux'ta APK olarak baştan sona dener: apk-dene.sh <tür>
set -euo pipefail
KOD="${KOD:-29000001}" ADRES="${ADRES:-https://raw.githubusercontent.com/mglabs36/zipa-derle/main/yayin/com.mglabs.zipa.turdene/android.json}"; W="$RUNNER_TEMP/d$KOD"; mkdir -p "$W/p/kaynak"; K="$W/p/kaynak"; T="$1"
. deneme/tur-hazirla.sh
c++ -std=c++17 -O1 -w deneme/proje.cpp -o "$W/proje"; "$W/proje" "$K" > "$W/z.json"; cat "$W/z.json"
python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));assert "apk" in d["hedefler"];d["apk"]={"kimlik":"com.mglabs.zipa.turdene","ad":"Tür Dene & Ç","surum":"4.5.6","kod":int(sys.argv[3]),"adres":sys.argv[4]};json.dump(d,open(sys.argv[2],"w"))' "$W/z.json" "$W/p/zipa.json" "$KOD" "$ADRES"
(cd "$W" && zip -qry proje.zip p); B=$SECONDS
bash mac/apk.sh "$W/proje.zip" "$W/cikti"; echo "süre: $((SECONDS - B)) sn"
mkdir "$W/acik"; unzip -q "$W/cikti/sonuc.zip" -d "$W/acik"; cat "$W/acik/apk.json"; A="$W/acik/uygulama.apk"; BT=$(ls -d "$ANDROID_HOME"/build-tools/*/ | grep -E '/[0-9.]+/$' | sort -V | tail -1)
python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));assert (d["kimlik"],d["surum"],d["kod"],d["ad"])==("com.mglabs.zipa.turdene","4.5.6",int(sys.argv[2]),"Tür Dene & Ç"),d' "$W/acik/apk.json" "$KOD"
"$BT/aapt2" dump xmltree --file AndroidManifest.xml "$A" | grep -A8 -E 'ZipaGuncelleme|zipa.adres' | head -24
"$BT/aapt2" dump xmltree --file AndroidManifest.xml "$A" | grep -q ZipaGuncelleme; "$BT/aapt2" dump permissions "$A" | grep -q REQUEST_INSTALL_PACKAGES
unzip -qo "$A" 'classes*.dex' -d "$W/dex"; grep -qls 'Lcom/zipa/guncelleme/ZipaGuncelleme;' "$W"/dex/*.dex
unzip -l "$A" > "$W/liste.txt"; ! grep -E 'META-INF/.*\.(RSA|SF|DSA)' "$W/liste.txt"
case "$T" in
  capacitor) grep -q assets/public/js/app.js "$W/liste.txt" ;;
  web) grep -q assets/web/js/ana.mjs "$W/liste.txt" ;;
  vite) grep -q 'assets/web/assets/.*js' "$W/liste.txt" ;;
  expo | react-native) grep -q assets/index.android.bundle "$W/liste.txt" ;;
  godot) grep -qE 'libgodot_android.so' "$W/liste.txt"; grep -qE 'assets/(project.binary|_cl_|.*ana\.)' "$W/liste.txt" ;;
  flutter) grep -q assets/flutter_assets "$W/liste.txt" ;;
  maas-hesapla) grep -q assets/index.html "$W/liste.txt" ;;
esac
cp "$A" "$RUNNER_TEMP/$T${EK:-}.apk"; echo "$T tamam"
