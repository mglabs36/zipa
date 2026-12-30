import Foundation

/// Projenin Info.plist içeriğini Xcode'un yaptığı sırayla birleştirir: temel değerler, INFOPLIST_KEY_ ayarları, projedeki dosya, project.yml'deki özellikler.
enum ProjeBilgi {
    static func enDusuk(_ s: String) -> String { s.compare("16.0", options: .numeric) == .orderedAscending ? "16.0" : s }

    /// Önerilen Bundle ID'lerin başı. Apple bir kimliği tek hesaba verir; bu yüzden her telefonun öneki kendine özeldir.
    /// Bir kez seçilir ve değişmez, yoksa eski projeler başka uygulama sayılırdı.
    static var onek: String { UserDefaults.standard.string(forKey: "kimlikOneki") ?? "com.mglabs." }
    static func onekSec(sahip: String?) {
        let u = UserDefaults.standard
        if sahip?.lowercased() == "mglabs36" { u.set("com.mglabs.", forKey: "kimlikOneki"); return }
        guard u.string(forKey: "kimlikOneki") == nil else { return }
        let o = "com.zipa" + String((0..<6).map { _ in "abcdefghjkmnpqrstuvwxyz23456789".randomElement()! }) + "."
        u.set(o, forKey: "kimlikOneki"); if u.string(forKey: "kimlik") == nil { u.set(o + "deneme", forKey: "kimlik") }
    }

    /// Kendi Bundle ID'si olmayan projeye addan öneri
    static func kimlikOner(_ ad: String) -> String {
        let s = ad.replacingOccurrences(of: "ı", with: "i").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en")).lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        return onek + (s.isEmpty ? "uygulama" : s)
    }

