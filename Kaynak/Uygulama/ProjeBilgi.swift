import Foundation

/// Projenin Info.plist içeriğini Xcode'un yaptığı sırayla birleştirir: temel değerler, INFOPLIST_KEY_ ayarları, projedeki dosya, project.yml'deki özellikler.
enum ProjeBilgi {
    static func enDusuk(_ s: String) -> String { s.compare("16.0", options: .numeric) == .orderedAscending ? "16.0" : s }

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
