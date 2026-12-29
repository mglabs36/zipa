import Foundation
import Network
import Security

struct GelenTelefon: Identifiable, Equatable {
    let udid: String, model: String, surum: String, ad: String
    var id: String { udid }
}
struct KurulacakUygulama: Equatable { let ipa: URL; let ad: String; let kimlik: String; var surum = "1.0"; var yayin = 0; var simge: URL?; /* yalnızca APK'da: Android'in karşılaştırdığı sürüm numarası */ var kod: Int? }

/// Yerel sunucunun HTTPS kimliği. Kök sertifika bu telefonda üretilir, anahtarı Keychain'den çıkmaz.
enum SunucuKimligi {
    struct Hata: LocalizedError { let errorDescription: String?; init(_ m: String) { errorDescription = m } }
    private static let etiket = "com.mglabs.zipa.sunucu"

    private static func oku(_ ad: String) -> Data? {
        var o: CFTypeRef?
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: etiket, kSecAttrAccount as String: ad, kSecReturnData as String: true]
        return SecItemCopyMatching(q as CFDictionary, &o) == errSecSuccess ? o as? Data : nil
    }
    private static func yaz(_ ad: String, _ d: Data) throws {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: etiket, kSecAttrAccount as String: ad]
        SecItemDelete(q as CFDictionary)
        let s = SecItemAdd(q.merging([kSecValueData as String: d, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 } as CFDictionary, nil)
        guard s == errSecSuccess else { throw Hata("Keychain'e yazılamadı (\(s)).") }
    }
    private static func rastgele(_ n: Int) throws -> [UInt8] {
        var b = [UInt8](repeating: 0, count: n)
        guard SecRandomCopyBytes(kSecRandomDefault, n, &b) == errSecSuccess else { throw Hata("Rastgele sayı üretilemedi.") }
        return b
    }
    private static func sertifika(kok: Data, acik: Data?, ipler: [[UInt8]], gun: Int64) throws -> Data {
        var seri = try rastgele(16); seri[0] = seri[0] & 0x7f | 1
        var o = [UInt8](repeating: 0, count: 2048); let simdi = Int64(Date().timeIntervalSince1970), duz = ipler.flatMap { $0 }
        let n = kok.withUnsafeBytes { k -> Int in
            let kp = k.bindMemory(to: UInt8.self).baseAddress
            guard let acik else { return zipa_sunucu_sertifikasi(kp, nil, 0, nil, 0, seri, simdi - 86400, simdi + gun * 86400, &o) }
            return acik.withUnsafeBytes { zipa_sunucu_sertifikasi(kp, $0.bindMemory(to: UInt8.self).baseAddress, acik.count, duz, ipler.count, seri, simdi - 86400, simdi + gun * 86400, &o) }
        }
        guard n > 0 else { throw Hata("Sertifika üretilemedi.") }
        return Data(o.prefix(n))
    }

    /// Kök anahtar ve sertifikası; ilk çağrıda üretilir.
    static func kok() throws -> (anahtar: Data, sertifika: Data) {
        if let a = oku("kok-anahtar"), a.count == 512, let s = oku("kok-sertifika") { return (a, s) }
        let t = try rastgele(97); var a = [UInt8](repeating: 0, count: 512)
        t.withUnsafeBufferPointer { zipa_anahtar_turet($0.baseAddress, $0.baseAddress! + 32, &a) }
        let s = try sertifika(kok: Data(a), acik: nil, ipler: [], gun: 3650)
        try yaz("kok-anahtar", Data(a)); try yaz("kok-sertifika", s)
        return (Data(a), s)
    }

    /// Verilen adresler için sunucu kimliği
    static func olustur(ipler: [[UInt8]]) throws -> (kimlik: SecIdentity, yaprak: SecCertificate, kok: SecCertificate) {
        kilit.lock(); defer { kilit.unlock() }
        if let h = hazir, h.ipler == ipler { return h.k }
        let k = try uret(ipler: ipler); hazir = (ipler, k); return k
    }
    private static let kilit = NSLock()
    private static var hazir: (ipler: [[UInt8]], k: (kimlik: SecIdentity, yaprak: SecCertificate, kok: SecCertificate))?
    private static func uret(ipler: [[UInt8]]) throws -> (kimlik: SecIdentity, yaprak: SecCertificate, kok: SecCertificate) {
        let k = try kok()
        let tag = Data(etiket.utf8)
        var o: CFTypeRef?, ozel: SecKey
        let q: [String: Any] = [kSecClass as String: kSecClassKey, kSecAttrApplicationTag as String: tag, kSecAttrKeyClass as String: kSecAttrKeyClassPrivate, kSecReturnRef as String: true]
        if SecItemCopyMatching(q as CFDictionary, &o) == errSecSuccess, let v = o { ozel = v as! SecKey } else {
            var h: Unmanaged<CFError>?
            let a: [String: Any] = [kSecAttrKeyType as String: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits as String: 2048, kSecPrivateKeyAttrs as String:
                [kSecAttrIsPermanent as String: true, kSecAttrApplicationTag as String: tag, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly] as [String: Any]]
            guard let y = SecKeyCreateRandomKey(a as CFDictionary, &h) else { throw Hata("Sunucu anahtarı üretilemedi. \(h?.takeRetainedValue().localizedDescription ?? "")") }
            ozel = y
        }
        guard let acik = SecKeyCopyPublicKey(ozel), let ad = SecKeyCopyExternalRepresentation(acik, nil) as Data? else { throw Hata("Sunucu anahtarı okunamadı.") }
        let der = try sertifika(kok: k.anahtar, acik: ad, ipler: ipler, gun: 397)
        guard let c = SecCertificateCreateWithData(nil, der as CFData), let kc = SecCertificateCreateWithData(nil, k.sertifika as CFData) else { throw Hata("Sertifika okunamadı.") }
        SecItemDelete([kSecClass as String: kSecClassCertificate, kSecAttrLabel as String: etiket] as CFDictionary)
        let s = SecItemAdd([kSecClass as String: kSecClassCertificate, kSecValueRef as String: c, kSecAttrLabel as String: etiket] as CFDictionary, nil)
        guard s == errSecSuccess || s == errSecDuplicateItem else { throw Hata("Sertifika saklanamadı (\(s)).") }
        var l: CFTypeRef?
        SecItemCopyMatching([kSecClass as String: kSecClassIdentity, kSecReturnRef as String: true, kSecMatchLimit as String: kSecMatchLimitAll] as CFDictionary, &l)
        for i in (l as? [SecIdentity]) ?? [] {
            var x: SecCertificate?
            if SecIdentityCopyCertificate(i, &x) == errSecSuccess, let x, SecCertificateCopyData(x) as Data == der { return (i, c, kc) }
        }
        throw Hata("Sunucu kimliği hazırlanamadı.")
    }

    /// Kök sertifika bu telefonda yüklenip güvenilir yapılmışsa nil, değilse iOS'un verdiği neden.
    static func guvenHatasi() -> String? {
        do {
            let k = try olustur(ipler: [[127, 0, 0, 1]])
            var t: SecTrust?; var h: CFError?
            SecTrustCreateWithCertificates([k.yaprak, k.kok] as CFArray, SecPolicyCreateSSL(true, "127.0.0.1" as CFString), &t)
            guard let t else { return "Sertifika denetlenemedi." }
            if SecTrustEvaluateWithError(t, &h) { return nil }
            let e = h.map { $0 as Error as NSError }
            let alt = (e?.userInfo[NSUnderlyingErrorKey] as? NSError)?.localizedDescription
            return "\(e?.localizedDescription ?? "Güvenilmiyor") (\(e?.code ?? 0))" + (alt.map { "\n\($0)" } ?? "")
        } catch { return error.localizedDescription }
    }
    static func guveniliyor() -> Bool { guvenHatasi() == nil }

    /// Kök sertifikayı yükleyen profil
    static func profil() throws -> Data {
        let k = try kok()
        let ic: [String: Any] = ["PayloadType": "com.apple.security.root", "PayloadVersion": 1, "PayloadIdentifier": "com.mglabs.zipa.kok.sertifika", "PayloadUUID": UUID().uuidString,
                                 "PayloadDisplayName": "Zipa Kurulum", "PayloadContent": k.sertifika, "PayloadCertificateFileName": "zipa.cer"]
        let p: [String: Any] = ["PayloadType": "Configuration", "PayloadVersion": 1, "PayloadIdentifier": "com.mglabs.zipa.kok", "PayloadUUID": UUID().uuidString, "PayloadDisplayName": "Zipa Kurulum",
                                "PayloadOrganization": "MGLabs", "PayloadDescription": "Zipa'nın bu telefona uygulama kurabilmesi için. Yalnızca ev ağı adreslerinde geçerlidir.", "PayloadContent": [ic]]
        return try PropertyListSerialization.data(fromPropertyList: p, format: .xml, options: 0)
    }
}

