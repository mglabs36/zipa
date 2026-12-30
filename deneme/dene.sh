#!/usr/bin/env bash
# Telefondaki motorun ayarlarını bilgisayardaki clang ve ld64.lld ile dener.
set -euo pipefail
cd "$(dirname "$0")/.."; T=$(mktemp -d); LLD=$(ls -d /usr/lib/llvm-*/bin/ld64.lld 2>/dev/null | tail -1 || command -v ld64.lld)
c++ -std=c++17 deneme/ayarlar.cpp -o $T/a
mapfile -t D < <($T/a d MiniSDK/ornek.m $T/o.o MiniSDK); clang -cc1 -Werror "${D[@]}"
mapfile -t D < <($T/a d MiniSDK/kopru.m $T/k.o MiniSDK); clang -cc1 -Werror "${D[@]}"
mapfile -t B < <($T/a b $T/o.o $T/uyg MiniSDK); $LLD "${B[@]}"
# zip açma, projeyi tanıma ve Objective-C bölümünü başlık klasörüyle derleme
c++ -std=c++17 deneme/proje.cpp -o $T/p
python3 -I deneme/bozuk.py $T/p
python3 -I deneme/turler.py $T/p
for B in mac/*.sh deneme/*.sh; do bash -n "$B"; done
bash deneme/uzak.sh
(cd deneme && zip -qr $T/zar.zip zar) && mkdir $T/zar && $T/p $T/zar.zip $T/zar > $T/zar.json
python3 - $T/zar.json <<'P'
import json, sys
d = json.load(open(sys.argv[1])); print(d)
assert d["kimlik"] == "com.mglabs.zipa.zar" and d["ad"] == "Zar" and len(d["kaynaklar"]) == 4 and d["moduller"] == [] and d["notlar"] == []
assert d["simgeDosyasi"].endswith("zar.png") and d["kopru"] == "Kaynak/Kopru.h" and d["basliklar"] == ["Kaynak", "Kaynak/Hesap"]
P
# zip'in dışını gösteren yollar tarife girmesin, zip içindeki ortak klasör çalışsın
mkdir -p $T/k/gelen/P/S $T/k/gelen/Ortak $T/k/baska; echo 'let a = 1' | tee $T/k/gelen/P/S/a.swift $T/k/gelen/Ortak/b.swift > $T/k/baska/sir.swift; echo '<plist/>' > $T/k/baska/I.plist
cat > $T/k/gelen/P/project.yml <<Y
targets:
  K:
    type: application
    platform: iOS
    sources: [S, ../Ortak, ../../baska, {path: ../../baska, type: folder}, $T/k/baska/sir.swift]
    settings: {base: {PRODUCT_BUNDLE_IDENTIFIER: a.b, INFOPLIST_FILE: ../../baska/I.plist, SWIFT_OBJC_BRIDGING_HEADER: ../../baska/sir.swift}}
Y
$T/p $T/k/gelen > $T/k.json
python3 - $T/k.json <<'P'
import json, sys
d = json.load(open(sys.argv[1])); assert d["kaynaklar"] == ["../Ortak/b.swift", "S/a.swift"] and d["dosyalar"] == {} and "kopru" not in d and "bilgiDosyasi" not in d, d
assert any("Zip'in dışını" in n["metin"] for n in d["notlar"]), d
P
mapfile -t D < <($T/a d deneme/zar/Kaynak/Hesap/Istatistik.m $T/i.o MiniSDK deneme/zar/Kaynak/Hesap); clang -cc1 -Werror "${D[@]}"
# "universal" kabındaki programların imzası
c++ -std=c++17 -O1 -g -fsanitize=address,undefined -w deneme/evrensel.cpp -o $T/ev && $T/ev $T/uyg
file $T/uyg; ls -l $T/uyg; echo $T
