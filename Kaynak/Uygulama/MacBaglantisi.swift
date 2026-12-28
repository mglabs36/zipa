import Foundation
import Security

/// GitHub'daki derleme deposu. Jeton ve kilit anahtarı yalnızca bu telefonun Keychain'inde durur.
struct MacHesabi: Codable, Equatable { var depo: String, jeton: String, anahtar: Data }

@MainActor
final class MacDeposu: ObservableObject {
    static let ortak = MacDeposu()
    @Published private(set) var hesap: MacHesabi?
    private static var sorgu: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.mglabs.zipa.mac", kSecAttrAccount as String: "github"] }

    private init() {
        var q = Self.sorgu; q[kSecReturnData as String] = true
        var o: CFTypeRef?
        if SecItemCopyMatching(q as CFDictionary, &o) == errSecSuccess, let d = o as? Data { hesap = try? JSONDecoder().decode(MacHesabi.self, from: d) }
    }
    func kaydet(_ h: MacHesabi) throws {
        sil()
        var q = Self.sorgu
        q[kSecValueData as String] = try JSONEncoder().encode(h)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let s = SecItemAdd(q as CFDictionary, nil)
        guard s == errSecSuccess else { throw Sorun("Keychain'e kaydedilemedi (\(s)).") }
        hesap = h
    }
    func sil() { SecItemDelete(Self.sorgu as CFDictionary); hesap = nil }
}

/// Projeyi kilitleyip GitHub'daki Mac'e gönderir, sonucu alıp açar.
struct MacBaglantisi: Sendable {
    let h: MacHesabi
    init(_ h: MacHesabi) { self.h = h }
    private struct Dosya { let ad: String, adres: String }
    private struct Is { let no: Int, durum: String, dosyalar: [Dosya] }

