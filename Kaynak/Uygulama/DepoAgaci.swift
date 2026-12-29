import CryptoKit
import Foundation

/// GitHub'daki bir işlemin dosya listesi. Projenin klasöründe agac.json olarak durur; Zipa'da neyin değiştiği buna bakılarak bulunur.
struct DepoAgaci: Codable, Equatable {
    struct Dosya: Codable, Equatable {
        var sha: String, mod: String, boy: Int
        /// Telefona inen hâli depodakinden farklıysa (satır sonu çevirisi gibi) onun özeti; bu fark değişiklik sayılmaz
        var yerel: String?
        /// Büyük depolarda yer tutan boş dosya: içeriği gerekince iner
        var bos: Bool?
    }
    var sha: String
    var dosyalar: [String: Dosya]
    var toplam: Int { dosyalar.values.reduce(0) { $0 + $1.boy } }

    /// GitHub'ın /git/trees yanıtı. Liste kesilmişse nil.
    static func oku(_ j: [String: Any], sha: String) -> DepoAgaci? {
        guard j["truncated"] as? Bool != true, let l = j["tree"] as? [[String: Any]] else { return nil }
        var d: [String: Dosya] = [:]
        for x in l where x["type"] as? String == "blob" {
            guard let y = x["path"] as? String, let s = x["sha"] as? String, let m = x["mode"] as? String, m != "120000", ProjeBilgi.icinde("", y) else { continue }
            d[y] = Dosya(sha: s, mod: m, boy: x["size"] as? Int ?? 0)
        }
        return DepoAgaci(sha: sha, dosyalar: d)
    }
    /// Git'in dosyaya verdiği özet
    static func ozet(_ v: Data) -> String {
        var h = Insecure.SHA1(); h.update(data: Data("blob \(v.count)\0".utf8)); h.update(data: v)
        return h.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func yukle(_ proje: URL) -> DepoAgaci? { (try? Data(contentsOf: proje.appendingPathComponent("agac.json"))).flatMap { try? JSONDecoder().decode(DepoAgaci.self, from: $0) } }
    func kaydet(_ proje: URL) throws { try JSONEncoder().encode(self).write(to: proje.appendingPathComponent("agac.json"), options: .atomic) }

    /// Klasördeki dosyalar. Bilgisayarın bıraktığı artıklar sayılmaz.
    static func yereller(_ kok: URL) -> [String] {
        (FileManager.default.enumerator(atPath: kok.path)?.compactMap { $0 as? String } ?? []).filter { y in
            var k: ObjCBool = false
            guard FileManager.default.fileExists(atPath: kok.appendingPathComponent(y).path, isDirectory: &k), !k.boolValue else { return false }
            let p = y.split(separator: "/"); return !p.contains(".git") && p.last != ".DS_Store" && p.first != "__MACOSX"
        }
    }
    /// Depodakinden farklı ya da depoda olmayan dosyalar
    func degisenler(_ kok: URL) -> [String] {
        Self.yereller(kok).filter { y in
            guard let d = eslesen(y) else { return true }
            let u = kok.appendingPathComponent(y), boy = (try? FileManager.default.attributesOfItem(atPath: u.path)[.size]) as? Int ?? -1
            if d.bos == true { return boy > 0 }
            if d.yerel == nil, boy != d.boy { return true }
            guard let v = try? Data(contentsOf: u, options: .mappedIfSafe) else { return false }
            return Self.ozet(v) != d.yerel ?? d.sha
        }.sorted()
    }
    /// iOS "ş" gibi harfleri başka biçimde yazabilir; aynı ad yine bulunur
    func eslesen(_ y: String) -> Dosya? { dosyalar[y] ?? dosyalar[y.precomposedStringWithCanonicalMapping] ?? dosyalar[y.decomposedStringWithCanonicalMapping] }
    /// Yeni inen dosyalardaki farkları (satır sonu gibi) baştan not eder
    mutating func esitle(_ kok: URL) {
        for y in degisenler(kok) { guard var d = eslesen(y), let v = try? Data(contentsOf: kok.appendingPathComponent(y), options: .mappedIfSafe) else { continue }; d.yerel = Self.ozet(v); dosyalar[dosyalar[y] != nil ? y : y.precomposedStringWithCanonicalMapping] = d }
    }

    /// Projeyi tanımaya yeten dosyalar. Çok fazlaysa nil: o zaman deponun tamamı iner.
    func gerekliler() -> [String]? {
        let godot = dosyalar.keys.contains { $0.hasSuffix("project.godot") }
        let kod: Set<String> = ["swift", "m", "mm", "c", "cpp", "h"], ayar: Set<String> = ["yml", "yaml", "plist", "pbxproj", "entitlements", "xcconfig", "godot", "cfg", "xcworkspacedata", "webmanifest", "gradle", "kts"]
        let adlar: Set<String> = ["package.json", "app.json", "manifest.json", "capacitor.config.json", "capacitor.config.ts", "capacitor.config.js", "index.html", "config.xml", "Contents.json", "zipa-once.sh", "zipa-sonra.sh", "Podfile", "VERSION", "AndroidManifest.xml", "strings.xml", "zipa-android-once.sh", "zipa-android-sonra.sh"]
        var l = dosyalar.filter { y, d in
            let ad = (y as NSString).lastPathComponent, u = (ad as NSString).pathExtension
            if d.boy > 1 << 20 || y.contains("node_modules/") || y.contains("Pods/") || (ad == "strings.xml" && !y.contains("/values/")) { return false }
            return adlar.contains(ad) || (ayar.contains(u) && !(godot && u == "yml")) || (!godot && kod.contains(u))
        }.map(\.key)
        let resim = dosyalar.filter { y, d in
            let ad = (y as NSString).lastPathComponent.lowercased()
            return ad.hasSuffix(".png") && d.boy < 3 << 20 && !y.contains("node_modules/") && (y.contains(".appiconset/") || ["icon", "logo", "simge", "ic_launcher"].contains { ad.contains($0) })
        }.sorted { $0.value.boy > $1.value.boy }.prefix(12).map(\.key)
        l += resim
        return l.count > 400 ? nil : l
    }

    /// Dalın sürümünün yazdığı dosya: en üstteki, eşitse en kesin olan
    func surumDosyasi() -> String? {
        let sira = ["project.yml", "project.yaml", "project.pbxproj", "export_presets.cfg", "project.godot", "pubspec.yaml", "app.json", "package.json", "build.gradle.kts", "build.gradle"]
        return dosyalar.keys.filter { y in sira.contains((y as NSString).lastPathComponent) && !y.contains("node_modules/") && !y.contains("Pods") && (!y.contains("build.gradle") || y.contains("app/build.gradle")) }.min { a, b in
            func deger(_ y: String) -> (Int, Int) {
                let ad = (y as NSString).lastPathComponent, derin = y.split(separator: "/").count - (ad == "project.pbxproj" ? 1 : 0)
                return (derin, sira.firstIndex(of: ad) ?? 99)
            }
            return deger(a) < deger(b)
        }
    }
    static func surum(_ yol: String, _ m: String) -> String? {
        let ad = (yol as NSString).lastPathComponent, d: [String]
        switch ad {
        case "project.pbxproj": d = [#"MARKETING_VERSION = "?([0-9.]+)"#]
        case "project.yml", "project.yaml": d = [#"MARKETING_VERSION"?:\s*["']?([0-9.]+)"#, #"CFBundleShortVersionString"?:\s*["']?([0-9.]+)"#]
        case "export_presets.cfg": d = [#"application/short_version="([0-9.]+)"#]
        case "project.godot": d = [#"config/version="([0-9.]+)"#]
        case "build.gradle", "build.gradle.kts": d = [#"versionName\s*[=(]?\s*["']([0-9.]+)["']"#]
        case "pubspec.yaml": d = [#"(?m)^version:\s*["']?([0-9.]+)"#]
        default: d = [#""version"\s*:\s*"([0-9.]+)"#]
        }
        for x in d {
            guard let r = try? NSRegularExpression(pattern: x), let e = r.firstMatch(in: m, range: NSRange(m.startIndex..., in: m)), let a = Range(e.range(at: 1), in: m) else { continue }
            let s = m[a].trimmingCharacters(in: CharacterSet(charactersIn: ".")); if !s.isEmpty, s != "0.0.0" { return s }
        }
        return nil
    }
    /// GitHub'ın zip'indeki klasör adından (sahip-depo-1a2b3c4) işlem numarası
    static func klasordenSha(_ kok: String) -> String? {
        guard let ilk = kok.split(separator: "/").first, let s = ilk.split(separator: "-").last, s.count >= 7, s.count <= 40, s.allSatisfy({ $0.isHexDigit && !$0.isUppercase }) else { return nil }
        return String(s)
    }
}
