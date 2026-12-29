#!/usr/bin/env bash
# Güncelleme denemesi için ikinci sürümü geçici bir dala koyar
set -euo pipefail
T=$(mktemp -d); cp apk/web2.apk "$T"; cd "$T"; git init -q -b g; python3 - "apk-deneme-$GITHUB_RUN_ID" <<'Q'
import hashlib, json, os, sys
v = open("web2.apk", "rb").read(); r = os.environ["GITHUB_REPOSITORY"]
json.dump({"ad": "Tür Dene", "kimlik": "com.mglabs.zipa.turdene", "surum": "9.9", "yayin": 1, "not": "Yeni özellik", "kod": 29000002, "apk": f"https://raw.githubusercontent.com/{r}/{sys.argv[1]}/web2.apk", "boy": len(v), "ozet": hashlib.sha256(v).hexdigest()}, open("android.json", "w"), ensure_ascii=False)
Q
git add -A; git -c user.name=d -c user.email=d@d commit -qm deneme; git push -qf "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY.git" "g:refs/heads/apk-deneme-$GITHUB_RUN_ID"
