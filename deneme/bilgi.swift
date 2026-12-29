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
_ = try PropertyListSerialization.data(fromPropertyList: p, format: .xml, options: 0)
print("Info.plist birleştirme tamam: \(p.count) anahtar")
