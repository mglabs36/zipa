import SwiftUI

struct ProjeNotu: Hashable { let tur, metin: String }

/// Zip'ten açılıp Zipa düzenine çevrilmiş proje. Klasöründe `kaynak/` (projenin kendisi) ve `zipa.json` (tarif) bulunur.
struct Proje: Identifiable {
    let klasor: URL
    var bilgi: [String: Any]
    var id: String { klasor.lastPathComponent }
    private func yazi(_ k: String) -> String { bilgi[k] as? String ?? "" }
    private func liste(_ k: String) -> [String] { bilgi[k] as? [String] ?? [] }

    /// Kullanıcının Zipa'da değiştirdiği ad ve Bundle ID, projedekinin önüne geçer
    var ad: String { get { bilgi["secilenAd"] as? String ?? yazi("ad") } set { bilgi["secilenAd"] = newValue } }
    var kimlik: String { get { bilgi["secilenKimlik"] as? String ?? yazi("kimlik") } set { bilgi["secilenKimlik"] = newValue } }

    var guncelleme: Bool { get { bilgi["guncelleme"] as? String != "kapali" } set { bilgi["guncelleme"] = newValue ? "acik" : "kapali" } }

    var tur: String { yazi("tur") }
    /// Flutter, React Native, Capacitor ya da web projesi: Mac'te önce iOS projesine çevrilir
    var cerceveli: Bool { bilgi["cerceve"] != nil }
    /// Zipa'da seçilen sürüm. Her yayından sonra kendiliğinden artar.
    var surum: String { get { bilgi["secilenSurum"] as? String ?? yazi("surum") } set { bilgi["secilenSurum"] = newValue } }
    static func surumGecerli(_ s: String) -> Bool { s.range(of: #"^\d{1,6}(\.\d{1,6}){0,2}$"#, options: .regularExpression) != nil }
    /// 1.0 → 1.0.1, 2.3.9 → 2.3.10
    static func sonraki(_ s: String) -> String {
        var p = s.split(separator: ".").compactMap { Int($0) }
        while p.count < 2 { p.append(0) }
        if p.count == 2 { p.append(1) } else { p[2] += 1 }
        return p.map(String.init).joined(separator: ".")
    }
    /// GitHub'dan alındıysa depo ve dal
    var depo: GitHubKaynagi? {
        guard let d = bilgi["kaynakDepo"] as? [String: String], let a = d["depo"], let b = d["dal"] else { return nil }
        return GitHubKaynagi(depo: a, dal: b)
    }
    var enDusuk: String { ProjeBilgi.enDusuk(yazi("enDusuk")) }
    var modul: String { yazi("modul") }
    var swift: String { String(yazi("swift").prefix(1)) }
    var kok: URL { klasor.appendingPathComponent("kaynak").appendingPathComponent(yazi("kok")).standardizedFileURL }
    var kaynaklar: [String] { liste("kaynaklar") }
    var basliklar: [String] { liste("basliklar") }
    var kopru: String? { bilgi["kopru"] as? String }
    var dosyalar: [String: String] { bilgi["dosyalar"] as? [String: String] ?? [:] }
    var simge: URL? { (bilgi["simgeDosyasi"] as? String).flatMap { ProjeBilgi.icinde(yazi("kok"), $0) ? $0 : nil }.map { kok.appendingPathComponent($0) } }
    var notlar: [ProjeNotu] { (bilgi["notlar"] as? [[String: String]] ?? []).map { ProjeNotu(tur: $0["tur"] ?? "", metin: $0["metin"] ?? "") } }

    /// Hiçbir yolda derlenemeyecek projeler
    var engelli: Bool { kaynaklar.isEmpty || notlar.contains { $0.tur == "engel" } }
    /// Apple modülü, widget, storyboard gibi telefondaki derleyicinin yapamadığı bir şey varsa Xcode gerekir
    var macGerekli: Bool { !eksikModuller.isEmpty || notlar.contains { $0.tur == "olmaz" || $0.metin.hasPrefix("Eklenti") } }

    /// Projenin kullandığı ama Zipa'nın içinde bulunmayan modüller. Apple SDK'sı eklenene kadar SwiftUI, UIKit gibi hepsi buraya düşer.
    var eksikModuller: [String] {
        let k = Bundle.main.url(forResource: "MiniSDK", withExtension: nil)?.appendingPathComponent("swift/iphoneos")
        return liste("moduller").filter { m in !(k.map { FileManager.default.fileExists(atPath: $0.appendingPathComponent(m + ".swiftmodule").path) } ?? false) }
    }
}

struct Sorun: LocalizedError { let errorDescription: String?; init(_ m: String) { errorDescription = m } }

@MainActor
final class ProjeDeposu: ObservableObject {
    @Published private(set) var projeler: [Proje] = []
    @Published private(set) var aciliyor = false
    @Published var hata = ""
    /// Dışarıdan ya da GitHub'dan gelen proje açılınca ekranı buna gider
    @Published var acilacak: String?
    nonisolated private static var kok: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Projeler", isDirectory: true) }

    init() { yenile() }

    func yenile() {
        let k = (try? FileManager.default.contentsOfDirectory(at: Self.kok, includingPropertiesForKeys: nil)) ?? []
        projeler = k.compactMap { u in
            guard let v = try? Data(contentsOf: u.appendingPathComponent("zipa.json")), let b = (try? JSONSerialization.jsonObject(with: v)) as? [String: Any] else { return nil }
            return Proje(klasor: u, bilgi: b)
        }.sorted { $0.ad.localizedCaseInsensitiveCompare($1.ad) == .orderedAscending }
    }

    func kaydet(_ p: Proje) {
        try? Self.yaz(p)
        if let i = projeler.firstIndex(where: { $0.id == p.id }) { projeler[i] = p }
    }
    func sil(_ p: Proje) { try? FileManager.default.removeItem(at: p.klasor); Derleyici.unut(p.id); yenile() }

    func gitHubdanAl(_ k: GitHubKaynagi, _ m: MacHesabi) async {
        hata = ""; aciliyor = true
        do { let u = try await MacBaglantisi(m).zipIndir(k); await ekleVeAc(u, kaynak: k, sil: true) } catch { aciliyor = false; hata = error.localizedDescription }
    }
    /// Sonucu ekrana taşıyan ekleme: hata listede görünür, başarılıysa proje açılır
    func ekleVeAc(_ zip: URL, kaynak: GitHubKaynagi? = nil, sil: Bool = false) async {
        hata = ""
        do { acilacak = try await ekle(zip, kaynak: kaynak) } catch { hata = error.localizedDescription }
        if sil { try? FileManager.default.removeItem(at: zip) }
    }

    /// Zip'i açar, projeyi çevirir ve listeye ekler. Aynı proje yeniden gelirse kaynakları yenilenir, seçilen ad ve kimlik korunur.
    func ekle(_ zip: URL, kaynak nereden: GitHubKaynagi? = nil) async throws -> String {
        aciliyor = true; defer { aciliyor = false }
        let eskiler = projeler
        let id = try await Task.detached(priority: .userInitiated) { () throws -> String in
            let fm = FileManager.default, izin = zip.startAccessingSecurityScopedResource()
            defer { if izin { zip.stopAccessingSecurityScopedResource() } }
            try fm.createDirectory(at: Self.kok, withIntermediateDirectories: true)
            let yeni = Self.kok.appendingPathComponent(UUID().uuidString, isDirectory: true), kaynak = yeni.appendingPathComponent("kaynak", isDirectory: true)
            do {
                try fm.createDirectory(at: kaynak, withIntermediateDirectories: true)
                var okuma: NSError?, c: UnsafeMutablePointer<CChar>?
                NSFileCoordinator().coordinate(readingItemAt: zip, options: .withoutChanges, error: &okuma) { u in c = zipa_proje_ac(u.path, kaynak.path) }
                if let okuma { throw okuma }
                defer { zipa_birak(c) }
                guard let c, var b = (try? JSONSerialization.jsonObject(with: Data(bytes: c, count: strlen(c)))) as? [String: Any] else { throw Sorun("Proje okunamadı.") }
                if let h = b["hata"] as? String { throw Sorun(h) }
                if let n = nereden {
                    b["kaynakDepo"] = ["depo": n.depo, "dal": n.dal]
                    if b["tur"] as? String == "Kaynak klasörü" { b["ad"] = n.ad } // zip'in klasör adı her seferinde değişir
                } else if b["tur"] as? String == "Kaynak klasörü", b["kok"] as? String == "." { b["ad"] = zip.deletingPathExtension().lastPathComponent } // üst klasörü olmayan zip
                let tahmin = b["tahmin"] as? [String] ?? []
                if tahmin.contains("ad") { b["ad"] = nereden?.ad ?? (b["kok"] as? String == "." ? zip.deletingPathExtension().lastPathComponent : b["ad"]) }
                if tahmin.contains("kimlik") { b["kimlik"] = ProjeBilgi.kimlikOner(b["ad"] as? String ?? "") }
                let ayni = eskiler.first { ProjeBilgi.ayni($0.bilgi, b) } ?? eskiler.first { nereden != nil && $0.depo?.depo == nereden?.depo && $0.bilgi["tur"] as? String == b["tur"] as? String }
                if let e = ayni { for k in ["secilenAd", "secilenKimlik", "guncelleme"] { b[k] = e.bilgi[k] } }
                // Projede Bundle ID yoksa ilk önerilen kalır; değişirse telefonda ikinci bir uygulama olurdu
                if tahmin.contains("kimlik"), let k = ayni?.bilgi["kimlik"] as? String, !k.isEmpty { b["kimlik"] = k }
                // Yeni kodun sürümü daha ilerideyse o kullanılır
                if let s = ayni?.bilgi["secilenSurum"] as? String, s.compare(b["surum"] as? String ?? "0", options: .numeric) == .orderedDescending { b["secilenSurum"] = s }
                try Self.yaz(Proje(klasor: yeni, bilgi: b))
                if let e = ayni { try? fm.removeItem(at: e.klasor); Task { @MainActor in Derleyici.unut(e.id) } }
                return yeni.lastPathComponent
            } catch { try? fm.removeItem(at: yeni); throw error }
        }.value
        yenile()
        return id
    }
    nonisolated private static func yaz(_ p: Proje) throws { try JSONSerialization.data(withJSONObject: p.bilgi, options: [.prettyPrinted, .sortedKeys]).write(to: p.klasor.appendingPathComponent("zipa.json"), options: .atomic) }
}

/// Projenin büyük simgesinden iOS'un istediği boyları üretir. Xcode'un Assets.car dosyası gerekmez.
enum Simge {
    static let boylar: [(String, CGFloat)] = [("AppIcon60x60@2x.png", 120), ("AppIcon60x60@3x.png", 180), ("AppIcon76x76@2x~ipad.png", 152)]
    /// Yayın sayfasında görünen küçük simge
    static func kucuk(_ kaynak: URL) -> Data? {
        guard let r = UIImage(contentsOfFile: kaynak.path) else { return nil }
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        let alan = CGRect(x: 0, y: 0, width: 176, height: 176)
        return UIGraphicsImageRenderer(size: alan.size, format: f).pngData { _ in r.draw(in: alan) }
    }
    static func uret(_ kaynak: URL, klasor: URL, plist: inout [String: Any]) -> [String: String] {
        guard let r = UIImage(contentsOfFile: kaynak.path) else { return [:] }
        var s: [String: String] = [:]
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true
        for (ad, b) in boylar {
            let y = klasor.appendingPathComponent(ad), alan = CGRect(x: 0, y: 0, width: b, height: b)
            let v = UIGraphicsImageRenderer(size: alan.size, format: f).pngData { _ in r.draw(in: alan) }
            if (try? v.write(to: y)) != nil { s[ad] = y.path }
        }
        plist["CFBundleIcons"] = ["CFBundlePrimaryIcon": ["CFBundleIconFiles": ["AppIcon60x60"]]]
        plist["CFBundleIcons~ipad"] = ["CFBundlePrimaryIcon": ["CFBundleIconFiles": ["AppIcon60x60", "AppIcon76x76"]]]
        return s
    }
}
