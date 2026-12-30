// Info.plist birleştirmesini bilgisayarda dener: bilgi <zipa.json> <proje kökü>
import Foundation
var b = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))) as! [String: Any]
let kok = URL(fileURLWithPath: CommandLine.arguments[2])
func esit(_ a: Any?, _ b: NSObject, _ ne: String) { if (a as? NSObject) != b { print("HATA \(ne): \(String(describing: a))"); exit(1) } }
var p = ProjeBilgi.olustur(b, kok: kok, ad: "Yeni Ad", kimlik: "com.a.b")
esit(p["CFBundleDisplayName"], "Yeni Ad" as NSString, "ad"); esit(p["CFBundleIdentifier"], "com.a.b" as NSString, "kimlik")
esit(p["UISupportedInterfaceOrientations"], ["UIInterfaceOrientationPortrait"] as NSArray, "yön")
b["enDusuk"] = "15.0"; b["ekBilgi"] = ["Surum": "$(MARKETING_VERSION)-${PRODUCT_BUNDLE_IDENTIFIER} $5", "L": ["$(PRODUCT_NAME)", 3], "UIFileSharingEnabled": true, "Bos": NSNull()] as [String: Any]
p = ProjeBilgi.olustur(b, kok: kok, ad: "A", kimlik: "com.a.b")
esit(p["Surum"], "1.0-com.a.b $5" as NSString, "değişken"); esit(p["L"], ["Zar", 3] as NSArray, "liste"); esit(p["UIFileSharingEnabled"], true as NSNumber, "mantık"); esit(p["MinimumOSVersion"], "16.0" as NSString, "en düşük")
func dogru(_ d: Bool, _ ne: String) { if !d { print("HATA \(ne)"); exit(1) } }
dogru(ProjeBilgi.disariTasan(b) == nil, "normal proje dışarı taşıyor sayıldı")
dogru(ProjeBilgi.icinde("P", "../Ortak/a.swift") && ProjeBilgi.icinde(".", ".") && !ProjeBilgi.icinde("P", "../../x") && !ProjeBilgi.icinde(".", "a/../../x"), "yol sınırı")
for (k, v) in [("kaynaklar", ["../../x.swift"] as Any), ("dosyalar", ["x": "../../../x"]), ("dosyalar", ["../x": "x"]), ("simgeDosyasi", "../../x.png")] { var d = b; d[k] = v; dogru(ProjeBilgi.disariTasan(d) != nil, "dışarı taşan \(k)") }
UserDefaults.standard.removeObject(forKey: "kimlikOneki"); ProjeBilgi.onekSec(sahip: "arkadas"); let onek1 = ProjeBilgi.onek; ProjeBilgi.onekSec(sahip: nil)
dogru(onek1.hasPrefix("com.zipa") && onek1.count == 15 && ProjeBilgi.onek == onek1 && ProjeBilgi.kimlikOner("Oyun") == onek1 + "oyun", "başka hesapta kendine özel, değişmeyen önek \(onek1)"); ProjeBilgi.onekSec(sahip: "mglabs36")
dogru(ProjeBilgi.kimlikOner("3310 Yılan Şöleni") == "com.mglabs.3310yilansoleni" && ProjeBilgi.kimlikOner("!") == "com.mglabs.uygulama", "Bundle ID önerisi")
dogru(ProjeBilgi.ayni(b, b) && !ProjeBilgi.ayni(["hedef": "kaynak", "kimlik": ""], ["hedef": "kaynak", "kimlik": ""]), "aynı proje")
let gecici = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
func paket(_ ana: String, _ ek: String) throws -> URL {
    let k = gecici.appendingPathComponent(UUID().uuidString), app = k.appendingPathComponent("Payload/A.app"), e = app.appendingPathComponent("PlugIns/E.appex")
    try FileManager.default.createDirectory(at: e, withIntermediateDirectories: true)
    for (u, i) in [(app, ana), (e, ek)] { try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": i], format: .binary, options: 0).write(to: u.appendingPathComponent("Info.plist")) }
    return k
}
let iyi = try paket("com.a.b", "com.a.b.ek"), baska = try paket("com.a.baska", "com.a.baska.ek"), ekiBaska = try paket("com.a.b", "com.a.bc")
dogru(ProjeBilgi.kimlikSorunu(iyi, beklenen: "com.a.b") == nil, "doğru Bundle ID geri çevrildi")
for k in [baska, ekiBaska, gecici] { dogru(ProjeBilgi.kimlikSorunu(k, beklenen: "com.a.b") != nil, "yanlış Bundle ID kabul edildi") }
let kd = KodDosyasi(klasor: gecici.appendingPathComponent("kod"), uzanti: "swift", ornek: "örnek")
dogru(kd.oku() == "örnek", "ilk kod"); try kd.yaz("let ş = \"1\"\n"); dogru(kd.oku() == "let ş = \"1\"\n", "kod saklanmadı")
try kd.yaz(""); dogru(kd.oku() == "", "boş kod"); try kd.yaz("örnek"); dogru(KodDosyasi(klasor: kd.klasor, uzanti: "swift", ornek: "yeni").oku() == "yeni", "örneğe dönüş")
let gun = { (n: Double) in Date(timeIntervalSince1970: 1_800_000_000 + n * 86400) }
dogru(Bitis.secilen([gun(-5), gun(300), gun(12)], simdi: gun(0)) == gun(12) && Bitis.secilen([gun(-5), gun(300)], simdi: gun(0)) == gun(300), "yenilenen imzada eski tarih kaldı")
dogru(Bitis.secilen([gun(-5), gun(-2)], simdi: gun(0)) == gun(-2) && Bitis.secilen([]) == nil, "biten imza")
dogru(Bitis.github(baslik: nil, kod: 200, sunucu: "api.github.com") == .sil, "süresiz anahtarda eski tarih kaldı")
dogru(Bitis.github(baslik: nil, kod: 401, sunucu: "api.github.com") == .ayni && Bitis.github(baslik: nil, kod: 200, sunucu: "uploads.github.com") == .ayni && Bitis.github(baslik: nil, kod: 200, sunucu: nil) == .ayni, "tarih yanlış yerde silindi")
for s in ["2027-01-15 08:00:00 UTC", "2027-01-15 11:00:00 +0300"] { dogru(Bitis.github(baslik: s, kod: 200, sunucu: "api.github.com") == .yeni(gun(0)), "tarih okunamadı: \(s)") }
// Depo ağacı
dogru(DepoAgaci.ozet(Data("merhaba\n".utf8)) == "e995d8e1c89654fd0a6453c2da61fb6e9da262e6", "git özeti")
let dk = gecici.appendingPathComponent("depo"); try FileManager.default.createDirectory(at: dk.appendingPathComponent("alt"), withIntermediateDirectories: true)
func yz(_ y: String, _ m: String) throws { try Data(m.utf8).write(to: dk.appendingPathComponent(y)) }
try yz("a.txt", "merhaba\n"); try yz("alt/ş.txt", "crlf\r\n"); try yz("bos.bin", ""); try yz("yer.png", "")
let tj: [String: Any] = ["truncated": false, "tree": [["type": "blob", "path": "a.txt", "sha": "e995d8e1c89654fd0a6453c2da61fb6e9da262e6", "mode": "100644", "size": 8], ["type": "blob", "path": "alt/ş.txt", "sha": "x", "mode": "100644", "size": 5], ["type": "blob", "path": "bos.bin", "sha": "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391", "mode": "100644", "size": 0], ["type": "blob", "path": "yer.png", "sha": "y", "mode": "100644", "size": 99], ["type": "blob", "path": "bag", "sha": "z", "mode": "120000", "size": 3], ["type": "blob", "path": "../kac", "sha": "z", "mode": "100644", "size": 3], ["type": "tree", "path": "alt"]]]
var ag = DepoAgaci.oku(tj, sha: "s")!; dogru(ag.dosyalar.count == 4 && DepoAgaci.oku(["truncated": true, "tree": []], sha: "s") == nil, "ağaç okuma")
ag.dosyalar["yer.png"]!.bos = true; ag.esitle(dk); dogru(ag.degisenler(dk) == [], "yeni inen depo değişmiş sayıldı: \(ag.degisenler(dk))")
try yz("a.txt", "merhabA\n"); try yz("yeni.txt", "1"); dogru(ag.degisenler(dk) == ["a.txt", "yeni.txt"], "değişen dosyalar: \(ag.degisenler(dk))")
func agac(_ l: [String]) -> DepoAgaci { DepoAgaci(sha: "s", dosyalar: Dictionary(uniqueKeysWithValues: l.map { ($0, DepoAgaci.Dosya(sha: "s", mod: "100644", boy: 10)) })) }
dogru(agac(["ios/A.xcodeproj/project.pbxproj", "package.json", "x/project.yml"]).surumDosyasi() == "package.json" && agac(["project.godot", "export_presets.cfg"]).surumDosyasi() == "export_presets.cfg" && agac(["A.xcodeproj/project.pbxproj", "package.json"]).surumDosyasi() == "A.xcodeproj/project.pbxproj", "sürüm dosyası")
for (y, m, v) in [("project.yml", "    MARKETING_VERSION: \"2.6.0\"", "2.6.0"), ("a/project.pbxproj", "MARKETING_VERSION = 1.4;", "1.4"), ("project.godot", "config/version=\"2.0\"", "2.0"), ("pubspec.yaml", "name: a\nversion: 1.2.3+4", "1.2.3"), ("package.json", "{\"version\": \"2.2.0\"}", "2.2.0")] { dogru(DepoAgaci.surum(y, m) == v, "sürüm \(y)") }
dogru(DepoAgaci.klasordenSha("mglabs36-mg-bilge-d9e881f/x") == "d9e881f" && DepoAgaci.klasordenSha("Benim-Projem") == nil, "klasörden işlem")
let gr = Set(agac(["project.godot", "a.gd", "v/simge.png", "x.swift", "export_presets.cfg"]).gerekliler()!); dogru(gr == ["project.godot", "v/simge.png", "export_presets.cfg"], "gerekli dosyalar \(gr)")
dogru(agac(["app/build.gradle.kts", "build.gradle.kts", "settings.gradle.kts"]).surumDosyasi() == "app/build.gradle.kts" && DepoAgaci.surum("app/build.gradle", "versionCode 3\n versionName '2.5'") == "2.5" && DepoAgaci.surum("app/build.gradle.kts", "versionName = \"1.0.${x}\"") == nil, "Gradle sürümü")
dogru(ProjeBilgi.androidKimligi("com.mg-labs.3310") == "com.mg_labs.a3310" && ProjeBilgi.androidKimligiGecerli("com.a.b_1") && !ProjeBilgi.androidKimligiGecerli("com.a-b.c") && !ProjeBilgi.androidKimligiGecerli("com.1a"), "Android kimliği")
dogru(HataAciklama.bul("e: file.kt:3:5 Unresolved reference 'Foo'.").first?.contains("Foo") == true, "Kotlin hatası")
dogru(YuklemeKurali.gizli("a/zipa-apk-anahtari.json", Data()) && YuklemeKurali.gizli("a/x.json", Data("{\"zipa\":\"apk-anahtari\"}".utf8)) && !YuklemeKurali.gizli("a/x.json", Data("{}".utf8)), "APK anahtarı yedeği yüklenebiliyor")
// Hata açıklamaları
for (h, b) in [("a.swift:3:1: error: cannot find 'Foo' in scope", "Foo"), ("error: No such module 'Alamofire'", "Alamofire"), ("ld: framework 'Abc' not found", "Abc"), ("npm error code ERESOLVE", "npm"), ("error: 'x' is only available in iOS 18.0 or newer", "18.0"), ("SCRIPT ERROR: Parse Error: Expected end of file", "Expected end")] { let l = HataAciklama.bul(h); dogru(l.first?.contains(b) == true && !l[0].contains("$"), "açıklama: \(h) \(l)") }
dogru(HataAciklama.bul("her şey yolunda") == [], "gereksiz açıklama")
// Yükleme kuralları: anahtar içeren dosya geçmez
for (y, m, g) in [("a/AuthKey_X.p8", "", true), (".env", "", true), (".env.example", "", false), ("a.swift", "let t = \"github_pat_" + String(repeating: "a", count: 40) + "\"", true), ("k.txt", "-----BEGIN PRIVATE KEY-----\nMIGTAgEAMBMGByqGSM49AgEG", true), ("a.swift", "yaz github_pat_… buraya", false)] { dogru(YuklemeKurali.gizli(y, Data(m.utf8)) == g, "gizli dosya: \(y)") }
dogru(YuklemeKurali.artik("node_modules/a/b.js") && !YuklemeKurali.artik("a/Pods.swift"), "artık klasör")
_ = try PropertyListSerialization.data(fromPropertyList: p, format: .xml, options: 0)
print("Info.plist birleştirme tamam: \(p.count) anahtar")
