#!/usr/bin/env bash
# Kodun depodan tamamlanması: kendi depomuzun küçük bir paketi, bir değişen, bir yeni, bir silinen dosyayla
set -euo pipefail; B="$(cd "$(dirname "$0")/.." && pwd)"; W="$(mktemp -d)"
paket() { rm -rf "$W/g" "$W/s"; mkdir -p "$W/g/p/ek"; echo degisti > "$W/g/p/ek/0"; echo yeni > "$W/g/p/ek/1"; echo "$1" > "$W/g/p/zipa.json"; rm -f "$W/x.zip"; (cd "$W/g" && zip -qr ../x.zip p); }
A=https://codeload.github.com/mglabs36/zipa-derle/legacy.zip/refs/heads/main
paket '{"ad":"şğ","kok":"U/x","uzak":{"adres":"'$A'","klasor":"U","silinen":["topla.py"],"ek":{"0":"README.md","1":"yeni klasör/ş.txt"}}}'
bash "$B/mac/uzak.sh" "$W/x.zip"; unzip -q "$W/x.zip" -d "$W/s"; cd "$W/s/p"; [ "$(cat kaynak/U/README.md)" = degisti ]; [ "$(cat "kaynak/U/yeni klasör/ş.txt")" = yeni ]; [ ! -e kaynak/U/topla.py ]; [ -f kaynak/U/derle.sh ]; ! grep -q uzak zipa.json
paket '{"uzak":{"adres":"'$A'","klasor":""}}'; bash "$B/mac/uzak.sh" "$W/x.zip"; unzip -q "$W/x.zip" -d "$W/s"; [ -f "$W/s/p/kaynak/derle.sh" ]
for K in '"adres":"https://example.com/a/b/c"' '"adres":"'$A'","ek":{"0":"../../x"}' '"adres":"'$A'","klasor":"../../../x"' '"adres":"'$A'","ek":{"../zipa.json":"a"}'; do paket "{\"uzak\":{\"klasor\":\"U\",$K}}"; ! bash "$B/mac/uzak.sh" "$W/x.zip" >/dev/null 2>&1 || { echo "kabul edildi: $K"; exit 1; }; done
paket '{"ad":"a"}'; cp "$W/x.zip" "$W/y.zip"; bash "$B/mac/uzak.sh" "$W/x.zip"; cmp "$W/x.zip" "$W/y.zip"
cd /; rm -rf "$W"; echo "Kod depodan tamamlanıyor"