/// IPA'yı telefona ya da aynı Wi-Fi'daki başka bir telefona veren küçük sunucu.
final class YerelSunucu {
    static let httpKapi: UInt16 = 8017, httpsKapi: UInt16 = 8443
    private let sira = DispatchQueue(label: "zipa.sunucu")
    private var dinleyiciler: [NWListener] = []
    private let kilit = NSLock()
    private var _uygulama: KurulacakUygulama?
    /// Adresi bilmeyen kimse sayfaya ulaşamasın diye rastgele yol
    let yol = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    private(set) var adres = "127.0.0.1"
    private var agAcik = false
    var telefonGeldi: ((GelenTelefon) -> Void)?
    var hataOldu: ((String) -> Void)?
    /// Kurulumun hangi adımda olduğunu gösterir
    var olay: ((String) -> Void)?
    var uygulama: KurulacakUygulama? {
        get { kilit.lock(); defer { kilit.unlock() }; return _uygulama }
        set { kilit.lock(); _uygulama = newValue; kilit.unlock() }
    }

    var httpKok: String { "http://\(adres):\(Self.httpKapi)/\(yol)" }
    var httpsKok: String { "https://\(adres):\(Self.httpsKapi)/\(yol)" }
    /// iOS, kurulum bilgisini (manifest) telefonun kendi adresinden almayı reddeder ("The manifest URL isn't external").
    /// Bu telefona kurarken bilgi dosyası dışarıdan, uygulamanın kendisi 127.0.0.1'den gelir.
    static func disBilgi(_ kimlik: String, http: Bool) -> URL { URL(string: "https://raw.githubusercontent.com/mglabs36/zipa/gh-pages/yerel/\(kimlik)\(http ? "-http" : "").plist")! }
    private static let guvenliHarfler = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
    static func itms(_ bilgi: String) -> String {
        let kodlu: String = bilgi.addingPercentEncoding(withAllowedCharacters: guvenliHarfler) ?? ""
        return "itms-services://?action=download-manifest&url=" + kodlu
    }

