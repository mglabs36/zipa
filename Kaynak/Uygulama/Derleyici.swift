import Foundation

enum Dil: String, CaseIterable, Identifiable {
    case swift = "Swift", objc = "Objective-C"
    var id: String { rawValue }
    var uzanti: String { self == .swift ? "swift" : "m" }
    var ornek: String {
        Bundle.main.url(forResource: "ornek", withExtension: uzanti, subdirectory: "MiniSDK").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }
}

enum Derlenecek { case kod(String, Dil), proje(Proje) }

/// Kodu telefonda derleyip IPA'ya çeviren akış.
@MainActor
final class Derleyici: ObservableObject {
    enum Durum: Equatable { case bekliyor, calisiyor, bitti(URL), hata }
    @Published var durum: Durum = .bekliyor
    @Published var gunluk = ""

    /// Ad Hoc imzalı son sonuç; telefona yalnızca bu kurulabilir.
    private(set) var kurulacak: KurulacakUygulama?
    private var son: (is_: Derlenecek, ad: String, kimlik: String, hesap: ImzaHesabi)?

    /// Yeni telefon eklendikten sonra aynı uygulamayı yeniden imzalar.
    func yenidenDerle() -> Bool {
        guard let s = son, durum != .calisiyor else { return false }
        basla(s.is_, ad: s.ad, kimlik: s.kimlik, hesap: s.hesap); return true
    }