    /// Android kimliği tire kabul etmez, her parçası harfle başlar
    static func androidKimligi(_ k: String) -> String {
        let p = k.split(separator: ".").map { s -> String in
            let t = String(s.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "_" }); return t.first.map { $0.isLetter ? t : "a" + t } ?? "a"
        }
        return p.count > 1 ? p.joined(separator: ".") : onek + (p.first ?? "uygulama")
    }
    static func androidSurumu(_ api: Int) -> String {
        let l = [24: "7", 25: "7.1", 26: "8", 27: "8.1", 28: "9", 29: "10", 30: "11", 31: "12", 32: "12L", 33: "13", 34: "14", 35: "15", 36: "16"]; return "Android " + (l[api] ?? "\(api - 20)")
    }
    static func androidKimligiGecerli(_ s: String) -> Bool { s.range(of: #"^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$"#, options: .regularExpression) != nil }

    /// Tarifteki yol, zip'ten açılan klasörün içinde mi kalıyor? kok ve yol o klasöre göredir.
    static func icinde(_ kok: String, _ yol: String) -> Bool {
        var derin = 0
        for p in (kok + "/" + yol).split(separator: "/") where p != "." { derin += p == ".." ? -1 : 1; if derin < 0 { return false } }
        return true
    }
    /// Zip'ten açılan klasörün dışını gösteren ilk yol. Eski sürümle eklenmiş projelerde de bakılır.
    static func disariTasan(_ b: [String: Any]) -> String? {
        let kok = b["kok"] as? String ?? "", dosyalar = b["dosyalar"] as? [String: String] ?? [:]
        let yollar = ["kaynaklar", "basliklar"].flatMap { b[$0] as? [String] ?? [] } + ["kopru", "simgeDosyasi", "bilgiDosyasi"].compactMap { b[$0] as? String } + dosyalar.values
        return yollar.first { !icinde(kok, $0) } ?? dosyalar.keys.first { !icinde("", $0) }
    }
    /// Yeni gelen zip, listedeki bu projenin yenisi mi? Bundle ID'si olmayan projelerin adı (çoğu kez yalnızca klasör adı)
    /// birbirine benzeyebilir; yanlış projeyi silmemek için onlar ayrı eklenir.
    static func ayni(_ eski: [String: Any], _ yeni: [String: Any]) -> Bool {
        guard let k = yeni["kimlik"] as? String, !k.isEmpty, let h = yeni["hedef"] as? String else { return false }
        return eski["kimlik"] as? String == k && eski["hedef"] as? String == h
    }

    /// Mac'ten gelen uygulama, Zipa'da görünen Bundle ID'yi taşımalı. Yoksa bir proje başka bir uygulamanın yerine kurulabilir. Sorun yoksa nil.
    static func kimlikSorunu(_ klasor: URL, beklenen: String) -> String? {
        let fm = FileManager.default
        func kimlik(_ u: URL) -> String { ((try? Data(contentsOf: u.appendingPathComponent("Info.plist"))).flatMap { (try? PropertyListSerialization.propertyList(from: $0, format: nil)) as? [String: Any] })?["CFBundleIdentifier"] as? String ?? "" }
        guard let app = (try? fm.contentsOfDirectory(at: klasor.appendingPathComponent("Payload"), includingPropertiesForKeys: nil))?.first(where: { $0.pathExtension == "app" }) else { return "Mac'ten gelen paket boş." }
        let gelen = kimlik(app)
        guard gelen == beklenen else { return "Derlenen uygulamanın Bundle ID'si \(gelen.isEmpty ? "yok" : gelen), Zipa'da ise \(beklenen) yazıyor. Başka bir uygulamanın yerine geçmesin diye imzalanmadı. Doğrusu derlenen ise onu Bundle ID alanına yazıp yeniden derle." }
        for u in fm.enumerator(at: app, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [] where u.pathExtension == "appex" {
            let k = kimlik(u); if !k.hasPrefix(beklenen + ".") { return "\(u.lastPathComponent) eklentisinin Bundle ID'si (\(k)) uygulamanınkiyle başlamıyor, imzalanmadı." }
        }
        return nil
    }

    static func temel(ad: String, kimlik: String, surum: String = "1.0", no: String = "1", enDusuk: String = "16.0", cihaz: [Int] = [1]) -> [String: Any] {
        ["CFBundleIdentifier": kimlik, "CFBundleName": ad, "CFBundleDisplayName": ad, "CFBundleExecutable": "Uygulama",
         "CFBundlePackageType": "APPL", "CFBundleInfoDictionaryVersion": "6.0", "CFBundleShortVersionString": surum, "CFBundleVersion": no,
         "CFBundleSupportedPlatforms": ["iPhoneOS"], "MinimumOSVersion": enDusuk, "LSRequiresIPhoneOS": true, "UIDeviceFamily": cihaz,
         "DTPlatformName": "iphoneos", "DTSDKName": "iphoneos18.0", "UILaunchScreen": [String: Any](), "UIRequiredDeviceCapabilities": ["arm64"]]
    }

    static func olustur(_ b: [String: Any], kok: URL, ad: String, kimlik: String) -> [String: Any] {
        let yazi = { (k: String, y: String) in b[k] as? String ?? y }
        var ayar = b["ayarlar"] as? [String: String] ?? [:]
        ayar["PRODUCT_BUNDLE_IDENTIFIER"] = kimlik
        let cihaz = yazi("cihaz", "1").split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }.filter { $0 == 1 || $0 == 2 }
        let sabit = temel(ad: ad, kimlik: kimlik, surum: yazi("surum", "1.0"), no: yazi("derlemeNo", "1"), enDusuk: enDusuk(yazi("enDusuk", "16.0")), cihaz: cihaz.isEmpty ? [1] : cihaz)
        var p = sabit
        p["CFBundleDevelopmentRegion"] = ayar["DEVELOPMENT_LANGUAGE"] ?? "en"
        p["UISupportedInterfaceOrientations"] = ["UIInterfaceOrientationPortrait"]
        for (k, v) in ayar where k.hasPrefix("INFOPLIST_KEY_") { anahtar(String(k.dropFirst(14)), v, &p) }
        if let d = b["bilgiDosyasi"] as? String, let v = try? Data(contentsOf: kok.appendingPathComponent(d)),
           let s = (try? PropertyListSerialization.propertyList(from: v, format: nil)) as? [String: Any] { p.merge(s.mapValues { ac($0, ayar) }) { $1 } }
        if let s = b["ekBilgi"] as? [String: Any] { p.merge(s.filter { !($0.value is NSNull) }.mapValues { ac($0, ayar) }) { $1 } }
        // Zipa'da seçilen ad ve kimlik ile programın kendisine bağlı değerler değişmez
        for k in ["CFBundleIdentifier", "CFBundleDisplayName", "CFBundleExecutable", "CFBundlePackageType", "MinimumOSVersion", "CFBundleSupportedPlatforms", "DTPlatformName", "DTSDKName", "LSRequiresIPhoneOS", "UIDeviceFamily"] { p[k] = sabit[k] }
        for k in ["UIMainStoryboardFile", "UILaunchStoryboardName", "UIMainStoryboardFile~ipad"] { p[k] = nil }
        return p
    }

    private static func anahtar(_ k: String, _ v: String, _ p: inout [String: Any]) {
        switch k {
        case "UILaunchScreen_Generation": if v == "YES" { p["UILaunchScreen"] = [String: Any]() }
        case "UIApplicationSceneManifest_Generation": if v == "YES" { p["UIApplicationSceneManifest"] = ["UIApplicationSupportsMultipleScenes": true, "UISceneConfigurations": [String: Any]()] as [String: Any] }
        case "UISupportedInterfaceOrientations", "UISupportedInterfaceOrientations_iPhone": p["UISupportedInterfaceOrientations"] = parcala(v)
        case "UISupportedInterfaceOrientations_iPad": p["UISupportedInterfaceOrientations~ipad"] = parcala(v)
        case "UILaunchStoryboardName", "UIMainStoryboardFile": break
        case "UIBackgroundModes", "UIRequiredDeviceCapabilities": p[k] = parcala(v)
        case _ where v == "YES" || v == "NO": p[k] = v == "YES"
        default: p[k] = v
        }
    }
    private static func parcala(_ s: String) -> [String] { s.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init) }

    /// $(AD) ve ${AD} değişkenlerini liste ve sözlüklerin içinde de yerine koyar.
    private static func ac(_ v: Any, _ ayar: [String: String]) -> Any {
        if let s = v as? String { return metin(s, ayar) }
        if let l = v as? [Any] { return l.filter { !($0 is NSNull) }.map { ac($0, ayar) } }
        if let d = v as? [String: Any] { return d.filter { !($0.value is NSNull) }.mapValues { ac($0, ayar) } }
        return v
    }
    private static func metin(_ s: String, _ ayar: [String: String]) -> String {
        var o = "", kalan = Substring(s)
        while let b = kalan.firstIndex(of: "$") {
            o += kalan[..<b]
            let i = kalan.index(after: b)
            guard i < kalan.endIndex, kalan[i] == "(" || kalan[i] == "{", let son = kalan[i...].firstIndex(of: kalan[i] == "(" ? ")" : "}") else { o += "$"; kalan = kalan[i...]; continue }
            let ad = kalan[kalan.index(after: i)..<son].split(separator: ":").first.map(String.init) ?? ""
            o += ayar[ad] ?? ""; kalan = kalan[kalan.index(after: son)...]
        }
        return o + kalan
    }
}
