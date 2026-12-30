#!/usr/bin/env bash
set -euo pipefail
W="$RUNNER_TEMP/u"; mkdir -p "$W/c" "$W/k"; SDK=$(xcrun --sdk macosx --show-sdk-path); H=$(uname -m)-apple-ios16.0-macabi; D="yukleme-deneme-$GITHUB_RUN_ID"; S=$SDK/System/iOSSupport
SHA=$(git rev-parse HEAD); gh api "repos/$GITHUB_REPOSITORY/git/refs" -f ref="refs/heads/$D" -f sha="$SHA" --silent; trap 'gh api -X DELETE "repos/$GITHUB_REPOSITORY/git/refs/heads/$D" --silent || true' EXIT
xcrun clang++ -target $H -isysroot "$SDK" -iframework "$S/System/Library/Frameworks" -std=c++17 -O1 -w -c Kaynak/Motor/Imzalayici.cpp -o "$W/i.o"
printf '#include "%s/Kaynak/Motor/Motor.h"\nextern "C" bool zipa_derle(const ZipaIs *, const char *, const char *, const char *, char **) { return false; }\nextern "C" void zipa_birak(char *c) { free(c); }\n' "$PWD" > "$W/s.cpp"; xcrun clang++ -target $H -isysroot "$SDK" -std=c++17 -include cstdlib -w -c "$W/s.cpp" -o "$W/s.o"
cp deneme/uctan.swift "$W/k/main.swift"
xcrun swiftc -target $H -sdk "$SDK" -Fsystem "$S/System/Library/Frameworks" -I "$S/usr/lib/swift" -L "$S/usr/lib/swift" -swift-version 5 -suppress-warnings -import-objc-header Kaynak/Motor/Kopru.h "$W/k/main.swift" $(ls Kaynak/Uygulama/*.swift | grep -v ZipaApp.swift) "$W/i.o" "$W/s.o" -lc++ -o "$W/uctan"
(mkdir -p "$W/y/Payload/A.app" "$W/z"; cd "$W/y"; plutil -create xml1 Payload/A.app/Info.plist; plutil -insert CFBundleIdentifier -string com.mglabs.sonuc Payload/A.app/Info.plist; plutil -insert CFBundleExecutable -string A Payload/A.app/Info.plist; echo a > Payload/A.app/A; zip -qr "$W/ios.zip" Payload; cd "$W/z"; echo a > AndroidManifest.xml; zip -q uygulama.apk AndroidManifest.xml; echo '{"kimlik":"com.mglabs.sonuc","kod":7,"surum":"1.0","enAz":24}' > apk.json; zip -q "$W/apk.zip" uygulama.apk apk.json)
perl -e 'alarm 900; exec @ARGV' "$W/uctan" "$W/c" "$D" || { sleep 15; python3 - <<'Q'
import glob, json, os
for f in sorted(glob.glob(os.path.expanduser("~/Library/Logs/DiagnosticReports/uctan*.ips")))[-1:]:
    d = json.loads(open(f).read().split("\n", 1)[1]); t = d["threads"][d.get("faultingThread", 0)]
    print("ÇÖKME", d.get("exception"), d.get("asi")); [print("  ", d["usedImages"][x["imageIndex"]].get("name"), x.get("symbol", "")[:150]) for x in t["frames"][:16]]
Q
exit 1; }
echo "== Mac tarafı paketleri tamamlıyor"
for P in muzik zipa; do bash mac/uzak.sh "$W/c/$P.zip"; mkdir "$W/$P"; unzip -q "$W/c/$P.zip" -d "$W/$P"; done
Z=$(dirname "$(find "$W/zipa" -maxdepth 4 -name project.yml | head -1)"); [ "$(cat "$Z/README.md")" = "deneme ş" ]; [ -f "$Z/deneme/hazir2.cpp" ]; [ ! -e "$Z/deneme/hazir.cpp" ]; [ ! -e "$Z/deneme/kilit.swift" ]; ls "$Z/Yeni Klasör"; du -sh "$W/muzik"
for P in swiftui web; do bash mac/derle.sh "$W/c/$P.zip" "$W/d-$P" > "$W/$P.log" 2>&1 || { tail -40 "$W/$P.log"; exit 1; }; unzip -l "$W/d-$P/sonuc.zip" | grep -E 'app/Info.plist'; echo "$P şablonu derlendi"; done
echo "HEPSİ TAMAM"
