#!/usr/bin/env bash
# Telefon → kilit → Mac derlemesi → kilit → telefonun imzası → Apple codesign denetimi
set -euo pipefail
W="$RUNNER_TEMP/d"; mkdir -p "$W/p/kaynak"; cp -R deneme/saat "$W/p/kaynak/"
printf '%s\n' 'echo "let hazirlik = \"once-$ZIPA_SURUM\"" > Ortak/Olusan.swift' > "$W/p/kaynak/saat/zipa-once.sh"; echo 'echo sonra > "$APP/ek.txt"' > "$W/p/kaynak/saat/zipa-sonra.sh"
c++ -std=c++17 -O1 -w deneme/proje.cpp -o "$W/proje"; "$W/proje" "$W/p/kaynak" > "$W/z.json"
python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));d.update(secilenAd="Benim Saatim",secilenKimlik="com.mglabs.zipa.saatim");json.dump(d,open(sys.argv[2],"w"))' "$W/z.json" "$W/p/zipa.json"
(cd "$W" && zip -qr proje.zip p)
mkdir "$W/k"; cp deneme/kilit.swift "$W/k/main.swift"; swiftc -swift-version 5 "$W/k/main.swift" Kaynak/Uygulama/MacKilidi.swift -o "$W/kilit"
export ZIPA_ANAHTAR; ZIPA_ANAHTAR=$("$W/kilit" anahtar)
"$W/kilit" kilitle "$W/proje.zip" "$W/a"; node mac/kasa.js ac "$W/a" "$W/b"; cmp "$W/proje.zip" "$W/b"; node mac/kasa.js kilitle "$W/b" "$W/c"; "$W/kilit" ac "$W/c" "$W/d"; cmp "$W/b" "$W/d"; echo "kilit iki yönde de açılıyor"
time bash mac/derle.sh "$W/b" "$W/cikti"
mkdir "$W/acik"; unzip -q "$W/cikti/sonuc.zip" -d "$W/acik"; cat "$W/acik/izinler.json"; echo; A=$(ls -d "$W/acik/Payload/"*.app)
plutil -p "$A/Info.plist" | grep -E 'BundleIdentifier|DisplayName'; plutil -p "$A/PlugIns/"*.appex/Info.plist | grep BundleIdentifier
test "$(cat "$A/ek.txt")" = sonra; grep -q "let hazirlik = .once-1.0" "$W/cikti/is/kaynak/saat/Ortak/Olusan.swift"; echo "hazırlık adımları çalıştı"
grep -q ZipaAdres "$A/Saat" && echo "güncelleme bildirimi uygulamada"
# imza kütüphaneleri de kapsasın
F="$A/Frameworks/Ek.framework"; mkdir -p "$F"; echo 'int ek(void){return 1;}' | xcrun -sdk iphoneos clang -target arm64-apple-ios17.0 -dynamiclib -x c - -o "$F/Ek" -install_name @rpath/Ek.framework/Ek; cp "$F/Ek" "$A/Frameworks/libek.dylib"
plutil -create xml1 "$F/Info.plist"; plutil -insert CFBundleIdentifier -string com.ek "$F/Info.plist"; plutil -insert CFBundleExecutable -string Ek "$F/Info.plist"; codesign -f -s - "$F" "$A/Frameworks/libek.dylib"
# Flutter'ın App.framework'ü gibi: tek mimari ama "universal" kapta. Yanına iki mimarili bir kütüphane ve universal eklenti programı.
E="$A/Frameworks/Evrensel.framework"; cp -R "$F" "$E"; lipo -create "$F/Ek" -output "$E/Evrensel"; rm -rf "$E/Ek" "$E/_CodeSignature"; plutil -replace CFBundleIdentifier -string com.evrensel "$E/Info.plist"; plutil -replace CFBundleExecutable -string Evrensel "$E/Info.plist"
echo 'int ek(void){return 1;}' | xcrun -sdk iphonesimulator clang -target x86_64-apple-ios17.0-simulator -dynamiclib -x c - -o "$W/x86" -install_name @rpath/libiki.dylib; codesign -f -s - "$W/x86"; lipo -create "$W/x86" "$F/Ek" -output "$A/Frameworks/libiki.dylib"
X="$A/PlugIns/SaatParca.appex/SaatParca"; lipo -create "$X" -output "$W/parca"; cp "$W/parca" "$X"
for X in "$E/Evrensel" "$A/Frameworks/libiki.dylib" "$X"; do [ "$(xxd -p -l4 "$X")" = cafebabe ]; lipo -info "$X"; done
GITHUB_ENV="$W/ortam" node araclar/ios-hazirla.js; export $(cat "$W/ortam")
node -e 'const f=require("fs"),j=require("crypto").createPrivateKey(f.readFileSync(process.env.RUNNER_TEMP+"/imza.key")).export({format:"jwk"}),b=x=>{x=Buffer.from(x,"base64url");return Buffer.concat([Buffer.alloc(256-x.length),x])};f.writeFileSync(process.env.RUNNER_TEMP+"/nd",Buffer.concat([b(j.n),b(j.d)]),{mode:0o600})'
P="$RUNNER_TEMP/uygulama.mobileprovision"
python3 - "$W/tarif.json" "$P" <<'X'
import json,sys
y={"com.apple.security.application-groups":["group.com.mglabs.zipa.saat"],"sayi":300,"acik":True}
json.dump([{"yer":"Frameworks/Ek.framework","program":"Ek","kimlik":"com.ek","ana":False},{"yer":"Frameworks/libek.dylib","program":"","kimlik":"libek","ana":False},
 {"yer":"Frameworks/Evrensel.framework","program":"Evrensel","kimlik":"com.evrensel","ana":False},{"yer":"Frameworks/libiki.dylib","program":"","kimlik":"libiki","ana":False},
 {"yer":"PlugIns/SaatParca.appex","program":"SaatParca","kimlik":"com.mglabs.zipa.saatim.parca","ana":True,"profil":sys.argv[2],"yetkiler":y},{"yer":"","program":"Saat","kimlik":"com.mglabs.zipa.saatim","ana":True,"profil":sys.argv[2],"yetkiler":y}],open(sys.argv[1],"w"))
