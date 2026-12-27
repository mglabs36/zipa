import Foundation

/// Kodu telefonda derleyip IPA'ya çeviren akış.
@MainActor
final class Derleyici: ObservableObject {
    enum Durum: Equatable { case bekliyor, calisiyor, bitti(URL), hata }
    @Published var durum: Durum = .bekliyor
    @Published var gunluk = ""

    static func kimlikGecerli(_ s: String) -> Bool {
        s.range(of: #"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$"#, options: .regularExpression) != nil
    }

    func basla(kod: String, ad: String, kimlik: String) {
        guard durum != .calisiyor else { return }
        durum = .calisiyor
        gunluk = "Derleniyor…"
        Task {
            let t0 = Date()
            let s = await Task.detached(priority: .userInitiated) { Self.yap(kod: kod, ad: ad, kimlik: kimlik) }.value
            let sure = Date().timeIntervalSince(t0).formatted(.number.precision(.fractionLength(1)))
            if let ipa = s.ipa {
                let boy = ((try? FileManager.default.attributesOfItem(atPath: ipa.path)[.size]) as? Int) ?? 0
                gunluk = s.gunluk + "✓ \(ipa.lastPathComponent) hazır\n\(sure) saniye · \(boy / 1024) KB · imzasız"
                durum = .bitti(ipa)
            } else {
                gunluk = s.gunluk.isEmpty ? "Bilinmeyen hata" : s.gunluk
                durum = .hata
            }
        }
    }

    nonisolated private static func yap(kod: String, ad: String, kimlik: String) -> (ipa: URL?, gunluk: String) {
        let fm = FileManager.default
        guard let sdk = Bundle.main.url(forResource: "MiniSDK", withExtension: nil) else { return (nil, "MiniSDK uygulamanın içinde bulunamadı.") }
        do {
            let k = fm.temporaryDirectory.appendingPathComponent("derleme", isDirectory: true)
            try? fm.removeItem(at: k)
            try fm.createDirectory(at: k, withIntermediateDirectories: true)
            let kaynak = k.appendingPathComponent("main.m"), program = k.appendingPathComponent("Uygulama"), plist = k.appendingPathComponent("Info.plist")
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
            guard zipa_paketle(program.path, plist.path, ipa.path) else { return (nil, yazi + "IPA dosyası yazılamadı.") }
            return (ipa, yazi)
        } catch { return (nil, error.localizedDescription) }
    }
}
