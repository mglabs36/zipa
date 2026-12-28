import Foundation

enum Dil: String, CaseIterable, Identifiable {
    case swift = "Swift", objc = "Objective-C"
    var id: String { rawValue }
    var uzanti: String { self == .swift ? "swift" : "m" }
    var ornek: String {
        Bundle.main.url(forResource: "ornek", withExtension: uzanti, subdirectory: "MiniSDK").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }
}

/// Kodu telefonda derleyip IPA'ya çeviren akış.
@MainActor
final class Derleyici: ObservableObject {
    enum Durum: Equatable { case bekliyor, calisiyor, bitti(URL), hata }
    @Published var durum: Durum = .bekliyor
    @Published var gunluk = ""

    /// Ad Hoc imzalı son sonuç; telefona yalnızca bu kurulabilir.
    private(set) var kurulacak: KurulacakUygulama?
    private var son: (kod: String, dil: Dil, ad: String, kimlik: String, hesap: ImzaHesabi)?

    /// Yeni telefon eklendikten sonra aynı uygulamayı yeniden imzalar.
    func yenidenDerle() -> Bool {
        guard let s = son, durum != .calisiyor else { return false }
        basla(kod: s.kod, dil: s.dil, ad: s.ad, kimlik: s.kimlik, hesap: s.hesap); return true
    }

    static func kimlikGecerli(_ s: String) -> Bool {
        s.range(of: #"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$"#, options: .regularExpression) != nil
    }

    func basla(kod: String, dil: Dil, ad: String, kimlik: String, hesap: ImzaHesabi?) {
        guard durum != .calisiyor else { return }
        durum = .calisiyor
        kurulacak = nil; son = hesap.map { (kod, dil, ad, kimlik, $0) }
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
            let s = await Task.detached(priority: .userInitiated) { [imza] in Self.yap(kod: kod, dil: dil, ad: ad, kimlik: kimlik, imza: imza) }.value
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

    nonisolated private static func yap(kod: String, dil: Dil, ad: String, kimlik: String, imza: ImzaPaketi?) -> (ipa: URL?, gunluk: String) {
        let fm = FileManager.default
        guard let sdk = Bundle.main.url(forResource: "MiniSDK", withExtension: nil) else { return (nil, "MiniSDK uygulamanın içinde bulunamadı.") }
        do {
            let k = fm.temporaryDirectory.appendingPathComponent("derleme", isDirectory: true)
            try? fm.removeItem(at: k)
            try fm.createDirectory(at: k, withIntermediateDirectories: true)
            let kaynak = k.appendingPathComponent("main." + dil.uzanti), program = k.appendingPathComponent("Uygulama"), plist = k.appendingPathComponent("Info.plist")
            try kod.write(to: kaynak, atomically: true, encoding: .utf8)

            var c: UnsafeMutablePointer<CChar>?
            let tamam = zipa_derle(kaynak.path, k.path, program.path, sdk.path, &c)
            var yazi = c.map { String(cString: $0) } ?? ""
            zipa_birak(c)
            yazi = yazi.replacingOccurrences(of: k.path + "/", with: "")
            guard tamam else { return (nil, yazi) }

            let bilgi: [String: Any] = [
                "CFBundleIdentifier": kimlik, "CFBundleName": ad, "CFBundleDisplayName": ad, "CFBundleExecutable": "Uygulama",
                "CFBundlePackageType": "APPL", "CFBundleInfoDictionaryVersion": "6.0", "CFBundleShortVersionString": "1.0", "CFBundleVersion": "1",
                "CFBundleSupportedPlatforms": ["iPhoneOS"], "MinimumOSVersion": "16.0", "LSRequiresIPhoneOS": true, "UIDeviceFamily": [1],
                "DTPlatformName": "iphoneos", "DTSDKName": "iphoneos18.0", "UILaunchScreen": [String: Any](),
                "UIRequiredDeviceCapabilities": ["arm64"], "UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait"],
            ]
            try PropertyListSerialization.data(fromPropertyList: bilgi, format: .xml, options: 0).write(to: plist)
            let temiz = ad.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined()
            let ipa = k.appendingPathComponent((temiz.isEmpty ? "Uygulama" : temiz) + ".ipa")
            if let h = paketle(program: program.path, plist: plist.path, ipa: ipa.path, kimlik: kimlik, imza: imza) { return (nil, yazi + h) }
            return (ipa, yazi)
        } catch { return (nil, error.localizedDescription) }
    }

    nonisolated private static func paketle(program: String, plist: String, ipa: String, kimlik: String, imza: ImzaPaketi?) -> String? {
        var h: UnsafeMutablePointer<CChar>?
        if let i = imza {
            guard let ara = Bundle.main.path(forResource: "AppleWWDRCAG3", ofType: "cer"), let kok = Bundle.main.path(forResource: "AppleRootCA", ofType: "cer") else { return "Apple sertifikaları bulunamadı." }
            i.anahtar.withUnsafeBytes { a in
                kimlik.withCString { k in i.takim.withCString { t in i.profil.path.withCString { p in i.sertifika.path.withCString { s in ara.withCString { ar in kok.withCString { ko in
                    var z = ZipaImza(kimlik: k, takim: t, profil: p, sertifika: s, araSertifika: ar, kokSertifika: ko, anahtar: a.bindMemory(to: UInt8.self).baseAddress)
                    h = zipa_paketle(program, plist, &z, ipa)
                } } } } } }
            }
        } else { h = zipa_paketle(program, plist, nil, ipa) }
        defer { zipa_birak(h) }
        return h.map { String(cString: $0) }
    }
}
