import CryptoKit
import Foundation
import Security

/// App Store Connect anahtarı ve ondan türetilen imza anahtarı. Yalnızca bu telefonun Keychain'inde durur.
struct ImzaHesabi: Codable, Equatable {
    var anahtarNo: String
    var verenNo: String
    var p8: Data            // P-256 özel anahtarı (32 bayt)
    var imza: Data          // 512 bayt: n + d

    enum Hata: LocalizedError {
        case mesaj(String)
        var errorDescription: String? { if case .mesaj(let m) = self { return m }; return nil }
    }

    static func olustur(p8Metni: String, anahtarNo: String, verenNo: String) throws -> ImzaHesabi {
        // yapıştırırken bozulabilen başlık çizgilerini ve satır sonlarını temizler
        let govde = p8Metni.replacingOccurrences(of: #"[—–-]+\s*(BEGIN|END) PRIVATE KEY\s*[—–-]+"#, with: "", options: .regularExpression)
            .components(separatedBy: .whitespacesAndNewlines).joined()
        guard let der = Data(base64Encoded: govde), let k = try? P256.Signing.PrivateKey(derRepresentation: der) else { throw Hata.mesaj("Bu dosya bir .p8 anahtarı değil ya da eksik.") }
        var sonuc = Data(count: 512)
        let ozel = k.rawRepresentation, acik = k.publicKey.x963Representation
        sonuc.withUnsafeMutableBytes { s in ozel.withUnsafeBytes { o in acik.withUnsafeBytes { a in
            zipa_anahtar_turet(o.bindMemory(to: UInt8.self).baseAddress, a.bindMemory(to: UInt8.self).baseAddress, s.bindMemory(to: UInt8.self).baseAddress)
        } } }
        return ImzaHesabi(anahtarNo: anahtarNo, verenNo: verenNo, p8: ozel, imza: sonuc)
    }
}

/// Hesabı Keychain'de saklar.
@MainActor
final class ImzaDeposu: ObservableObject {
    @Published private(set) var hesap: ImzaHesabi?
    private static var sorgu: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.mglabs.zipa.imza", kSecAttrAccount as String: "asc"] }

    init() {
        var q = Self.sorgu; q[kSecReturnData as String] = true
        var o: CFTypeRef?
        if SecItemCopyMatching(q as CFDictionary, &o) == errSecSuccess, let d = o as? Data { hesap = try? JSONDecoder().decode(ImzaHesabi.self, from: d) }
    }
    func kaydet(_ h: ImzaHesabi) throws {
        sil()
        var q = Self.sorgu
        q[kSecValueData as String] = try JSONEncoder().encode(h)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let s = SecItemAdd(q as CFDictionary, nil)
        guard s == errSecSuccess else { throw ImzaHesabi.Hata.mesaj("Anahtar Keychain'e kaydedilemedi (\(s)).") }
        hesap = h
    }
    func sil() {
        SecItemDelete(Self.sorgu as CFDictionary)
        try? FileManager.default.removeItem(at: AppleBaglantisi.klasor)
        hesap = nil
    }
}

struct ImzaPaketi: Sendable { let takim: String; let profil: URL; let sertifika: URL; let anahtar: Data }

/// Apple hesabında sertifikayı, uygulama kimliğini ve Ad Hoc profilini hazırlar.
struct AppleBaglantisi {
    typealias Hata = ImzaHesabi.Hata
    let h: ImzaHesabi
    init(_ h: ImzaHesabi) { self.h = h }

    static let klasor = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("imza", isDirectory: true)
    private struct Kayit: Codable { var takim: String; var bitis: Date; var sertifikaNo: String }
    struct Nesne { let id: String; let ozellik: [String: Any] }

