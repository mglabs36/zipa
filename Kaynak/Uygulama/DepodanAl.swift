import Foundation

/// Kodu GitHub'dan alma: büyük depoların yalnızca gerekli dosyaları iner, derleme için Mac'e kısa ömürlü bir indirme adresi gider.
extension MacBaglantisi {
    private static func kok(_ depo: String) -> String { "https://api.github.com/repos/\(depo)" }
    private static func yol(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? s }
    static let buyuk = 25 << 20

    /// Dalın son işlemi
    func sonSha(_ k: GitHubKaynagi) async throws -> String {
        let s = String(decoding: try await al(Self.kok(k.depo) + "/commits/" + Self.yol(k.dal), kabul: "application/vnd.github.sha"), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.count == 40 else { throw Sorun("GitHub'dan beklenmeyen yanıt geldi.") }; return s
    }
    func agac(_ depo: String, _ sha: String) async throws -> DepoAgaci? {
        ((try JSONSerialization.jsonObject(with: await al(Self.kok(depo) + "/git/trees/\(sha)?recursive=1"))) as? [String: Any]).flatMap { DepoAgaci.oku($0, sha: sha) }
    }
    func dosya(_ depo: String, _ sha: String) async throws -> Data { try await al(Self.kok(depo) + "/git/blobs/\(sha)", kabul: "application/vnd.github.raw+json") }
    /// Kodun tamamını zip olarak indirir
    func zipIndir(_ depo: String, _ sha: String) async throws -> URL {
        let g = try await dosyaAl(Self.kok(depo) + "/zipball/\(sha)"), u = g.appendingPathExtension("zip")
        try FileManager.default.moveItem(at: g, to: u); return u
    }
    /// Gizli depoda da anahtarsız açılan, birkaç dakika geçerli indirme adresi. Mac'e erişim anahtarı değil bu gider.
    func zipAdresi(_ depo: String, _ sha: String) async throws -> String {
        guard let u = try await yonlenen(Self.kok(depo) + "/zipball/\(sha)"), u.host == "codeload.github.com" else { throw Sorun("GitHub kodun indirme adresini vermedi.") }
        return u.absoluteString
    }

    /// Yalnızca projeyi tanımaya yeten dosyaları indirir, kalanların yerine boş dosya koyar
    func hafifIndir(_ k: GitHubKaynagi, _ a: DepoAgaci, _ klasor: URL) async throws -> DepoAgaci? {
        guard var g = a.gerekliler() else { return nil }
        let fm = FileManager.default, kok = klasor.appendingPathComponent(k.depo.replacingOccurrences(of: "/", with: "-") + "-" + a.sha.prefix(7), isDirectory: true)
        var acilan = Set<String>()
        for y in a.dosyalar.keys {
            let u = kok.appendingPathComponent(y), ust = u.deletingLastPathComponent()
            if acilan.insert(ust.path).inserted { try fm.createDirectory(at: ust, withIntermediateDirectories: true) }
            guard fm.createFile(atPath: u.path, contents: nil) else { throw Sorun("Dosya yazılamadı.") }
        }
        var inen = Set<String>()
        func indir(_ l: [String]) async throws {
            for bas in stride(from: 0, to: l.count, by: 8) {
                try await withThrowingTaskGroup(of: (String, Data).self) { g in
                    for y in l[bas..<min(bas + 8, l.count)] { let s = a.dosyalar[y]!.sha; g.addTask { (y, try await dosya(k.depo, s)) } }
                    for try await (y, v) in g { try v.write(to: kok.appendingPathComponent(y)); inen.insert(y) }
                }
            }
        }
        try await indir(g)
        // Godot'un simgesi istediği adda olabilir
        g = a.dosyalar.keys.filter { $0.hasSuffix("project.godot") }.compactMap { p -> String? in
            guard let m = try? String(contentsOf: kok.appendingPathComponent(p), encoding: .utf8), let r = m.range(of: #"config/icon="res://[^"]+"#, options: .regularExpression) else { return nil }
            let y = p.dropLast("project.godot".count) + m[r].dropFirst(#"config/icon="res://"#.count)
            return a.dosyalar[String(y)].flatMap { $0.boy < 5 << 20 ? String(y) : nil }
        }.filter { !inen.contains($0) }
        try await indir(g)
        var s = a; for y in a.dosyalar.keys where !inen.contains(y) && a.dosyalar[y]!.boy > 0 { s.dosyalar[y]!.bos = true }
        return s
    }

    /// Zipa'nın eski sürümünün indirmediği ama şimdi gereken dosyalar (Gradle gibi)
    func eksikleriIndir(_ p: Proje) async throws {
        guard let k = p.depo, var a = p.agac, let l = a.gerekliler() else { return }
        for y in l where a.dosyalar[y]?.bos == true {
            let u = p.depoKoku.appendingPathComponent(y); guard ((try? FileManager.default.attributesOfItem(atPath: u.path)[.size]) as? Int) == 0 else { continue }
            try await dosya(k.depo, a.dosyalar[y]!.sha).write(to: u); a.dosyalar[y]!.bos = nil
        }
        try a.kaydet(p.klasor)
    }

    /// Dal listesinde görünen gerçek sürüm
    func surum(_ depo: String, _ sha: String) async -> String? {
        guard let a = try? await agac(depo, sha), let y = a.surumDosyasi(), let d = a.dosyalar[y], d.boy < 5 << 20, let v = try? await dosya(depo, d.sha) else { return nil }
        return DepoAgaci.surum(y, String(decoding: v, as: UTF8.self))
    }

    /// Mac'e gidecek küçük paket: tarif, indirme adresi ve yalnızca Zipa'da değiştirilmiş dosyalar
    func uzakPaket(_ p: Proje) async throws -> Data? {
        guard let k = p.depo, let sha = p.sha else { return nil }
        let adres = try await zipAdresi(k.depo, sha), fm = FileManager.default
        let ust = MacBaglantisi.gecici(), g = ust.appendingPathComponent("p", isDirectory: true); defer { try? fm.removeItem(at: ust) }
        try fm.createDirectory(at: g.appendingPathComponent("ek"), withIntermediateDirectories: true)
        var ek: [String: String] = [:]
        if let a = p.agac { for (i, y) in a.degisenler(p.depoKoku).enumerated() { try fm.copyItem(at: p.depoKoku.appendingPathComponent(y), to: g.appendingPathComponent("ek/\(i)")); ek[String(i)] = y.precomposedStringWithCanonicalMapping } }
        else if p.yerelDegisti { return nil }
        var b = p.bilgi; b["uzak"] = ["adres": adres, "klasor": p.depoKokuAdi, "ek": ek, "silinen": p.silinenler] as [String: Any]
        try JSONSerialization.data(withJSONObject: b).write(to: g.appendingPathComponent("zipa.json"))
        return try Derleyici.ziple(g)
    }
}