    static func kimlikGecerli(_ s: String) -> Bool {
        s.range(of: #"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$"#, options: .regularExpression) != nil
    }

    func basla(_ is_: Derlenecek, ad: String, kimlik: String, hesap: ImzaHesabi?) {
        guard durum != .calisiyor else { return }
        durum = .calisiyor
        kurulacak = nil; son = hesap.map { (is_, ad, kimlik, $0) }
        gunluk = "Derleniyor…"
        Task {
            let t0 = Date()
            var imza: ImzaPaketi?
            if let hesap {
                gunluk = "İmza hazırlanıyor…"
                do { imza = try await AppleBaglantisi(hesap).imzaHazirla(kimlik: kimlik, ad: ad) } catch {
                    gunluk = "İmza hazırlanamadı.\n\(error.localizedDescription)"; durum = .hata; return
                }
                gunluk = "Derleniyor…"
            }
            let s = await Task.detached(priority: .userInitiated) { [imza] in Self.yap(is_, ad: ad, kimlik: kimlik, imza: imza) }.value
            let sure = Date().timeIntervalSince(t0).formatted(.number.precision(.fractionLength(1)))
            if let ipa = s.ipa {
                let boy = ((try? FileManager.default.attributesOfItem(atPath: ipa.path)[.size]) as? Int) ?? 0
                gunluk = s.gunluk + "✓ \(ipa.lastPathComponent) hazır\n\(sure) saniye · \(boy / 1024) KB · \(imza == nil ? "imzasız" : "Ad Hoc imzalı")"
                if imza != nil { kurulacak = KurulacakUygulama(ipa: ipa, ad: ad, kimlik: kimlik) }
                durum = .bitti(ipa)
            } else {
                gunluk = s.gunluk.isEmpty ? "Bilinmeyen hata" : s.gunluk
                durum = .hata
            }
        }
    }

    nonisolated private static func yap(_ is_: Derlenecek, ad: String, kimlik: String, imza: ImzaPaketi?) -> (ipa: URL?, gunluk: String) {
        let fm = FileManager.default
        guard let sdk = Bundle.main.url(forResource: "MiniSDK", withExtension: nil) else { return (nil, "MiniSDK uygulamanın içinde bulunamadı.") }
        do {
            let k = fm.temporaryDirectory.appendingPathComponent("derleme", isDirectory: true)
            try? fm.removeItem(at: k)
            try fm.createDirectory(at: k, withIntermediateDirectories: true)
            let program = k.appendingPathComponent("Uygulama"), plist = k.appendingPathComponent("Info.plist")
            var kaynaklar: [String], basliklar: [String] = [], modul = "Uygulama", kopru = "", enDusuk = "16.0", surum = "5", silinecek = k.path + "/"
            var bilgi: [String: Any], dosyalar: [String: String] = [:]
            switch is_ {
            case .kod(let kod, let dil):
                let kaynak = k.appendingPathComponent("main." + dil.uzanti)
                try kod.write(to: kaynak, atomically: true, encoding: .utf8)
                kaynaklar = [kaynak.path]
                bilgi = ProjeBilgi.temel(ad: ad, kimlik: kimlik); bilgi["UISupportedInterfaceOrientations"] = ["UIInterfaceOrientationPortrait"]
            case .proje(let p):
                let yol = { (y: String) in p.kok.appendingPathComponent(y).standardizedFileURL.path }
                kaynaklar = p.kaynaklar.map(yol); basliklar = p.basliklar.map(yol); kopru = p.kopru.map(yol) ?? ""
                modul = p.modul; enDusuk = p.enDusuk; surum = p.swift; silinecek = p.kok.path + "/"
                bilgi = ProjeBilgi.olustur(p.bilgi, kok: p.kok, ad: ad, kimlik: kimlik); dosyalar = p.dosyalar.mapValues(yol)
                if let s = p.simge { dosyalar.merge(Simge.uret(s, klasor: k, plist: &bilgi)) { $1 } }
            }

            var c: UnsafeMutablePointer<CChar>?
            let tamam = kaynaklar.joined(separator: "\n").withCString { a in basliklar.joined(separator: "\n").withCString { b in modul.withCString { m in kopru.withCString { o in enDusuk.withCString { e in surum.withCString { s in
                var z = ZipaIs(kaynaklar: a, basliklar: b, modul: m, kopru: o, enDusuk: e, swiftSurumu: s)
                return zipa_derle(&z, k.path, program.path, sdk.path, &c)
            } } } } } }
            var yazi = c.map { String(cString: $0) } ?? ""
            zipa_birak(c)
            for y in [silinecek, k.path + "/"] { yazi = yazi.replacingOccurrences(of: "/private" + y, with: "").replacingOccurrences(of: y, with: "") }
            guard tamam else { return (nil, yazi) }

            try PropertyListSerialization.data(fromPropertyList: bilgi, format: .xml, options: 0).write(to: plist)
            let temiz = ad.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined()
            let ipa = k.appendingPathComponent((temiz.isEmpty ? "Uygulama" : temiz) + ".ipa")
            if let h = paketle(program: program.path, plist: plist.path, dosyalar: dosyalar, ipa: ipa.path, kimlik: kimlik, imza: imza) { return (nil, yazi + h) }
            return (ipa, yazi)
        } catch { return (nil, error.localizedDescription) }
    }

    nonisolated private static func paketle(program: String, plist: String, dosyalar: [String: String], ipa: String, kimlik: String, imza: ImzaPaketi?) -> String? {
        var h: UnsafeMutablePointer<CChar>?
        let liste = dosyalar.map { $0.key + "\t" + $0.value }.joined(separator: "\n")
        if let i = imza {
            guard let ara = Bundle.main.path(forResource: "AppleWWDRCAG3", ofType: "cer"), let kok = Bundle.main.path(forResource: "AppleRootCA", ofType: "cer") else { return "Apple sertifikaları bulunamadı." }
            i.anahtar.withUnsafeBytes { a in
                kimlik.withCString { k in i.takim.withCString { t in i.profil.path.withCString { p in i.sertifika.path.withCString { s in ara.withCString { ar in kok.withCString { ko in
                    var z = ZipaImza(kimlik: k, takim: t, profil: p, sertifika: s, araSertifika: ar, kokSertifika: ko, anahtar: a.bindMemory(to: UInt8.self).baseAddress)
                    h = zipa_paketle(program, plist, liste, &z, ipa)
                } } } } } }
            }
        } else { h = zipa_paketle(program, plist, liste, nil, ipa) }
        defer { zipa_birak(h) }
        return h.map { String(cString: $0) }
    }
}
