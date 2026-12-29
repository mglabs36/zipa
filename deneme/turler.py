"""Flutter, React Native, Expo, Capacitor ve web projelerinin tanınması: turler.py <proje programı>"""
import json, os, struct, subprocess, sys, tempfile
prog = sys.argv[1]; t = tempfile.mkdtemp()
png = b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR" + struct.pack(">II", 512, 512) + b"\0" * 20
def bak(ad, dosyalar, /, **bek):
    k = os.path.join(t, ad)
    for y, m in dosyalar.items():
        y = os.path.join(k, y); os.makedirs(os.path.dirname(y), exist_ok=True); open(y, "wb").write(m if isinstance(m, bytes) else (m if isinstance(m, str) else json.dumps(m)).encode())
    d = json.loads(subprocess.run([prog, k], capture_output=True, check=True).stdout)
    for a, b in bek.items(): assert (b in d.get("hata", "") if a == "hata" else d.get(a) == b), (ad, a, b, d)
    return d
pbx = lambda kimlik, ad: '// !$*UTF8*$!\n{objects={P={isa=PBXProject;targets=(T);buildConfigurationList=L;};T={isa=PBXNativeTarget;name=%s;productType="com.apple.product-type.application";buildPhases=(S);buildConfigurationList=L;};S={isa=PBXSourcesBuildPhase;files=();};L={isa=XCConfigurationList;buildConfigurations=(R);};R={isa=XCBuildConfiguration;name=Release;buildSettings={PRODUCT_BUNDLE_IDENTIFIER="%s";PRODUCT_NAME="$(TARGET_NAME)";INFOPLIST_FILE=%s/Info.plist;MARKETING_VERSION="3.1";};};};rootObject=P;}' % (ad, kimlik, ad)
plist = "<plist><dict><key>CFBundleDisplayName</key>\n<string>Güzel Ad</string></dict></plist>"
fl = {"P/pubspec.yaml": "name: deneme_uyg\nversion: 2.3.4+7\ndependencies:\n  flutter:\n    sdk: flutter\n", "P/lib/main.dart": ""}
bak("flutter", fl, cerceve="flutter", kok="P", ad="deneme_uyg", surum="2.3.4", kimlik="com.mglabs.denemeuyg", tahmin=["kimlik"])
ios = {"P/ios/Runner.xcodeproj/project.pbxproj": pbx("com.benim.uyg", "Runner"), "P/ios/Runner/Info.plist": plist, "P/ios/Runner/AppDelegate.swift": "import Flutter"}
bak("flutter-ios", {**fl, **ios}, cerceve="flutter", ad="Güzel Ad", kimlik="com.benim.uyg", surum="2.3.4", hedef="Runner", tahmin=[])
bak("flutter-ornek", {**fl, "P/ios/Runner.xcodeproj/project.pbxproj": pbx("com.example.denemeUyg", "Runner")}, kimlik="com.mglabs.denemeuyg")
bak("dart", {"P/pubspec.yaml": "name: a\n"}, hata="bulunamadı")
rn = {"P/package.json": {"version": "0.0.1", "dependencies": {"react-native": "0.80.0"}}, "P/app.json": {"name": "Rn", "displayName": "Rn Uyg"}}
bak("rn-iossuz", rn, hata="klasörü yok")
bak("rn", {**rn, "P/ios/Rn.xcodeproj/project.pbxproj": pbx("com.benim.rn", "Rn"), "P/ios/Rn/AppDelegate.swift": ""}, cerceve="react-native", kimlik="com.benim.rn", ad="Rn Uyg", surum="3.1", hedef="Rn")
bak("expo", {"P/package.json": {"dependencies": {"expo": "~54", "react-native": "1"}}, "P/app.json": {"expo": {"name": "Ex", "version": "1.2.0", "icon": "./assets/a.png", "ios": {"bundleIdentifier": "com.benim.ex"}}}, "P/assets/a.png": png}, cerceve="expo", kimlik="com.benim.ex", ad="Ex", surum="1.2.0", simgeDosyasi="assets/a.png")
bak("cap", {"P/capacitor.config.ts": "const c = {\n  appId: 'com.benim.cap',\n  appName: \"Cap Uyg\" };", "P/package.json": {"version": "4.5.6"}, "P/index.html": "<title>x</title>", "P/icons/icon-512.png": png}, cerceve="capacitor", kimlik="com.benim.cap", ad="Cap Uyg", surum="4.5.6", simgeDosyasi="icons/icon-512.png")
bak("web", {"P/index.html": "<title>Bizim Oyun</title>", "P/oyun.js": ""}, cerceve="web", kok="P", ad="Bizim Oyun", kimlik="com.mglabs.bizimoyun", surum="1.0")
bak("web-adsiz", {"index.html": "<p>"}, cerceve="web", kok=".", tahmin=["ad", "kimlik"])
bak("vite", {"P/package.json": {"version": "0.0.0", "scripts": {"build": "vite build"}, "devDependencies": {"vite": "7"}}, "P/index.html": "<title>V</title>"}, cerceve="web", kok="P", surum="1.0")
bak("next", {"P/package.json": {"scripts": {"build": "next build"}, "dependencies": {"next": "16"}}}, cerceve="web", kok="P")
gd = 'config_version=5\n\n[application]\n\nconfig/name="Oyunum"\nconfig/version="2.1"\nconfig/features=PackedStringArray("4.8", "Mobile")\nconfig/icon="res://v/simge.png"\n'
pr = '[preset.0]\n\nname="Android"\nplatform="Android"\n\n[preset.1]\n\nname="iOS"\nplatform="iOS"\n\n[preset.1.options]\n\napplication/bundle_identifier="com.benim.oyun"\napplication/short_version=""\n'
bak("godot", {"P/project.godot": gd, "P/export_presets.cfg": pr, "P/v/simge.png": png, "P/e/e.mm": ""}, cerceve="godot", kok="P", ad="Oyunum", kimlik="com.benim.oyun", surum="2.1", simgeDosyasi="v/simge.png", tahmin=[])
bak("godot-ayarsiz", {"P/project.godot": gd}, kimlik="com.mglabs.oyunum", tahmin=["kimlik"])
bak("godot3", {"P/project.godot": "config_version=4\n"}, hata="Godot 3")
bak("godot-cs", {"P/project.godot": gd.replace('"Mobile"', '"C#"')}, hata="C#")
# yerli projeler eskisi gibi kalsın
yml = "targets:\n  K:\n    type: application\n    platform: iOS\n    sources: [.]\n"
assert "cerceve" not in bak("yerli", {"P/project.yml": yml, "P/a.swift": "", "P/index.html": "<title>x</title>", "P/package.json": {"scripts": {"build": "x"}}}, tur="XcodeGen")
assert "cerceve" not in bak("kabuk", {"P/ios/project.yml": yml, "P/ios/a.swift": "", "P/capacitor.config.json": {}, "P/zipa-once.sh": ""}, tur="XcodeGen", kok="P/ios")
assert "cerceve" not in bak("yan", {"P/A.xcodeproj/project.pbxproj": pbx("a.b", "A"), "P/a.swift": "", "P/ornek/pubspec.yaml": "sdk: flutter"}, tur="Xcode")
bak("android-eksik", {"P/app/src/main/AndroidManifest.xml": "", "P/app/src/main/assets/index.html": ""}, hata="settings.gradle")
an = {"P/settings.gradle.kts": "", "P/build.gradle.kts": 'plugins { id("com.android.application") version "8.7" apply false }', "P/app/build.gradle.kts": 'plugins { id("com.android.application") }\nandroid { namespace = "com.a.b"\n// applicationId = "x.y"\napplicationIdSuffix = ".z"\napplicationId = "com.benim.and"\nversionName = "2.4.1" }',
      "P/app/src/main/AndroidManifest.xml": '<manifest><application android:icon="@mipmap/ic_launcher" android:label="@string/app_name"><activity/></application></manifest>', "P/app/src/main/res/values/strings.xml": '<resources><string name="app_name">Benim Uyg</string></resources>', "P/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png": png, "P/app/src/main/assets/index.html": "<title>x</title>", "P/app/src/main/cpp/a.cpp": ""}