X
c++ -std=c++17 -O2 -w deneme/hazir.cpp Kaynak/Motor/Imzalayici.cpp -o "$W/hazir"
"$W/hazir" "$A" "$W/tarif.json" "$RUNNER_TEMP/nd" "$RUNNER_TEMP/imza.cer" Kaynak/Imza/AppleWWDRCAG3.cer Kaynak/Imza/AppleRootCA.cer "$P" "$TEAM_ID" "$W/son.ipa"
mkdir "$W/son"; unzip -q "$W/son.ipa" -d "$W/son"; S=$(ls -d "$W/son/Payload/"*.app)
codesign --verify --deep --strict --verbose=2 "$S"
for X in "$S/Frameworks/Ek.framework" "$S/Frameworks/libek.dylib" "$S/Frameworks/Evrensel.framework" "$S/Frameworks/libiki.dylib" "$S/PlugIns/SaatParca.appex" "$S"; do codesign --verify --strict "$X"; codesign -dv "$X" 2>&1 | grep -E '^Identifier|Sealed'; done
for X in Frameworks/Evrensel.framework/Evrensel Frameworks/libiki.dylib PlugIns/SaatParca.appex/SaatParca; do lipo -info "$S/$X" | grep 'Non-fat.*arm64$'; done; echo "universal parçalar düz arm64 olarak imzalandı"
codesign -d --entitlements - --der "$S" 2>/dev/null | grep -A3 -E 'groups|sayi' | head; ls -lh "$W/son.ipa"
echo "Mac'te derlenen uygulamanın bütün parçaları imza denetiminden geçti"
