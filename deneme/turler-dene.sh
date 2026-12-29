#!/usr/bin/env bash
# Bir proje türünü Mac'te baştan sona dener: turler-dene.sh <capacitor|web|vite|expo|react-native|flutter|godot|kabuk>
set -euo pipefail
W="$RUNNER_TEMP/d"; mkdir -p "$W/p/kaynak"; K="$W/p/kaynak"; T="$1"
case "$T" in
  capacitor) git clone -q --depth 1 https://github.com/mglabs36/3310-yilan-oyunu "$K/yilan" ;;
  web | kabuk) cp -R deneme/site "$K/site" ;;
  vite) (cd "$K" && npm create -y vite@latest vit -- --template react-ts --no-interactive </dev/null) ;;
  expo) (cd "$K" && npx --yes create-expo-app@latest exp --no-install </dev/null) ;;
  react-native) (cd "$K" && npx --yes @react-native-community/cli@latest init RnUyg --skip-install --skip-git-init </dev/null) ;;
  godot) mkdir -p "$K/g"; cp deneme/site/icon-512.png "$K/g/simge.png"
    printf 'config_version=5\n\n[application]\n\nconfig/name="Godot Dene"\nconfig/version="1.3"\nrun/main_scene="res://ana.tscn"\nconfig/features=PackedStringArray("4.8", "Mobile")\nconfig/icon="res://simge.png"\n\n[rendering]\n\nrenderer/rendering_method="mobile"\ntextures/vram_compression/import_etc2_astc=true\n' > "$K/g/project.godot"
    printf '[gd_scene load_steps=2 format=3]\n\n[ext_resource type="Script" path="res://ana.gd" id="1"]\n\n[node name="Ana" type="Node3D"]\nscript = ExtResource("1")\n' > "$K/g/ana.tscn"; printf 'extends Node3D\nfunc _ready() -> void: print("merhaba")\n' > "$K/g/ana.gd" ;;
  flutter) mkdir -p "$K/fl/lib"; printf 'name: fl_uyg\nversion: 1.4.0+3\nenvironment:\n  sdk: ">=3.0.0 <4.0.0"\ndependencies:\n  flutter:\n    sdk: flutter\n  shared_preferences: any\nflutter:\n  uses-material-design: true\n' > "$K/fl/pubspec.yaml"
    printf 'import "package:flutter/material.dart";\nimport "package:shared_preferences/shared_preferences.dart";\nvoid main() async { WidgetsFlutterBinding.ensureInitialized(); await SharedPreferences.getInstance(); runApp(const MaterialApp(home: Text("Merhaba"))); }\n' > "$K/fl/lib/main.dart" ;;
esac
c++ -std=c++17 -O1 -w deneme/proje.cpp -o "$W/proje"; "$W/proje" "$K" > "$W/z.json"; cat "$W/z.json"
python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));d.update(secilenKimlik="com.mglabs.zipa.turdene",secilenAd="Tür Dene");json.dump(d,open(sys.argv[2],"w"))' "$W/z.json" "$W/p/zipa.json"
(cd "$W" && zip -qry proje.zip p); B=$SECONDS
bash mac/derle.sh "$W/proje.zip" "$W/cikti"; echo "süre: $((SECONDS - B)) sn"
mkdir "$W/acik"; unzip -q "$W/cikti/sonuc.zip" -d "$W/acik"; A=$(ls -d "$W/acik/Payload/"*.app)
plutil -p "$A/Info.plist" | grep -E 'BundleIdentifier|DisplayName|ShortVersion|CFBundleIconName'; ls "$A" | head -30; test "$(plutil -extract CFBundleIdentifier raw "$A/Info.plist")" = com.mglabs.zipa.turdene
grep -qr ZipaAdres "$A" && echo "güncelleme bildirimi uygulamada"
case "$T" in
  capacitor) test -f "$A/public/index.html"; test -f "$A/public/js/app.js" ;;
  web | kabuk) test -f "$A/web/js/ana.mjs" ;;
  vite) test -f "$A/web/index.html"; ls "$A/web/assets" | grep -q js ;;
  expo | react-native) test -s "$A/main.jsbundle" ;;
  godot) ls "$A"/*.pck ;;
  flutter) test -d "$A/Frameworks/App.framework/flutter_assets" ;;
esac
[ "$T" = kabuk ] || { echo "$T tamam"; exit 0; }
# Kabuğu simülatörde açıp sayfanın sonucunu bekler; ikinci açılışta localStorage durmalı
cd "$W/cikti/is/kabuk"; xcodebuild -project Uygulama.xcodeproj -scheme Uygulama -configuration Release -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath "$W/sim" CODE_SIGNING_ALLOWED=NO build | tail -3
U=$(xcrun simctl list devices available -j | python3 -c 'import json,sys;print([d["udid"] for r,l in sorted(json.load(sys.stdin)["devices"].items()) if "iOS" in r for d in l if "iPhone" in d["name"]][-1])')
xcrun simctl boot "$U"; xcrun simctl bootstatus "$U" -b | tail -1; xcrun simctl install "$U" "$W/sim/Build/Products/Release-iphonesimulator/Uygulama.app"
KIM=$(plutil -extract CFBundleIdentifier raw "$W/sim/Build/Products/Release-iphonesimulator/Uygulama.app/Info.plist")
cat > "$W/dinle.py" <<'P'
import http.server, json, urllib.parse
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(s):
        print("SONUC", urllib.parse.unquote(s.path[2:]), flush=True); s.send_response(200); s.end_headers()
    def log_message(s, *a): pass
http.server.HTTPServer(("127.0.0.1", 8099), H).serve_forever()
P
python3 "$W/dinle.py" > "$W/sonuc.txt" & D=$!
for n in 1 2; do xcrun simctl launch "$U" "$KIM"; for i in $(seq 60); do [ "$(grep -c SONUC "$W/sonuc.txt")" -ge $n ] && break; sleep 2; done; sleep 3; xcrun simctl terminate "$U" "$KIM"; done
kill $D; cat "$W/sonuc.txt"; python3 - "$W/sonuc.txt" <<'P'
import json, sys
l = [json.loads(x.split(" ", 1)[1]) for x in open(sys.argv[1])]; assert len(l) >= 2, l
assert all(v is True for k, v in l[-1].items() if k != "onceki") and l[-1]["onceki"] == "kaldı", l
P
echo "kabuk tamam"