bak("android", {k: v for k, v in an.items() if "cpp" not in k}, tur="Android", cerceve="android", kok="P", apkKok="P", apkModul="app", ad="Benim Uyg", kimlik="com.benim.and", surum="2.4.1", hedefler=["apk"], simgeDosyasi="app/src/main/res/mipmap-xxxhdpi/ic_launcher.png", tahmin=[])
bak("android-cpp", an, tur="Android", hedefler=["apk"])
bak("ikisi", {**an, "P/ios/project.yml": yml, "P/ios/a.swift": ""}, tur="XcodeGen", kok="P/ios", apkKok="P", apkKimlik="com.benim.and", apkSurum="2.4.1", hedefler=["ios", "apk"])
bak("cap-android", {"P/capacitor.config.json": {"appId": "com.benim.cap", "appName": "C"}, "P/www/index.html": "", "P/android/settings.gradle": "", "P/android/app/build.gradle": "apply plugin: 'com.android.application'\nandroid { defaultConfig { applicationId \"com.benim.capand\" } }"}, cerceve="capacitor", apkKimlik="com.benim.capand", hedefler=["ios", "apk"], apkKok=None)
bak("rn-android", {**rn, "P/android/settings.gradle": "", "P/android/app/build.gradle": 'apply plugin: "com.android.application"\nandroid { applicationId "com.benim.rna" }'}, cerceve="react-native", hedefler=["apk"], apkKimlik="com.benim.rna")
bak("unity", {"P/ProjectSettings/ProjectVersion.txt": ""}, hata="Unity")
bak("yerli-hedef", {"P/project.yml": yml, "P/a.swift": ""}, hedefler=["ios"])
print("Proje türleri tanınıyor")
