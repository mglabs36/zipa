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
    var imzali: Bool { get { bilgi["imzali"] as? Bool ?? false } set { bilgi["imzali"] = newValue } }

    var guncelleme: Bool { get { bilgi["guncelleme"] as? String != "kapali" } set { bilgi["guncelleme"] = newValue ? "acik" : "kapali" } }

    var tur: String { yazi("tur") }
    var surum: String { yazi("surum") }
    var enDusuk: String { ProjeBilgi.enDusuk(yazi("enDusuk")) }
    var modul: String { yazi("modul") }
    var swift: String { String(yazi("swift").prefix(1)) }
    var kok: URL { klasor.appendingPathComponent("kaynak").appendingPathComponent(yazi("kok")).standardizedFileURL }
    var kaynaklar: [String] { liste("kaynaklar") }
    var basliklar: [String] { liste("basliklar") }
    var kopru: String? { bilgi["kopru"] as? String }
    var dosyalar: [String: String] { bilgi["dosyalar"] as? [String: String] ?? [:] }
    var simge: URL? { (bilgi["simgeDosyasi"] as? String).map { kok.appendingPathComponent($0) } }
    var notlar: [ProjeNotu] { (bilgi["notlar"] as? [[String: String]] ?? []).map { ProjeNotu(tur: $0["tur"] ?? "", metin: $0["metin"] ?? "") } }

    /// Hiçbir yolda derlenemeyecek projeler (Flutter, Capacitor)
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
    func sil(_ p: Proje) { try? FileManager.default.removeItem(at: p.klasor); yenile() }

    /// Zip'i açar, projeyi çevirir ve listeye ekler. Aynı proje yeniden gelirse kaynakları yenilenir, seçilen ad ve kimlik korunur.
    func ekle(_ zip: URL) async throws -> String {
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
                let hedef = b["hedef"] as? String, kimlik = b["kimlik"] as? String
                let ayni = eskiler.first { $0.bilgi["hedef"] as? String == hedef && $0.bilgi["kimlik"] as? String == kimlik }
                if let e = ayni { for k in ["secilenAd", "secilenKimlik", "imzali", "guncelleme"] { b[k] = e.bilgi[k] } }
                try Self.yaz(Proje(klasor: yeni, bilgi: b))
                if let e = ayni { try? fm.removeItem(at: e.klasor) }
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
