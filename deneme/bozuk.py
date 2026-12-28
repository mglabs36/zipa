# Bozuk ve kötü niyetli zip'leri proje çeviriciye verir: bozuk.py <proje programı>
# Program her seferinde kısa sürede, telefondaki iş parçacığı kadar küçük (512 KB) yığınla ve az bellekle yanıt vermeli.
import json, resource, struct, subprocess, sys, tempfile, zipfile, os
prog = os.path.abspath(sys.argv[1]); t = tempfile.mkdtemp()
def sinir():
    resource.setrlimit(resource.RLIMIT_STACK, (512 << 10, 512 << 10)); resource.setrlimit(resource.RLIMIT_AS, (1 << 30, 1 << 30)); resource.setrlimit(resource.RLIMIT_CPU, (10, 10))
def dene(ad, zip_, hatali=None):
    k = os.path.join(t, ad); r = subprocess.run([prog, zip_, k], capture_output=True, preexec_fn=sinir)
    assert r.returncode == 0, f"{ad}: çöktü ({r.returncode}) {r.stderr[-300:]}"
    d = json.loads(r.stdout.decode("utf-8", "replace"), strict=False)
    if hatali is not None: assert ("hata" in d) == hatali, (ad, str(d)[:300])
    return d
def zip_yap(ad, dosyalar):
    y = os.path.join(t, ad + ".zip")
    with zipfile.ZipFile(y, "w", zipfile.ZIP_DEFLATED) as z:
        for a, v in dosyalar.items(): z.writestr(a, v)
    return y
kod = {"P/a.swift": "import UIKit\n"}
hedef = "targets:\n  K:\n    type: application\n    platform: iOS\n    sources: [.]\n"
yml = {
    "kapanis": "a: [}\n" + hedef, "kapanis2": "a: {]\n" + hedef, "yari": "a: [1, {b: \"\n",
    "derin-liste": "a: " + "[" * 200000, "derin-harita": "a: " + "{a: " * 100000, "derin-tire": "- " * 100000 + "a",
    "derin-girinti": "".join(" " * i + "a:\n" for i in range(1200)), "uzun-liste": "a: [\n" + "b,\n" * 200000, "isaret": "a: " + "& " * 400000,
    "cogalan": hedef + "    settings:\n      A: " + "$(A)" * 200 + "\n      PRODUCT_NAME: $(A)\n",
    "bos-cogalan": hedef + "    settings:\n" + "".join(f"      A{i}: " + f"$(A{i + 1})" * 500 + "\n" for i in range(12)) + "      PRODUCT_NAME: $(A0)\n",
    "desen": hedef.replace("[.]", "[{path: ., excludes: ['" + "*a" * 30 + "b', '" + "**/" * 100000 + "x']}]"),
}
for ad, m in yml.items(): dene(ad, zip_yap(ad, {**kod, "P/" + "a" * 100 + ".swift": "", "P/project.yml": m}))
for ad, m in {"json-derin": "[" * 500000, "json-kapanis": '{"images": [}'}.items(): dene(ad, zip_yap(ad, {**kod, "P/A.xcassets/B.imageset/Contents.json": m}))
for ad, m in {"plist-derin": "(" * 500000, "plist-harita": "{a=" * 300000, "plist-yari": '{objects={A="'}.items(): dene(ad, zip_yap(ad, {**kod, "P/P.xcodeproj/project.pbxproj": m}))
dene("saglam", zip_yap("saglam", {**kod, "P/project.yml": hedef}), hatali=False)
# başlığında boyu yanlış yazan zip'ler
def boyu_boz(ad, yontem, boy):
    y = os.path.join(t, ad + ".zip")
    with zipfile.ZipFile(y, "w", yontem) as z: z.writestr("a.swift", "x" * 1000)
    b = bytearray(open(y, "rb").read()); m = b.rfind(b"PK\x01\x02"); b[m + 24:m + 28] = struct.pack("<I", boy); open(y, "wb").write(b); return y
dene("boy-sifir", boyu_boz("boy-sifir", zipfile.ZIP_STORED, 0), hatali=True)
dene("boy-buyuk", boyu_boz("boy-buyuk", zipfile.ZIP_DEFLATED, 0x3fffffff), hatali=True)
print("Bozuk proje denemeleri tamam")