    /// Wi-Fi ya da kişisel erişim noktası adresi
    static func agAdresi() -> String? {
        var ilk: UnsafeMutablePointer<ifaddrs>?; guard getifaddrs(&ilk) == 0 else { return nil }; defer { freeifaddrs(ilk) }
        var b: [String: String] = [:]; var p = ilk
        while let i = p {
            defer { p = i.pointee.ifa_next }
            guard let a = i.pointee.ifa_addr, a.pointee.sa_family == UInt8(AF_INET), i.pointee.ifa_flags & UInt32(IFF_UP) != 0 else { continue }
            var h = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(a, socklen_t(a.pointee.sa_len), &h, socklen_t(h.count), nil, 0, NI_NUMERICHOST) == 0 { b[String(cString: i.pointee.ifa_name)] = String(cString: h) }
        }
        return b["en0"] ?? b.keys.filter { $0.hasPrefix("bridge") }.sorted().first.flatMap { b[$0] }
    }

    /// Sunucuyu açar ve gerçekten yanıt verdiğini gördükten sonra döner.
    /// ag: true ise aynı ağdaki telefonlar da bağlanabilir, false ise yalnızca bu telefon.
    func baslat(ag: Bool) async throws {
        var yeni = "127.0.0.1"
        if ag { guard let a = Self.agAdresi() else { throw SunucuKimligi.Hata("Wi-Fi bağlantısı yok. İki telefonu da aynı Wi-Fi'a bağla ya da Kişisel Erişim Noktası'nı aç.") }; yeni = a }
        // açık ve çalışan sunucuya dokunma
        if !dinleyiciler.isEmpty, ag == agAcik, yeni == adres, await kendiniDene() == nil { return }
        await kapat()
        adres = yeni; agAcik = ag
        var ipler: [[UInt8]] = [[127, 0, 0, 1]]
        if ag { ipler.append(adres.split(separator: ".").compactMap { UInt8($0) }) }
        guard ipler.allSatisfy({ $0.count == 4 }) else { throw SunucuKimligi.Hata("Ağ adresi okunamadı.") }
        let k = try SunucuKimligi.olustur(ipler: ipler)
        guard let sk = sec_identity_create_with_certificates(k.kimlik, [k.kok] as CFArray) else { throw SunucuKimligi.Hata("HTTPS kimliği açılamadı.") }
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_local_identity(tls.securityProtocolOptions, sk)
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv12)
        for (par, kapi) in [(NWParameters(tls: nil, tcp: .init()), Self.httpKapi), (NWParameters(tls: tls, tcp: .init()), Self.httpsKapi)] {
            par.allowLocalEndpointReuse = true
            var h: String?
            // önceki sunucu kapıyı bırakana kadar kısa aralıklarla yeniden dener
            for deneme in 0..<25 {
                if deneme > 0 { try await Task.sleep(nanoseconds: 200_000_000) }
                let d = try NWListener(using: par, on: NWEndpoint.Port(rawValue: kapi)!)
                d.newConnectionHandler = { [weak self] c in self?.baglan(c, https: kapi == Self.httpsKapi) }
                h = await ac(d)
                if h == nil { dinleyiciler.append(d); break }
                d.cancel()
            }
            if let h { await kapat(); throw SunucuKimligi.Hata("Kurulum sunucusu açılamadı: \(h)") }
        }
        if let h = await kendiniDene() { await kapat(); throw SunucuKimligi.Hata("Kurulum sunucusu yanıt vermiyor: \(h)") }
    }
    /// Bir işi en çok bir kez sonuçlandırır.
    private final class Tek<T> {
        private var c: CheckedContinuation<T, Never>?; private let k = NSLock()
        init(_ c: CheckedContinuation<T, Never>) { self.c = c }
        func bitir(_ v: T) { k.lock(); let x = c; c = nil; k.unlock(); x?.resume(returning: v) }
    }
    private func ac(_ d: NWListener) async -> String? {
        await withCheckedContinuation { (c: CheckedContinuation<String?, Never>) in
            let t = Tek(c); var acildi = false // yalnızca sira üzerinde değişir
            d.stateUpdateHandler = { [weak self] s in
                switch s {
                case .ready: acildi = true; t.bitir(nil)
                case .failed(let e): t.bitir(e.localizedDescription); if acildi { self?.hataOldu?("Kurulum sunucusu kapandı: \(e.localizedDescription)") }
                default: break
                }
            }
            d.start(queue: sira)
            sira.asyncAfter(deadline: .now() + 5) { t.bitir("zaman aşımı") }
        }
    }
    private func kapat() async {
        let l = dinleyiciler; dinleyiciler = []
        for d in l {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                let t = Tek(c)
                d.stateUpdateHandler = { s in if case .cancelled = s { t.bitir(()) } }
                d.cancel()
                sira.asyncAfter(deadline: .now() + 1) { t.bitir(()) }
            }
        }
    }
    /// iOS'un yapacağı bağlantının aynısını Zipa kendisi yapar. Sorun yoksa nil.
    func kendiniDene() async -> String? {
        guard let kok = try? SunucuKimligi.kok(), let kc = SecCertificateCreateWithData(nil, kok.sertifika as CFData) else { return "sertifika okunamadı" }
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_verify_block(tls.securityProtocolOptions, { _, g, bitti in
            let t = sec_trust_copy_ref(g).takeRetainedValue()
            SecTrustSetAnchorCertificates(t, [kc] as CFArray); bitti(SecTrustEvaluateWithError(t, nil))
        }, sira)
        let c = NWConnection(host: NWEndpoint.Host(adres), port: NWEndpoint.Port(rawValue: Self.httpsKapi)!, using: NWParameters(tls: tls, tcp: .init()))
        let istek = Data("GET /\(yol)/saglik HTTP/1.1\r\nHost: \(adres)\r\n\r\n".utf8)
        let h = await withCheckedContinuation { (k: CheckedContinuation<String?, Never>) in
            let t = Tek(k)
            c.stateUpdateHandler = { s in
                switch s {
                case .ready:
                    c.send(content: istek, completion: .contentProcessed { e in if let e { t.bitir(e.localizedDescription) } })
                    c.receive(minimumIncompleteLength: 12, maximumLength: 4096) { d, _, _, e in
                        t.bitir(d.map { String(decoding: $0, as: UTF8.self).hasPrefix("HTTP/1.1 200") } == true ? nil : e?.localizedDescription ?? "beklenmeyen yanıt")
                    }
                case .failed(let e), .waiting(let e): t.bitir(e.localizedDescription)
                default: break
                }
            }
            c.start(queue: sira)
            sira.asyncAfter(deadline: .now() + 5) { t.bitir("zaman aşımı") }
        }
        c.cancel(); return h
    }
    func durdur() { dinleyiciler.forEach { $0.cancel() }; dinleyiciler = [] }
    deinit { durdur() }

    // MARK: bağlantılar
    private func baglan(_ c: NWConnection, https: Bool) {
        if !agAcik, case .hostPort(let h, _) = c.endpoint, !"\(h)".hasPrefix("127."), !"\(h)".hasPrefix("::ffff:127."), "\(h)" != "::1" { c.cancel(); return }
        c.stateUpdateHandler = { [weak self] s in
            switch s {
            case .failed(let e): self?.olay?((https ? "HTTPS bağlantısı reddedildi: " : "Bağlantı kesildi: ") + "\(e)"); c.cancel()
            case .waiting(let e): self?.olay?("Bağlantı kurulamadı: \(e.localizedDescription)"); c.cancel()
            default: break
            }
        }
        c.start(queue: sira)
        sira.asyncAfter(deadline: .now() + 300) { c.cancel() }
        al(c, Data())
    }
    private func al(_ c: NWConnection, _ onceki: Data) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] d, _, bitti, hata in
            guard let self else { c.cancel(); return }
            var v = onceki; if let d { v.append(d) }
            if let s = v.range(of: Data("\r\n\r\n".utf8)) {
                let satirlar = String(decoding: v[..<s.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
                var b: [String: String] = [:]
                for l in satirlar.dropFirst() { if let i = l.firstIndex(of: ":") { b[l[..<i].lowercased()] = l[l.index(after: i)...].trimmingCharacters(in: .whitespaces) } }
                let boy = Int(b["content-length"] ?? "") ?? 0
                guard boy >= 0, boy <= 262_144 else { c.cancel(); return }
                let govde = v[s.upperBound...]
                if govde.count >= boy {
                    let ilk = satirlar[0].components(separatedBy: " ")
                    if ilk.count >= 2 { self.yanitla(c, ilk[0], ilk[1], b, Data(govde.prefix(boy))) } else { c.cancel() }
                    return
                }
            } else if v.count > 65536 { c.cancel(); return }
            if let hata { self.olay?("Bağlantı yarıda kaldı: \(hata)") }
            if bitti || hata != nil { c.cancel() } else { self.al(c, v) }
        }
    }
    private func gonder(_ c: NWConnection, _ kod: String, _ basliklar: [String: String] = [:], _ govde: Data = Data(), bas: Bool = false) {
        var h = basliklar; if h["Content-Length"] == nil { h["Content-Length"] = "\(govde.count)" }; h["Connection"] = "close"; h["Cache-Control"] = "no-store"
        var v = Data(("HTTP/1.1 \(kod)\r\n" + h.map { "\($0.key): \($0.value)\r\n" }.joined() + "\r\n").utf8)
        if !bas { v.append(govde) }
        c.send(content: v, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { [weak self] e in
            guard e == nil, let self else { c.cancel(); return }
            c.stateUpdateHandler = nil // yanıt bitti; bundan sonraki kapanış hata diye gösterilmesin
            self.karsiKapatinca(c)
        })
    }
    /// contentProcessed, verinin karşıya ulaştığını değil yalnızca sisteme verildiğini söyler. Hemen kapatmak indirmeyi yarıda
    /// kesebildiği için karşı tarafın kapatması beklenir; hiç kapatmazsa baglan'daki süre sınırı kapatır.
    private func karsiKapatinca(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] _, _, bitti, hata in
            if bitti || hata != nil { c.cancel() } else if let self { self.karsiKapatinca(c) } else { c.cancel() }
        }
    }
    private func yanitla(_ c: NWConnection, _ yontem: String, _ hedef: String, _ b: [String: String], _ govde: Data) {
        let bas = yontem == "HEAD"; var y = hedef.components(separatedBy: "?")[0]; let on = "/" + yol
        // dışarıdaki bilgi dosyası rastgele yolu bilemez; bu sabit yol yalnızca telefonun kendisine açıktır
        if !agAcik, y == "/yerel/uygulama.ipa" { y = on + "/uygulama.ipa" }
        guard y == on || y.hasPrefix(on + "/") else { gonder(c, "404 Not Found"); return }
        let ayar = "application/x-apple-aspen-config"
        switch (y.dropFirst(on.count), yontem) {
        case ("/telefon", "POST"):
            // iPhone imzalı bir paket yollar; içindeki düz metin plist okunur
            if let a = govde.range(of: Data("<?xml".utf8)), let s = govde.range(of: Data("</plist>".utf8), in: a.lowerBound..<govde.endIndex),
               let p = (try? PropertyListSerialization.propertyList(from: Data(govde[a.lowerBound..<s.upperBound]), format: nil)) as? [String: Any],
               let u = p["UDID"] as? String, Self.udidGecerli(u) {
                telefonGeldi?(GelenTelefon(udid: u, model: p["PRODUCT"] as? String ?? "iPhone", surum: p["VERSION"] as? String ?? "", ad: p["DEVICE_NAME"] as? String ?? ""))
                gonder(c, "301 Moved Permanently", ["Location": httpsKok + "/tamam"])
            } else { gonder(c, "400 Bad Request") }
        case (_, "POST"): gonder(c, "405 Method Not Allowed")
        case ("", _), ("/", _): sayfa(c, Self.anaSayfa(ad: uygulama?.ad, kurulum: Self.itms(httpsKok + "/kur.plist"), https: httpsKok, http: httpKok), bas)
        case ("/tamam", _): sayfa(c, "<h1>Telefonun tanındı ✓</h1><p>Zipa'yı kullanan arkadaşın seni eklesin. Ekledikten sonra ilk sayfaya dönüp <b>Uygulamayı yükle</b>'ye bas.</p><a class=d href=\"\(httpKok)\">İlk sayfaya dön</a>", bas)
        case ("/zipa.mobileconfig", _):
            if let p = try? SunucuKimligi.profil() { olay?("Sertifika indirildi"); gonder(c, "200 OK", ["Content-Type": ayar], p, bas: bas) } else { gonder(c, "500 Internal Server Error") }
        case ("/tani.mobileconfig", _):
            let p: [String: Any] = ["PayloadType": "Profile Service", "PayloadVersion": 1, "PayloadIdentifier": "com.mglabs.zipa.tani", "PayloadUUID": UUID().uuidString, "PayloadDisplayName": "Zipa: telefonu tanıt", "PayloadOrganization": "MGLabs",
                                    "PayloadDescription": "Telefonunun UDID'sini arkadaşının Zipa uygulamasına gönderir. Telefonunda hiçbir şey bırakmaz.", "PayloadContent": ["URL": httpsKok + "/telefon", "DeviceAttributes": ["UDID", "PRODUCT", "VERSION", "DEVICE_NAME"]] as [String: Any]]
            gonder(c, "200 OK", ["Content-Type": ayar], (try? PropertyListSerialization.data(fromPropertyList: p, format: .xml, options: 0)) ?? Data(), bas: bas)
        case ("/saglik", _): gonder(c, "200 OK", [:], Data("tamam".utf8), bas: bas)
        case ("/kur.plist", _):
            guard let u = uygulama else { gonder(c, "404 Not Found"); return }
            olay?("iOS kurulum bilgisini aldı")
            let p: [String: Any] = ["items": [["assets": [["kind": "software-package", "url": httpsKok + "/uygulama.ipa"]], "metadata": ["bundle-identifier": u.kimlik, "bundle-version": "1.0", "kind": "software", "title": u.ad]] as [String: Any]]]
            gonder(c, "200 OK", ["Content-Type": "text/xml"], (try? PropertyListSerialization.data(fromPropertyList: p, format: .xml, options: 0)) ?? Data(), bas: bas)
        case ("/uygulama.ipa", _):
            guard let u = uygulama, let d = try? Data(contentsOf: u.ipa, options: .mappedIfSafe) else { gonder(c, "404 Not Found"); return }
            olay?("iOS uygulamayı indiriyor (\(yontem))")
            var h = ["Content-Type": "application/octet-stream", "Accept-Ranges": "bytes"]
            if let r = b["range"], r.hasPrefix("bytes=") {
                let p = r.dropFirst(6).split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
                if p.count == 2, p[0] != nil || p[1] != nil {
                    let ilk = p[0] ?? max(0, d.count - (p[1] ?? 0)), son = p[0] == nil ? d.count - 1 : min(p[1] ?? d.count - 1, d.count - 1)
                    guard ilk >= 0, ilk <= son else { gonder(c, "416 Range Not Satisfiable", ["Content-Range": "bytes */\(d.count)"]); return }
                    h["Content-Range"] = "bytes \(ilk)-\(son)/\(d.count)"
                    h["Content-Length"] = "\(son - ilk + 1)"
                    gonder(c, "206 Partial Content", h, d.subdata(in: ilk..<son + 1), bas: bas); return
                }
            }
            h["Content-Length"] = "\(d.count)"; gonder(c, "200 OK", h, d, bas: bas)
        default: gonder(c, "404 Not Found")
        }
    }

    static func udidGecerli(_ u: String) -> Bool { u.range(of: #"^([0-9A-Fa-f]{8}-[0-9A-Fa-f]{16}|[0-9A-Fa-f]{40})$"#, options: .regularExpression) != nil }

    // MARK: arkadaşın telefonunda açılan sayfa
    private func sayfa(_ c: NWConnection, _ ic: String, _ bas: Bool) {
        let h = """
        <!doctype html><html lang=tr><meta charset=utf-8><meta name=viewport content="width=device-width,initial-scale=1"><title>Zipa</title><style>
        :root{color-scheme:light dark}body{font:17px/1.5 -apple-system,sans-serif;max-width:520px;margin:0 auto;padding:28px 20px 60px}h1{font-size:26px;line-height:1.2;margin:0 0 8px}
        ol{padding:0;list-style:none}li{margin:28px 0}h2{font-size:19px;margin:0 0 4px}p{margin:0 0 12px}.d{display:block;text-align:center;background:#c9500d;color:#fff;text-decoration:none;font-weight:600;padding:14px;border-radius:14px}</style>\(ic)</html>
        """
        gonder(c, "200 OK", ["Content-Type": "text/html; charset=utf-8"], Data(h.utf8), bas: bas)
    }
    private static func anaSayfa(ad: String?, kurulum: String, https: String, http: String) -> String {
        let a = (ad ?? "Uygulama").replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
        return """
        <h1>\(a)</h1><p>Bu sayfayı Safari'de aç. Adımları sırayla yap; ilk ikisi yalnızca bir kez gerekir.</p><ol>
        <li><h2>1. Sertifikayı yükle</h2><p>İndirdikten sonra Ayarlar'da <b>Profil İndirildi</b>'ye girip yükle. Sonra Ayarlar › Genel › Hakkında › <b>Sertifika Güven Ayarları</b>'nda <b>Zipa Kurulum</b>'u aç.</p><a class=d href="\(http)/zipa.mobileconfig">Sertifikayı indir</a></li>
        <li><h2>2. Telefonunu tanıt</h2><p>Telefonunun kimlik numarası (UDID) arkadaşının Zipa'sına gider. İndirdikten sonra yine Ayarlar'dan onayla.</p><a class=d href="\(https)/tani.mobileconfig">Telefonumu tanıt</a></li>
        <li><h2>3. Uygulamayı yükle</h2><p>Arkadaşın seni ekledikten sonra bas, ardından ana ekrana dön.</p><a class=d href="\(kurulum)">Uygulamayı yükle</a></li></ol>
        <p>İşin bitince sertifikayı Ayarlar › Genel › VPN ve Aygıt Yönetimi'nden kaldırabilirsin. Uygulama çalışmaya devam eder.</p>
        """
    }
}
