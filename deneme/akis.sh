#!/usr/bin/env bash
# zipa-derle'deki iş akışının tamamını sahte bir işle dener (akis-dene.yml): hazirla | kontrol
set -euo pipefail; W=$RUNNER_TEMP; R=repos/$GITHUB_REPOSITORY/releases; cd "$GITHUB_WORKSPACE"
if [ "$1" = hazirla ]; then
  G=$W/p/kaynak/g; mkdir -p "$G"; cp deneme/site/icon-512.png "$G/simge.png"
  printf 'config_version=5\n\n[application]\n\nconfig/name="Godot Dene"\nconfig/version="1.3"\nrun/main_scene="res://ana.tscn"\nconfig/features=PackedStringArray("4.8", "Mobile")\nconfig/icon="res://simge.png"\n\n[rendering]\n\nrenderer/rendering_method="mobile"\ntextures/vram_compression/import_etc2_astc=true\n' > "$G/project.godot"
  printf '[gd_scene load_steps=2 format=3]\n\n[ext_resource type="Script" path="res://ana.gd" id="1"]\n\n[node name="Ana" type="Node3D"]\nscript = ExtResource("1")\n' > "$G/ana.tscn"; printf 'extends Node3D\nfunc _ready() -> void: print("a")\n' > "$G/ana.gd"
  g++ -std=c++17 -w deneme/proje.cpp -o "$W/pr"; "$W/pr" "$W/p/kaynak" > "$W/p/zipa.json"; python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));d["apk"]={"kimlik":"com.mglabs.akis","ad":"Akış","surum":"1.0","kod":7,"adres":""};json.dump(d,open(sys.argv[1],"w"))' "$W/p/zipa.json"; (cd "$W" && zip -qr proje.zip p); node mac/kasa.js kilitle "$W/proje.zip" "$W/proje"
  NO=$(gh api "$R" -f tag_name="akis-dene-$GITHUB_RUN_ID" -f name=Deneme -F draft=true -f body=bekliyor --jq .id); echo "no=$NO" >> "$GITHUB_OUTPUT"
  curl -fsS -H "Authorization: Bearer $GH_TOKEN" -H 'Content-Type: application/octet-stream' --data-binary @"$W/proje" "https://uploads.github.com/$R/$NO/assets?name=proje" > /dev/null; exit 0
fi
trap 'gh api -X DELETE "$R/$IS" --silent || true' EXIT
gh api "$R/$IS" --jq '.body, (.assets[]|.name)' | tr '\n' ' ' | sed 's/^/::notice::durum: /'; echo
A=$(gh api "$R/$IS" --jq '.assets[]|select(.name=="sonuc")|.url'); [ -n "$A" ] || { echo '::error::Sonuç gelmedi'; exit 1; }
curl -fsSL -H "Authorization: Bearer $GH_TOKEN" -H 'Accept: application/octet-stream' -o "$W/s" "$A"; node mac/kasa.js ac "$W/s" "$W/s.zip"; unzip -l "$W/s.zip" | grep -E 'uygulama.apk'; echo '::notice::akış tamam'
