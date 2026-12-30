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
    /// Bundle ID ya da Android'deki uygulama kimliği
    var kimlik: String {
        get { apk ? bilgi["secilenApkKimlik"] as? String ?? bilgi["apkKimlik"] as? String ?? ProjeBilgi.androidKimligi(bilgi["secilenKimlik"] as? String ?? yazi("kimlik")) : bilgi["secilenKimlik"] as? String ?? yazi("kimlik") }
        set { bilgi[apk ? "secilenApkKimlik" : "secilenKimlik"] = newValue }
    }
    var kimlikUygun: Bool { apk ? ProjeBilgi.androidKimligiGecerli(kimlik) : Derleyici.kimlikGecerli(kimlik) }

    // MARK: iPhone mu, Android mi
    /// Bu projeden derlenebilenler: "ios", "apk"
    var hedefler: [String] { let l = liste("hedefler"); return l.isEmpty ? ["ios"] : l }
    var ikisiDe: Bool { hedefler.count > 1 }
    /// Şu an Android tarafına mı bakılıyor?
    var apk: Bool { get { hedefler == ["apk"] || (ikisiDe && bilgi["seciliHedef"] as? String == "apk") } set { bilgi["seciliHedef"] = newValue ? "apk" : "ios" } }
    /// Derlemeler iPhone ve Android için ayrı ayrı durur
    static let apkEki = "-apk"
    static func projeNo(_ isNo: String) -> String { isNo.hasSuffix(apkEki) ? String(isNo.dropLast(apkEki.count)) : isNo }
    var isNo: String { apk ? id + Self.apkEki : id }
    /// APK derlemesinin tarife yazılan bilgisi. Sürüm numarası (kod) zamanla hep artar, Android buna bakar.
    mutating func apkHazirla(_ depo: String) {
        let k = kimlik.trimmingCharacters(in: .whitespaces)
        bilgi["apk"] = ["kimlik": k, "ad": ad.trimmingCharacters(in: .whitespaces), "surum": surum, "kod": Int(Date().timeIntervalSince1970 / 60), "adres": guncelleme ? "https://raw.githubusercontent.com/\(depo)/main/yayin/\(k)/android.json" : ""] as [String: Any]
    }
    var apkKodu: Int { (bilgi["apk"] as? [String: Any])?["kod"] as? Int ?? 0 }

    var guncelleme: Bool { get { bilgi["guncelleme"] as? String != "kapali" } set { bilgi["guncelleme"] = newValue ? "acik" : "kapali" } }

    var tur: String { yazi("tur") }
    /// Flutter, React Native, Capacitor ya da web projesi: Mac'te önce iOS projesine çevrilir
    var cerceveli: Bool { bilgi["cerceve"] != nil }
    /// Zipa'da seçilen sürüm. Her yayından sonra kendiliğinden artar.
    var surum: String {
        get { bilgi[apk ? "secilenApkSurum" : "secilenSurum"] as? String ?? (apk ? bilgi["apkSurum"] as? String : nil) ?? yazi("surum") }
        set { bilgi[apk ? "secilenApkSurum" : "secilenSurum"] = newValue }
    }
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
    /// Koddaki son işlemin numarası (eski projelerde klasör adındaki kısa hâli)
    var sha: String? { (bilgi["kaynakDepo"] as? [String: String]).flatMap { $0["sha"] ?? DepoAgaci.klasordenSha(yazi("kok")) } }
    /// Büyük depo: telefonda yalnızca gerekli dosyalar var, kod derlenirken GitHub'dan alınır
    var hafif: Bool { bilgi["hafif"] != nil }
    /// Dosyaları Zipa'da değiştirildi, henüz GitHub'a yüklenmedi
    var yerelDegisti: Bool { get { bilgi["yerelDegisti"] != nil } set { bilgi["yerelDegisti"] = newValue ? "1" : nil } }
    var silinenler: [String] { get { liste("silinen") } set { bilgi["silinen"] = newValue.isEmpty ? nil : newValue } }
    var agac: DepoAgaci? { DepoAgaci.yukle(klasor) }
    /// Zip tek bir klasörle geldiyse projenin (ve deponun) kökü odur
    var depoKokuAdi: String {
        if let k = bilgi["depoKoku"] as? String { return k }
        let k = klasor.appendingPathComponent("kaynak"), l = ((try? FileManager.default.contentsOfDirectory(atPath: k.path)) ?? []).filter { $0 != ".DS_Store" && $0 != "__MACOSX" }
        var b: ObjCBool = false
        return l.count == 1 && FileManager.default.fileExists(atPath: k.appendingPathComponent(l[0]).path, isDirectory: &b) && b.boolValue ? l[0] : ""
    }
    var depoKoku: URL { let k = klasor.appendingPathComponent("kaynak", isDirectory: true), a = depoKokuAdi; return a.isEmpty ? k : k.appendingPathComponent(a, isDirectory: true) }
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
    var engelli: Bool { !apk && (kaynaklar.isEmpty || notlar.contains { $0.tur == "engel" }) }
    /// Apple modülü, widget, storyboard gibi telefondaki derleyicinin yapamadığı bir şey varsa Xcode gerekir
    var macGerekli: Bool { apk || !eksikModuller.isEmpty || notlar.contains { $0.tur == "olmaz" || $0.metin.hasPrefix("Eklenti") } }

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

    /// derle: kod gelince sürüm artırılır ve derleme kendiliğinden başlar
    func gitHubdanAl(_ k: GitHubKaynagi, _ m: MacHesabi, derle: Bool = false) async {
        hata = ""; aciliyor = true; defer { aciliyor = false }
        do {
            let id = try await gitHubdanKur(k, MacBaglantisi(m), artir: derle)
            if derle { derlenecek = id }
            acilacak = id
        } catch { hata = error.localizedDescription }
    }
    private static func suruyorHatasi(_ p: Proje) -> Sorun { Sorun("\(p.ad) şu an derleniyor. Derleme yarıda kalmasın diye kodu yenilenmedi. Bitmesini bekle ya da iptal et, sonra yeniden dene.") }
    private struct TamGerekli: Error {}
    private func gitHubdanKur(_ k: GitHubKaynagi, _ b: MacBaglantisi, artir: Bool) async throws -> String {
        if let p = projeler.first(where: { $0.depo?.depo == k.depo && Derleyici.suruyor($0.id) }) { throw Self.suruyorHatasi(p) }
        let sha = try await b.sonSha(k), agac = try? await b.agac(k.depo, sha)
        // Büyük depo telefona hiç inmez; tanınamazsa ya da telefonda derlenecekse tamamı alınır
        if let agac, agac.toplam > MacBaglantisi.buyuk {
            let g = MacBaglantisi.gecici(); defer { try? FileManager.default.removeItem(at: g) }
            if let hafif = try? await b.hafifIndir(k, agac, g), let id = try? await kur(ad: k.ad, kaynak: k, sha: sha, agac: hafif, hafif: true, artir: artir, doldur: { u in
                for x in try FileManager.default.contentsOfDirectory(at: g, includingPropertiesForKeys: nil) { try FileManager.default.moveItem(at: x, to: u.appendingPathComponent(x.lastPathComponent)) }
                return try Self.coz(zipa_proje_oku(u.path))
            }) { return id }
        }
        let zip = try await b.zipIndir(k.depo, sha); defer { try? FileManager.default.removeItem(at: zip) }
        return try await kur(ad: k.ad, kaynak: k, sha: sha, agac: agac, hafif: false, artir: artir) { u in try Self.coz(zipa_proje_ac(zip.path, u.path)) }
    }
    nonisolated static func coz(_ c: UnsafeMutablePointer<CChar>?) throws -> [String: Any] {
        defer { zipa_birak(c) }
        guard let c, let b = (try? JSONSerialization.jsonObject(with: Data(bytes: c, count: strlen(c)))) as? [String: Any] else { throw Sorun("Proje okunamadı.") }
        if let h = b["hata"] as? String { throw Sorun(h) }
        return b
    }

    /// GitHub'da daha yeni kod olan projeler
    @Published private(set) var yeniKod: Set<String> = []
    private var sonBakis = Date.distantPast
    func yeniKodaBak(_ m: MacHesabi) async {
        guard Date().timeIntervalSince(sonBakis) > 60 else { return }; sonBakis = Date()
        let b = MacBaglantisi(m); var s = Set<String>()
        for p in projeler { if let k = p.depo, let e = p.sha, let y = try? await b.sonSha(k), !y.hasPrefix(e) { s.insert(p.id) } }
        yeniKod = s
    }
    /// Dosyaları değişen, tarifi tazelenecek projeler
    var okunacak = Set<String>()
    func yeniKlasor(ad: String, kimlik: String, doldur: @escaping (URL) throws -> [String: Any]) async throws -> String {
        let id = try await kur(ad: ad, kaynak: nil, sha: nil, agac: nil, hafif: false, artir: false, yepyeni: true, doldur: doldur)
        if var p = projeler.first(where: { $0.id == id }) { if p.ad != ad { p.ad = ad }; if p.kimlik != kimlik { p.kimlik = kimlik }; p.yerelDegisti = true; kaydet(p) }
        return id
    }
    /// Açılınca kendiliğinden derlenecek proje
    var derlenecek: String?

    /// Sonucu ekrana taşıyan ekleme: hata listede görünür, başarılıysa proje açılır
    func ekleVeAc(_ zip: URL, sil: Bool = false) async {
        hata = ""
        do { acilacak = try await ekle(zip) } catch let e as UstuneYazma { ustuneYazilacak = Bekleyen(zip: zip, sil: sil, ad: e.ad); return } catch { hata = error.localizedDescription }
        if sil { try? FileManager.default.removeItem(at: zip) }
    }
    /// Listedeki projede GitHub'a yüklenmemiş değişiklik var; zip onu silmesin diye sorulur
    struct UstuneYazma: Error { let ad: String }
    struct Bekleyen { let zip: URL, sil: Bool, ad: String }
    @Published var ustuneYazilacak: Bekleyen?
    /// ayri: listedekine dokunmadan yanına ekler, ayri değilse onun yerine koyar. nil: vazgeçildi
    func ustuneYaz(_ b: Bekleyen, ayri: Bool?) async {
        ustuneYazilacak = nil
        if let ayri { do { acilacak = try await ekle(b.zip, onayli: true, ayri: ayri) } catch { hata = error.localizedDescription } }
        if b.sil { try? FileManager.default.removeItem(at: b.zip) }
    }

    /// Zip'i açar, projeyi çevirir ve listeye ekler
    func ekle(_ zip: URL, onayli: Bool = false, ayri: Bool = false) async throws -> String {
        aciliyor = true; defer { aciliyor = false }
        return try await kur(ad: zip.deletingPathExtension().lastPathComponent, kaynak: nil, sha: nil, agac: nil, hafif: false, artir: false, yepyeni: ayri, onayli: onayli) { u in
            let izin = zip.startAccessingSecurityScopedResource(); defer { if izin { zip.stopAccessingSecurityScopedResource() } }
            var okuma: NSError?, c: UnsafeMutablePointer<CChar>?
            NSFileCoordinator().coordinate(readingItemAt: zip, options: .withoutChanges, error: &okuma) { z in c = zipa_proje_ac(z.path, u.path) }
            if let okuma { throw okuma }
            return try DisaAktar.geriAl(u, try Self.coz(c))
        }
    }

    /// Aynı proje yeniden gelirse kaynakları yenilenir; seçilen ad, kimlik ve önceki derlemeler korunur.
    private func kur(ad zipAdi: String, kaynak nereden: GitHubKaynagi?, sha: String?, agac: DepoAgaci?, hafif: Bool, artir: Bool, yepyeni: Bool = false, onayli: Bool = true, doldur: @escaping (URL) throws -> [String: Any]) async throws -> String {
        let eskiler = projeler, suren = Set(eskiler.filter { Derleyici.suruyor($0.id) }.map(\.id)), derlenen = Dictionary(uniqueKeysWithValues: eskiler.compactMap { p in Derleyici.sonSurum(p.isNo).map { (p.id, $0) } })
        let (id, eski) = try await Task.detached(priority: .userInitiated) { () throws -> (String, String?) in
            let fm = FileManager.default
            try fm.createDirectory(at: Self.kok, withIntermediateDirectories: true)
            let yeni = Self.kok.appendingPathComponent(UUID().uuidString, isDirectory: true), kaynak = yeni.appendingPathComponent("kaynak", isDirectory: true)
            do {
                try fm.createDirectory(at: kaynak, withIntermediateDirectories: true)
                var b = try doldur(kaynak)
                if let n = nereden {
                    b["kaynakDepo"] = ["depo": n.depo, "dal": n.dal, "sha": sha ?? ""]
                    if b["tur"] as? String == "Kaynak klasörü" { b["ad"] = n.ad } // zip'in klasör adı her seferinde değişir
                } else if b["tur"] as? String == "Kaynak klasörü", b["kok"] as? String == "." { b["ad"] = zipAdi } // üst klasörü olmayan zip
                let tahmin = b["tahmin"] as? [String] ?? []
                if tahmin.contains("ad") { b["ad"] = nereden?.ad ?? (b["kok"] as? String == "." ? zipAdi : b["ad"]) }
                if tahmin.contains("kimlik") { b["kimlik"] = ProjeBilgi.kimlikOner(b["ad"] as? String ?? "") }
                let ayni = yepyeni ? nil : eskiler.first { ProjeBilgi.ayni($0.bilgi, b) } ?? eskiler.first { nereden != nil && $0.depo?.depo == nereden?.depo && $0.bilgi["tur"] as? String == b["tur"] as? String }
                if let e = ayni, suren.contains(e.id) { throw Sorun("\(e.ad) şu an derleniyor. Derleme yarıda kalmasın diye kodu yenilenmedi. Bitmesini bekle ya da iptal et, sonra yeniden dene.") }
                if let e = ayni, !onayli, e.yerelDegisti { throw UstuneYazma(ad: e.ad) }
                if let e = ayni { Self.koru(e.bilgi, &b) }
                // Yeni kodun sürümü daha ilerideyse o kullanılır
                for (secilen, kod) in [("secilenSurum", "surum"), ("secilenApkSurum", "apkSurum")] {
                    if let s = ayni?.bilgi[secilen] as? String, s.compare((b[secilen] ?? b[kod] ?? b["surum"]) as? String ?? "0", options: .numeric) == .orderedDescending { b[secilen] = s }
                }
                if hafif { b["hafif"] = "1" }
                var p = Proje(klasor: yeni, bilgi: b)
                if hafif, !p.macGerekli || p.engelli { throw TamGerekli() }
                if artir, let e = ayni, let s = derlenen[e.id], p.surum.compare(s, options: .numeric) != .orderedDescending { p.surum = Proje.sonraki(s) }
                if let j = p.bilgi.removeValue(forKey: DisaAktar.agacAnahtari) as? Data { try j.write(to: yeni.appendingPathComponent("agac.json")) }
                if var a = agac { if !hafif { a.esitle(p.depoKoku) }; try a.kaydet(yeni) }
                p.bilgi["depoKoku"] = p.depoKokuAdi // kökte tek klasör kalsa da değişmesin
                try Self.yaz(p)
                if let e = ayni { try? fm.removeItem(at: e.klasor) }
                return (yeni.lastPathComponent, ayni?.id)
            } catch { try? fm.removeItem(at: yeni); throw error }
        }.value
        if let eski { Derleyici.tasi(eski, id) }
        yenile()
        return id
    }
    /// Kullanıcının Zipa'da seçtikleri yeni tarife geçer
    nonisolated private static func koru(_ e: [String: Any], _ b: inout [String: Any]) {
        for k in ["secilenAd", "secilenKimlik", "secilenApkKimlik", "guncelleme", "seciliHedef"] where b[k] == nil { b[k] = e[k] }
        // Projede Bundle ID yoksa ilk önerilen kalır; değişirse telefonda ikinci bir uygulama olurdu
        if (b["tahmin"] as? [String] ?? []).contains("kimlik"), let k = e["kimlik"] as? String, !k.isEmpty { b["kimlik"] = k }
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