    /// Telefondaki profillerin bitişi
    static func enErkenBitis() -> Date? {
        Bitis.secilen(((try? FileManager.default.contentsOfDirectory(at: klasor, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "json" }
            .compactMap { (try? Data(contentsOf: $0)).flatMap { try? JSONDecoder().decode(Kayit.self, from: $0) }?.bitis })
    }

    // MARK: istekler
    private func jeton() throws -> String {
        func b(_ d: Data) -> String { d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
        let simdi = Int(Date().timeIntervalSince1970)
        let bas = b(try JSONSerialization.data(withJSONObject: ["alg": "ES256", "kid": h.anahtarNo, "typ": "JWT"]))
        let govde = b(try JSONSerialization.data(withJSONObject: ["iss": h.verenNo, "iat": simdi - 10, "exp": simdi + 600, "aud": "appstoreconnect-v1"] as [String: Any]))
        let imza = try P256.Signing.PrivateKey(rawRepresentation: h.p8).signature(for: Data("\(bas).\(govde)".utf8))
        return "\(bas).\(govde).\(b(imza.rawRepresentation))"
    }
    private func istek(_ yontem: String, _ yol: String, sorgu: [String: String] = [:], veri: [String: Any]? = nil) async throws -> [Nesne] {
        var c = URLComponents(string: "https://api.appstoreconnect.apple.com/v1/" + yol)!
        if !sorgu.isEmpty { c.queryItems = sorgu.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var r = URLRequest(url: c.url!); r.httpMethod = yontem; r.timeoutInterval = 60
        r.setValue("Bearer " + (try jeton()), forHTTPHeaderField: "Authorization")
        if let veri { r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = try JSONSerialization.data(withJSONObject: ["data": veri]) }
        var sonuc: (Data, URLResponse)?
        for n in 1...3 where sonuc == nil { // okuma istekleri zayıf bağlantıda yeniden denenir
            do { sonuc = try await URLSession.shared.data(for: r) } catch let e as URLError { if n == 3 || yontem != "GET" { throw e }; try await Task.sleep(nanoseconds: UInt64(n) * 2_000_000_000) }
        }
        let (d, y) = sonuc!
        let kod = (y as? HTTPURLResponse)?.statusCode ?? 0
        let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
        if kod == 401 { throw Hata.mesaj("Apple anahtarı kabul etmedi. Key ID, Issuer ID ve .p8 dosyası aynı anahtara ait mi?") }
        guard (200..<300).contains(kod) else {
            let a = (j["errors"] as? [[String: Any]])?.compactMap { $0["detail"] as? String }.joined(separator: "\n") ?? ""
            throw Hata.mesaj("Apple isteği geri çevirdi (\(kod)). \(a)")
        }
        let liste = j["data"] as? [[String: Any]] ?? (j["data"] as? [String: Any]).map { [$0] } ?? []
        return liste.compactMap { n in (n["id"] as? String).map { Nesne(id: $0, ozellik: n["attributes"] as? [String: Any] ?? [:]) } }
    }
    private func tarih(_ s: Any?) -> Date? {
        guard let s = s as? String else { return nil }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]; return f.date(from: s)
    }

    // MARK: sertifika ve telefonlar
    private func sertifika() async throws -> (no: String, der: Data, bitis: Date) {
        let n = h.imza.prefix(256); var eski: (no: String, der: Data, bitis: Date)?
        for c in try await istek("GET", "certificates", sorgu: ["limit": "200"]) {
            guard let tur = c.ozellik["certificateType"] as? String, tur.hasSuffix("DISTRIBUTION"), let s = c.ozellik["certificateContent"] as? String, let der = Data(base64Encoded: s),
                  let bitis = tarih(c.ozellik["expirationDate"]), bitis > Date().addingTimeInterval(7 * 86400), der.range(of: n) != nil else { continue }
            if bitis > eski?.bitis ?? .distantPast { eski = (c.id, der, bitis) }
        }
        if let eski, eski.bitis > Date().addingTimeInterval(Bitis.yenileme) { return eski }
        // Bitişine az kaldıysa yenisi istenir; Apple vermezse eldeki kullanılır
        do { return try await yeniSertifika() } catch { if let eski, !Task.isCancelled { return eski }; throw error }
    }
    private func yeniSertifika() async throws -> (no: String, der: Data, bitis: Date) {
        var csr = [UInt8](repeating: 0, count: 2048)
        let u = h.imza.withUnsafeBytes { zipa_sertifika_istegi($0.bindMemory(to: UInt8.self).baseAddress, &csr) }
        let pem = "-----BEGIN CERTIFICATE REQUEST-----\n" + Data(csr.prefix(u)).base64EncodedString(options: [.lineLength64Characters, .endLineWithLineFeed]) + "\n-----END CERTIFICATE REQUEST-----\n"
        let y = try await istek("POST", "certificates", veri: ["type": "certificates", "attributes": ["certificateType": "DISTRIBUTION", "csrContent": pem]])
        guard let c = y.first, let s = c.ozellik["certificateContent"] as? String, let der = Data(base64Encoded: s) else { throw Hata.mesaj("Apple sertifika göndermedi.") }
        return (c.id, der, tarih(c.ozellik["expirationDate"]) ?? Date())
    }
    private func telefonlar() async throws -> [Nesne] {
        let t = try await istek("GET", "devices", sorgu: ["limit": "200"]).filter { $0.ozellik["platform"] as? String == "IOS" && $0.ozellik["status"] as? String == "ENABLED" }
        guard !t.isEmpty else { throw Hata.mesaj("Apple hesabında kayıtlı telefon yok.") }
        return t
    }

    struct Telefon: Identifiable { let id: String, ad: String, model: String, udid: String, etkin: Bool }
    func telefonListesi() async throws -> [Telefon] {
        try await istek("GET", "devices", sorgu: ["limit": "200"]).filter { $0.ozellik["platform"] as? String == "IOS" }.map {
            Telefon(id: $0.id, ad: $0.ozellik["name"] as? String ?? "iPhone", model: $0.ozellik["model"] as? String ?? "iPhone", udid: $0.ozellik["udid"] as? String ?? "", etkin: $0.ozellik["status"] as? String == "ENABLED")
        }.sorted { $0.ad.localizedCompare($1.ad) == .orderedAscending }
    }
    /// Telefonu hesaba kaydeder; eski profiller yeni telefonu içermediği için unutulur.
    func telefonEkle(ad: String, udid ham: String) async throws {
        let udid = ham.count == 40 ? ham.lowercased() : ham.uppercased()
        if let v = try await telefonListesi().first(where: { $0.udid.caseInsensitiveCompare(udid) == .orderedSame }) {
            if !v.etkin { _ = try await istek("PATCH", "devices/" + v.id, veri: ["type": "devices", "id": v.id, "attributes": ["status": "ENABLED"]]) }
        } else {
            let y = try await istek("POST", "devices", veri: ["type": "devices", "attributes": ["name": String(ad.prefix(50)), "platform": "IOS", "udid": udid]])
            if let d = y.first?.ozellik["status"] as? String, d != "ENABLED" { Self.profilleriUnut(); throw Hata.mesaj("Telefon kaydedildi ama Apple henüz etkinleştirmedi. Bu birkaç gün sürebilir, sonra yeniden derle.") }
        }
        Self.profilleriUnut()
    }
    private static func profilleriUnut() {
        for u in (try? FileManager.default.contentsOfDirectory(at: klasor, includingPropertiesForKeys: nil)) ?? [] where u.pathExtension == "json" { try? FileManager.default.removeItem(at: u) }
    }

    /// Kaydetmeden önce anahtarın gerçekten çalıştığını gösterir.
    func denetle() async throws -> String {
        let s = try await sertifika(), t = try await telefonlar()
        Sureler.appleBitis(s.bitis)
        return "Sertifika \(s.bitis.formatted(date: .long, time: .omitted)) tarihine kadar geçerli, \(t.count) telefon kayıtlı."
    }

    /// Bağlantı koparsa baştan alır; Apple'da açılmış olanlar ikinci denemede bulunup kullanılır.
    func imzaHazirla(kimlik: String, ad: String, gruplar: [String] = []) async throws -> ImzaPaketi {
        for n in 1...3 {
            do { return try await imzaHazirlaBirKez(kimlik: kimlik, ad: ad, gruplar: gruplar) } catch let e as URLError {
                if n == 3 { throw Hata.mesaj("Apple'a bağlanılamadı: \(e.localizedDescription)\nBağlantını kontrol edip yeniden Derle'ye bas.") }
                try await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
        throw Hata.mesaj("Apple'a bağlanılamadı.")
    }

    /// Bu uygulama için profil. Bir kez alınır, sonraki derlemelerde internet gerekmez.
    private func imzaHazirlaBirKez(kimlik: String, ad: String, gruplar: [String]) async throws -> ImzaPaketi {
        let fm = FileManager.default, k = Self.klasor
        try fm.createDirectory(at: k, withIntermediateDirectories: true)
        var eldeki: ImzaPaketi?
        let profil = k.appendingPathComponent(kimlik + ".mobileprovision"), kayitYolu = k.appendingPathComponent(kimlik + ".json")
        if let d = try? Data(contentsOf: kayitYolu), let r = try? JSONDecoder().decode(Kayit.self, from: d), r.bitis > Date().addingTimeInterval(86400) {
            let c = k.appendingPathComponent(r.sertifikaNo + ".cer")
            let eski = (try? Data(contentsOf: profil)) ?? Data()
            // Grup Apple sitesinde sonradan bağlanmış olabilir; profilde yoksa yenisi istenir
            if fm.fileExists(atPath: c.path), !eski.isEmpty, gruplar.allSatisfy({ eski.range(of: Data("<string>\($0)</string>".utf8)) != nil }) {
                let i = ImzaPaketi(takim: r.takim, profil: profil, sertifika: c, anahtar: h.imza)
                if r.bitis > Date().addingTimeInterval(Bitis.yenileme) { return i }
                eldeki = i
            }
        }
        // Bitişine az kalan imza yenilenir; internet yoksa ya da Apple yanıt vermezse eldekiyle devam edilir
        do { return try await profilAl(kimlik: kimlik, ad: ad, gruplar: gruplar, profil: profil, kayitYolu: kayitYolu) } catch { if let eldeki, !Task.isCancelled { return eldeki }; throw error }
    }
    private func profilAl(kimlik: String, ad: String, gruplar: [String], profil: URL, kayitYolu: URL) async throws -> ImzaPaketi {
        let k = Self.klasor, s = try await sertifika(), t = try await telefonlar()
        Sureler.appleBitis(s.bitis)
        var b = try await istek("GET", "bundleIds", sorgu: ["limit": "200", "filter[identifier]": kimlik]).first { $0.ozellik["identifier"] as? String == kimlik }
        if b == nil {
            // Apple bu alanda yalnızca harf, rakam ve boşluk kabul eder
            let duz = ad.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).replacingOccurrences(of: "ı", with: "i").filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == " ") }
            b = try await istek("POST", "bundleIds", veri: ["type": "bundleIds", "attributes": ["identifier": kimlik, "name": "Zipa " + duz, "platform": "IOS"]]).first
        }
        guard let b, let takim = b.ozellik["seedId"] as? String else { throw Hata.mesaj("Takım kimliği alınamadı.") }
        if !gruplar.isEmpty, try await istek("GET", "bundleIds/\(b.id)/bundleIdCapabilities").allSatisfy({ $0.ozellik["capabilityType"] as? String != "APP_GROUPS" }) {
            _ = try await istek("POST", "bundleIdCapabilities", veri: ["type": "bundleIdCapabilities", "attributes": ["capabilityType": "APP_GROUPS", "settings": [Any]()] as [String: Any], "relationships": ["bundleId": ["data": ["type": "bundleIds", "id": b.id]]]])
        }
        let pn = "Zipa \(kimlik)"
        for p in try await istek("GET", "profiles", sorgu: ["limit": "200"]) where p.ozellik["name"] as? String == pn { _ = try? await istek("DELETE", "profiles/" + p.id) }
        func bag(_ tur: String, _ id: String) -> [String: String] { ["type": tur, "id": id] }
        let iliski: [String: Any] = ["bundleId": ["data": bag("bundleIds", b.id)], "certificates": ["data": [bag("certificates", s.no)]], "devices": ["data": t.map { bag("devices", $0.id) }]]
        let y = try await istek("POST", "profiles", veri: ["type": "profiles", "attributes": ["name": pn, "profileType": "IOS_APP_ADHOC"], "relationships": iliski])
        guard let p = y.first, let i = p.ozellik["profileContent"] as? String, let pd = Data(base64Encoded: i) else { throw Hata.mesaj("Apple profil göndermedi.") }
        let c = k.appendingPathComponent(s.no + ".cer")
        try s.der.write(to: c); try pd.write(to: profil)
        try JSONEncoder().encode(Kayit(takim: takim, bitis: min(s.bitis, tarih(p.ozellik["expirationDate"]) ?? s.bitis), sertifikaNo: s.no)).write(to: kayitYolu)
        return ImzaPaketi(takim: takim, profil: profil, sertifika: c, anahtar: h.imza)
    }
}
