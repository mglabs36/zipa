import CryptoKit
import Foundation

/// Telefon ile Mac arasındaki kilit (AES-256-GCM). Anahtar bir yanda telefonun Keychain'inde, öbür yanda GitHub secret'ında durur.
enum MacKilidi {
    static func yeniAnahtar() -> Data { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }
    static func kilitle(_ v: Data, _ anahtar: Data) throws -> Data { try AES.GCM.seal(v, using: SymmetricKey(data: anahtar)).combined! }
    /// Aynı biçimi parça parça diske yazar; büyük projede belleğe ikinci bir kopya açılmaz
    static func kilitle(_ v: Data, _ anahtar: Data, dosya: URL) throws {
        let k = try AES.GCM.seal(v, using: SymmetricKey(data: anahtar))
        guard FileManager.default.createFile(atPath: dosya.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let f = try FileHandle(forWritingTo: dosya); defer { try? f.close() }
        try k.nonce.withUnsafeBytes { try f.write(contentsOf: Data($0)) }; try f.write(contentsOf: k.ciphertext); try f.write(contentsOf: k.tag)
    }
    static func ac(_ v: Data, _ anahtar: Data) throws -> Data { try AES.GCM.open(AES.GCM.SealedBox(combined: v), using: SymmetricKey(data: anahtar)) }
}

/// Uygulamanın istediği izinlerden Apple profilinin verdiklerini seçer.
enum Yetkiler {
    static let zipa = "com.mglabs.zipa"
    static func zipaninKimligi(_ k: String) -> Bool { k.caseInsensitiveCompare(zipa) == .orderedSame }
    /// Zipa'nın Keychain'i (Apple ve GitHub anahtarları) ile hepsini kapsayan * grubu hiçbir projeye verilmez
    private static func yasak(_ anahtar: String, _ s: String, _ takim: String) -> Bool { anahtar == "keychain-access-groups" && (s.contains("*") || s.caseInsensitiveCompare(takim + "." + zipa) == .orderedSame) }
    /// .mobileprovision imzalı bir zarftır; içindeki plist düz metin durur.
    static func profildeki(_ profil: Data) -> [String: Any] {
        guard let a = profil.range(of: Data("<?xml".utf8)), let b = profil.range(of: Data("</plist>".utf8), in: a.lowerBound..<profil.endIndex),
              let p = (try? PropertyListSerialization.propertyList(from: profil[a.lowerBound..<b.upperBound], format: nil)) as? [String: Any] else { return [:] }
        return p["Entitlements"] as? [String: Any] ?? [:]
    }
    static func sec(istenen: [String: Any], profil: [String: Any], takim: String) -> (olan: [String: Any], eksik: [String]) {
        var olan: [String: Any] = [:], eksik: [String] = []
        for (k, ham) in istenen where !["application-identifier", "com.apple.developer.team-identifier", "get-task-allow"].contains(k) {
            let v = onek(ham, takim)
            guard let izin = profil[k] else { eksik.append(k); continue }
            if let l = v as? [String] {
                let izinler = izin as? [String] ?? [izin as? String ?? ""], uyan = l.filter { x in !yasak(k, x, takim) && izinler.contains { uyar(x, $0) } }
                if !uyan.isEmpty { olan[k] = uyan }
                if uyan.count < l.count { eksik.append(k) }
            } else if let s = v as? String { if !yasak(k, s, takim), (izin as? [String] ?? [izin as? String ?? ""]).contains(where: { uyar(s, $0) }) { olan[k] = s } else { eksik.append(k) } }
            else if k == "keychain-access-groups" { eksik.append(k) } else { olan[k] = v }
        }
        return (olan, eksik.sorted())
    }
    private static func uyar(_ s: String, _ izin: String) -> Bool { izin.hasSuffix("*") ? s.hasPrefix(izin.dropLast()) : s == izin }
    private static func onek(_ v: Any, _ takim: String) -> Any {
        if let l = v as? [Any] { return l.map { onek($0, takim) } }
        guard var s = v as? String else { return v }
        for d in ["$(AppIdentifierPrefix)", "$(TeamIdentifierPrefix)"] { s = s.replacingOccurrences(of: d, with: takim + ".") }
        return s.replacingOccurrences(of: "$(DEVELOPMENT_TEAM)", with: takim)
    }
}
