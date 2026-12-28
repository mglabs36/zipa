#!/usr/bin/env bash
# Açık kaynak Swift paketinden iPhone temel kütüphanesini alır (swift/) ve telefondaki ayarların aynısıyla örneği derleyip bağlar.
set -euo pipefail
curl -fsSL --retry 5 -o s.pkg "https://download.swift.org/swift-$S-release/xcode/swift-$S-RELEASE/swift-$S-RELEASE-osx.pkg"
pkgutil --check-signature s.pkg | head -4
pkgutil --expand s.pkg p; P=$(ls -d p/*/Payload | head -1); mkdir t; tar -xf "$P" -C t
K=$(dirname "$(find t -type d -path '*usr/lib/swift/iphoneos' | head -1)"); U=$(cd "$K/../../bin" && pwd); echo "KAYNAK $K"
ls "$K/iphoneos" | head -60; ls "$K/iphoneos/Swift.swiftmodule"
gh release download "$MOTOR" -p motor.tar.gz; tar -xzf motor.tar.gz motor/clang-include motor/SWIFT-LISANS.txt
W=swift; mkdir -p $W/iphoneos $W/clang/include
for M in Swift SwiftOnoneSupport; do mkdir -p $W/iphoneos/$M.swiftmodule; cp "$K/iphoneos/$M.swiftmodule/"arm64-apple-ios.{swiftmodule,swiftinterface} $W/iphoneos/$M.swiftmodule/; done
cp -R "$K/shims" $W/shims
(cd motor/clang-include; cp -R __stddef* __stdarg* stddef.h stdarg.h stdint.h stdbool.h limits.h float.h iso646.h stdalign.h stdatomic.h stdnoreturn.h ptrauth.h ptrcheck.h module.modulemap "$OLDPWD/$W/clang/include/" || true)
cp motor/SWIFT-LISANS.txt $W/
D="$K/iphoneos/libswiftCore.dylib"; test -f "$D"; lipo -info "$D"
{ printf -- "--- !tapi-tbd\ntbd-version:     4\ntargets:         [ arm64-ios ]\ninstall-name:    '/usr/lib/swift/libswiftCore.dylib'\nexports:\n  - targets:         [ arm64-ios ]\n    symbols:         [ "
  nm -arch arm64 -gjU "$D" | sort -u | grep -vE '^_OBJC_(META)?CLASS_\$_' | sed "s/.*/'&'/" | paste -sd, - | tr -d '\n'
  printf " ]\n    objc-classes:    [ "; nm -arch arm64 -gjU "$D" | sed -n 's/^_OBJC_CLASS_\$_//p' | sort -u | paste -sd, - | tr -d '\n'; printf " ]\n...\n"; } > $W/libswiftCore.tbd
cp -R $W MiniSDK/swift; du -sh $W/*
c++ -std=c++17 deneme/ayarlar.cpp -o ayarlar; mkdir onbellek
args() { A=(); while IFS= read -r l; do A+=("$l"); done < <(./ayarlar "$@"); }
bagla() { local B=(); for x in "${A[@]}"; do [ "$x" = -adhoc_codesign ] || B+=("$x"); done; "$(xcrun -f ld)" "${B[@]}"; }
args s ornek.o MiniSDK MiniSDK/swift onbellek - - MiniSDK/ornek.swift; echo "--- swift"; "$U/swift-frontend" -frontend "${A[@]}"
args d MiniSDK/kopru.m kopru.o MiniSDK; echo "--- kopru"; "$U/clang" -cc1 "${A[@]}"
args B program MiniSDK ornek.o kopru.o; echo "--- bagla"; bagla
file program; otool -L program
# birden fazla dosyalı örnek proje
Z=deneme/zar; args s zar.o MiniSDK MiniSDK/swift onbellek $Z/Kaynak/Kopru.h $Z/Kaynak/Hesap $(find $Z/Kaynak -name '*.swift' | sort); echo "--- zar swift"; "$U/swift-frontend" -frontend "${A[@]}"
args d $Z/Kaynak/Hesap/Istatistik.m ist.o MiniSDK $Z/Kaynak/Hesap; echo "--- zar objc"; "$U/clang" -cc1 "${A[@]}"
args B zar MiniSDK zar.o ist.o kopru.o; echo "--- zar bagla"; bagla; file zar