    /// İndirme bağlantısı başka bir sunucuya yönlenir; jeton oraya gitmez.
    private final class Yonlendirme: NSObject, URLSessionTaskDelegate {
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection y: HTTPURLResponse, newRequest r: URLRequest) async -> URLRequest? {
            var r = r; if r.url?.host != "api.github.com" { r.setValue(nil, forHTTPHeaderField: "Authorization") }; return r
        }
    }
    private func istek(_ yontem: String, _ adres: String, govde: Data? = nil, tur: String = "application/json", kabul: String = "application/vnd.github+json") async throws -> (Data, Int) {
        guard let u = URL(string: adres.hasPrefix("https://") ? adres : "https://api.github.com/repos/\(h.depo)\(adres)") else { throw Sorun("Depo adı geçersiz.") }
        var r = URLRequest(url: u); r.httpMethod = yontem; r.cachePolicy = .reloadIgnoringLocalCacheData; r.timeoutInterval = 120
        r.setValue("Bearer " + h.jeton, forHTTPHeaderField: "Authorization"); r.setValue(kabul, forHTTPHeaderField: "Accept"); r.setValue("zipa", forHTTPHeaderField: "User-Agent")
        if let govde { r.httpBody = govde; r.setValue(tur, forHTTPHeaderField: "Content-Type") }
        let (d, y) = try await URLSession.shared.data(for: r, delegate: Yonlendirme())
        let kod = (y as? HTTPURLResponse)?.statusCode ?? 0
        switch kod {
        case 200..<300: return (d, kod)
        case 401: throw Sorun("GitHub erişim anahtarını kabul etmedi. Süresi dolmuş ya da yanlış yapıştırılmış olabilir.")
        case 403, 404: throw Sorun("GitHub \(h.depo) deposuna izin vermedi (\(kod)). Erişim anahtarında bu depo seçili ve Contents izni Read and write olmalı.")
        default: throw GeciciHata(kod: kod)
        }
    }
    private struct GeciciHata: LocalizedError { let kod: Int; var errorDescription: String? { "GitHub yanıt vermedi (\(kod))." } }
    private func json(_ d: Data) -> [String: Any] { (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:] }
    private func veri(_ s: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: s) }
    private func isOku(_ d: Data) throws -> Is {
        let j = json(d); guard let no = j["id"] as? Int else { throw Sorun("GitHub'dan beklenmeyen yanıt geldi.") }
        return Is(no: no, durum: j["body"] as? String ?? "", dosyalar: (j["assets"] as? [[String: Any]] ?? []).filter { $0["state"] as? String == "uploaded" }.compactMap { a in (a["name"] as? String).flatMap { n in (a["url"] as? String).map { Dosya(ad: n, adres: $0) } } })
    }
    private func isAc(_ ad: String) async throws -> Int { try isOku(await istek("POST", "/releases", govde: veri(["tag_name": ad, "name": "Derleme", "draft": true, "body": "bekliyor"])).0).no }
    func isiSil(_ no: Int) async { _ = try? await istek("DELETE", "/releases/\(no)") }

    /// Ayarları kaydetmeden önce depoya gerçekten yazılabildiğini ve iş dosyasının orada olduğunu gösterir.
    func denetle() async throws {
        _ = try await istek("GET", "/contents/.github/workflows/derle.yml")
        await isiSil(try await isAc("deneme-" + UUID().uuidString))
    }

    func gonder(_ zip: Data) async throws -> Int {
        let no = try await isAc("is-" + UUID().uuidString)
        do {
            _ = try await istek("POST", "https://uploads.github.com/repos/\(h.depo)/releases/\(no)/assets?name=proje", govde: try MacKilidi.kilitle(zip, h.anahtar), tur: "application/octet-stream")
            _ = try await istek("POST", "/dispatches", govde: try veri(["event_type": "derle", "client_payload": ["id": String(no)]]))
            return no
        } catch { await isiSil(no); throw error }
    }

    /// Sonucu bekler. Uygulama arka plana geçince bekleme durur, dönünce kaldığı yerden sürer.
    func bekle(_ no: Int, durum: @MainActor (String) -> Void) async throws -> Data {
        var hatalar = 0
        while true {
            do {
                let i = try isOku(await istek("GET", "/releases/\(no)").0); hatalar = 0
                if let s = i.dosyalar.first(where: { $0.ad == "sonuc" || $0.ad == "hata" }) {
                    let ham = try await istek("GET", s.adres, kabul: "application/octet-stream").0
                    guard let v = try? MacKilidi.ac(ham, h.anahtar) else { await isiSil(no); throw Sorun("Mac'ten gelen dosyanın kilidi açılamadı. Mac ayarlarından kilit anahtarını yeniden ekle.") }
                    await isiSil(no)
                    if s.ad == "hata" { throw Sorun(String(decoding: v, as: UTF8.self)) }
                    return v
                }
                switch i.durum {
                case "bekliyor": await durum("Mac sırası bekleniyor…")
                case "derleniyor": await durum("Mac derliyor…")
                case "anahtar-yok": throw Sorun("Kilit anahtarı GitHub'a eklenmemiş. Mac ayarlarındaki 1. adımı yap.")
                case "anahtar-yanlis": throw Sorun("GitHub'daki kilit anahtarı bu telefondakiyle aynı değil. Mac ayarlarından yeniden ekle.")
                case "iptal": throw Sorun("GitHub şu an boş Mac bulamadı. Biraz sonra yeniden dene.")
                case "durdu": throw Sorun("Mac'teki iş yarıda kaldı. Yeniden dene.")
                default: break
                }
            } catch let e where e is URLError || e is GeciciHata {
                hatalar += 1; if hatalar > 40 { throw e }
                await durum("Bağlantı yok, yeniden deneniyor…")
            }
            try await Task.sleep(nanoseconds: 8_000_000_000)
        }
    }

    /// "Telefona kur" için iOS'un dışarıdan istediği küçük bilgi dosyası. Yalnızca ad, Bundle ID ve sürüm içerir.
    func kurulumBilgisi(kimlik: String, ad: String, surum: String, http: Bool) async throws -> URL {
        let kayit = "bilgi|\(h.depo)|\(kimlik)|\(ad)|\(surum)|\(http)"
        if let s = UserDefaults.standard.string(forKey: kayit), let u = URL(string: s) { return u }
        let p: [String: Any] = ["items": [["assets": [["kind": "software-package", "url": (http ? "http://127.0.0.1:8017" : "https://127.0.0.1:8443") + "/yerel/uygulama.ipa"]],
                                           "metadata": ["bundle-identifier": kimlik, "bundle-version": surum, "kind": "software", "title": ad]]]]
        let icerik = try PropertyListSerialization.data(fromPropertyList: p, format: .xml, options: 0), yol = "/contents/yerel/\(kimlik)\(http ? "-http" : "").plist"
        var g: [String: Any] = ["message": "Kurulum bilgisi", "content": icerik.base64EncodedString()]
        if let e = try? await istek("GET", yol), let sha = json(e.0)["sha"] as? String { g["sha"] = sha }
        let y = json(try await istek("PUT", yol, govde: try veri(g)).0)
        guard let c = (y["commit"] as? [String: Any])?["sha"] as? String, let u = URL(string: "https://raw.githubusercontent.com/\(h.depo)/\(c)\(yol.replacingOccurrences(of: "/contents", with: ""))") else { throw Sorun("Kurulum bilgisi yazılamadı.") }
        UserDefaults.standard.set(u.absoluteString, forKey: kayit)
        return u
    }
}
