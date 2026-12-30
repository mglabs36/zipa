import CryptoKit
import Foundation
import Security
import UIKit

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
        let s = SecItemCopyMatching(q as CFDictionary, &o)
        if s == errSecSuccess, let d = o as? Data { hesap = try? JSONDecoder().decode(MacHesabi.self, from: d) }
        // Keychain o an okunamadıysa önek seçilmez, sonraki açılışta seçilir
        if hesap != nil || s == errSecItemNotFound { ProjeBilgi.onekSec(sahip: hesap?.depo.split(separator: "/").first.map(String.init)) }
    }
    func kaydet(_ h: MacHesabi) throws {
        sil()
        var q = Self.sorgu
        q[kSecValueData as String] = try JSONEncoder().encode(h)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let s = SecItemAdd(q as CFDictionary, nil)
        guard s == errSecSuccess else { throw Sorun("Keychain'e kaydedilemedi (\(s)).") }
        hesap = h; ProjeBilgi.onekSec(sahip: h.depo.split(separator: "/").first.map(String.init))
    }
    func sil() { SecItemDelete(Self.sorgu as CFDictionary); hesap = nil }
}

/// Xcode'un hatası: ekranda özeti görünür, tam günlük paylaşılacak dosyaya girer
struct DerlemeHatasi: LocalizedError { let ozet: String, gunluk: String; var errorDescription: String? { ozet } }

/// Zipa'dan çıkılınca iOS'un tanıdığı kısa ek süre. Süre dolunca bırakılmazsa iOS uygulamayı kapatır.
@MainActor private final class EkSure {
    private var no = UIBackgroundTaskIdentifier.invalid
    init() { UIApplication.shared.isIdleTimerDisabled = true; no = UIApplication.shared.beginBackgroundTask { [weak self] in MainActor.assumeIsolated { self?.birak() } } }
    private func birak() { if no != .invalid { UIApplication.shared.endBackgroundTask(no); no = .invalid } }
    func bitir() { UIApplication.shared.isIdleTimerDisabled = false; birak() }
}

/// Projeyi kilitleyip GitHub'daki Mac'e gönderir, sonucu alıp açar.
struct MacBaglantisi: Sendable {
    let h: MacHesabi
    init(_ h: MacHesabi) { self.h = h }
    private struct Dosya { let ad: String, adres: String, boy: Int }
    private struct Is { let no: Int, durum: String, dosyalar: [Dosya] }

    /// İndirme bağlantısı başka bir sunucuya yönlenir; jeton oraya gitmez.
    private final class Yonlendirme: NSObject, URLSessionTaskDelegate {
        let gitti: (@Sendable (Double) -> Void)?
        init(_ g: (@Sendable (Double) -> Void)?) { gitti = g }
        private let kilit = NSLock(); private var is_: URLSessionTask?
        /// Şu ana kadar inen bayt
        var inen: Int? { kilit.lock(); defer { kilit.unlock() }; return is_.map { Int($0.countOfBytesReceived) } }
        func urlSession(_ s: URLSession, didCreateTask t: URLSessionTask) { kilit.lock(); is_ = t; kilit.unlock() }
        func urlSession(_ s: URLSession, task: URLSessionTask, didSendBodyData n: Int64, totalBytesSent t: Int64, totalBytesExpectedToSend b: Int64) { if b > 0 { gitti?(Double(t) / Double(b)) } }
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection y: HTTPURLResponse, newRequest r: URLRequest) async -> URLRequest? {
            var r = r; if r.url?.host != "api.github.com" { r.setValue(nil, forHTTPHeaderField: "Authorization") }; return r
        }
    }
    private func istek(_ yontem: String, _ adres: String, govde: Data? = nil, dosya: URL? = nil, tur: String = "application/json", kabul: String = "application/vnd.github+json", gitti: (@Sendable (Double) -> Void)? = nil) async throws -> (Data, Int) {
        var r = try hazirla(yontem, adres, kabul: kabul)
        if govde != nil || dosya != nil { r.setValue(tur, forHTTPHeaderField: "Content-Type") }
        let d: Data, y: URLResponse
        if let dosya { (d, y) = try await URLSession.shared.upload(for: r, fromFile: dosya, delegate: Yonlendirme(gitti)) }
        else { r.httpBody = govde; (d, y) = try await URLSession.shared.data(for: r, delegate: Yonlendirme(gitti)) }
        return (d, try kodDenetle(y))
    }
    /// Büyük dosyalar belleğe değil doğrudan diske iner. Dosyayı çağıran siler.
    /// devam: yarıda kesilen indirmenin kaldığı yer
    private func indir(_ adres: String, kabul: String, devam: Data? = nil, indi: (@Sendable (Int) async -> Void)? = nil) async throws -> URL {
        let izci = Yonlendirme(nil)
        let bakan = Task { while !Task.isCancelled { try await Task.sleep(nanoseconds: 700_000_000); if let n = izci.inen, n > 0 { await indi?(n) } } }; defer { bakan.cancel() }
        let (g, y) = devam != nil ? try await URLSession.shared.download(resumeFrom: devam!, delegate: izci) : try await URLSession.shared.download(for: try hazirla("GET", adres, kabul: kabul), delegate: izci)
        let u = Self.gecici()
        do { _ = try kodDenetle(y); try FileManager.default.moveItem(at: g, to: u) } catch { try? FileManager.default.removeItem(at: g); throw error }
        return u
    }
    static func gecici() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
    private func hazirla(_ yontem: String, _ adres: String, kabul: String) throws -> URLRequest {
        guard let u = URL(string: adres.hasPrefix("https://") ? adres : "https://api.github.com/repos/\(h.depo)\(adres)") else { throw Sorun("Depo adı geçersiz.") }
        var r = URLRequest(url: u); r.httpMethod = yontem; r.cachePolicy = .reloadIgnoringLocalCacheData; r.timeoutInterval = 120
        r.setValue("Bearer " + h.jeton, forHTTPHeaderField: "Authorization"); r.setValue(kabul, forHTTPHeaderField: "Accept"); r.setValue("zipa", forHTTPHeaderField: "User-Agent")
        return r
    }
    private func kodDenetle(_ y: URLResponse) throws -> Int {
        let y = y as? HTTPURLResponse, kod = y?.statusCode ?? 0
        // Adresteki /repos/sahip/ad/ hangi depodan söz edildiğini söyler
        let p = y?.url?.path.split(separator: "/").map(String.init) ?? [], depo = p.count > 2 && p[0] == "repos" ? p[1] + "/" + p[2] : h.depo
        Sureler.githubBitis(y)
        switch kod {
        case 200..<300: return kod
        case 401: throw IzinHatasi("GitHub erişim anahtarını kabul etmedi. Süresi dolmuş ya da yanlış yapıştırılmış olabilir.")
        case 404: throw YokHatasi(depo: depo)
        case 403, 429:
            if kod == 429 || y?.value(forHTTPHeaderField: "x-ratelimit-remaining") == "0" { throw GeciciHata(kod: kod, mesaj: "GitHub'a bu saat içinde çok istek gitti. Biraz sonra yeniden dene.") }
            throw IzinHatasi("GitHub \(depo) deposuna izin vermedi. Erişim anahtarında bu depo seçili ve Contents izni Read and write olmalı.", reddedildi: true)
        default: throw GeciciHata(kod: kod)
        }
    }
    struct YokHatasi: LocalizedError { let depo: String; var errorDescription: String? { "GitHub \(depo) deposunda bunu bulamadı (404). Erişim anahtarında bu depo seçili ve Contents izni Read and write olmalı." } }
    struct GeciciHata: LocalizedError { let kod: Int; var mesaj: String?; var errorDescription: String? { mesaj ?? "GitHub yanıt vermedi (\(kod))." } }
    /// Erişim anahtarı düzeltilince geçer; süren iş atılmaz
    struct IzinHatasi: LocalizedError { let errorDescription: String?, reddedildi: Bool; init(_ m: String, reddedildi: Bool = false) { errorDescription = m; self.reddedildi = reddedildi } }
    /// Başka depolardan okuma (zipa-derle dışı)
    func al(_ adres: String, kabul: String = "application/vnd.github+json") async throws -> Data {
        do { return try await istek("GET", adres, kabul: kabul).0 } catch is YokHatasi { throw Sorun("GitHub'da bulunamadı. Depo gizliyse Zipa anahtarına onu da ekle.") }
    }
    /// Yönlendirmeyi izlemeden gittiği adresi verir
    func yonlenen(_ adres: String) async throws -> URL? {
        final class Dur: NSObject, URLSessionTaskDelegate { func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection y: HTTPURLResponse, newRequest r: URLRequest) async -> URLRequest? { nil } }
        let (_, y) = try await URLSession.shared.data(for: try hazirla("GET", adres, kabul: "application/vnd.github+json"), delegate: Dur())
        guard let h = y as? HTTPURLResponse, (300..<400).contains(h.statusCode) else { _ = try kodDenetle(y); return nil }
        return h.value(forHTTPHeaderField: "Location").flatMap { URL(string: $0) }
    }
    /// Zipa'nın depoya yazdığı istekler (kod yükleme)
    func yaz(_ yontem: String, _ adres: String, _ g: [String: Any]) async throws -> [String: Any] { json(try await istek(yontem, adres, govde: try veri(g)).0) }
    func dosyaAl(_ adres: String) async throws -> URL {
        do { return try await indir(adres, kabul: "application/vnd.github+json") } catch is YokHatasi { throw Sorun("GitHub'da bulunamadı. Depo gizliyse Zipa anahtarına onu da ekle.") }
    }
    private func json(_ d: Data) -> [String: Any] { (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:] }
    private func veri(_ s: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: s) }
    private func isOku(_ d: Data) throws -> Is {
        let j = json(d); guard let no = j["id"] as? Int else { throw GeciciHata(kod: 200, mesaj: "GitHub'dan beklenmeyen yanıt geldi.") }
        return Is(no: no, durum: j["body"] as? String ?? "", dosyalar: (j["assets"] as? [[String: Any]] ?? []).filter { $0["state"] as? String == "uploaded" }.compactMap { a in (a["name"] as? String).flatMap { n in (a["url"] as? String).map { Dosya(ad: n, adres: $0, boy: a["size"] as? Int ?? 0) } } })
    }
    private func isAc(_ ad: String) async throws -> Int { try isOku(await istek("POST", "/releases", govde: veri(["tag_name": ad, "name": "Derleme", "draft": true, "body": "bekliyor"])).0).no }
    private var artikOnEki: String { "macartik|\(h.depo)|" }
    /// İptal edilmiş bir işin içinden çağrılsa da tamamlanır. İnternet yoksa ya da GitHub reddederse iş not edilir, artiklariSil yeniden dener.
    func isiSil(_ no: Int) async {
        let not = artikOnEki + String(no); UserDefaults.standard.set(true, forKey: not)
        await Task.detached {
            do { _ = try await istek("DELETE", "/releases/\(no)") } catch is YokHatasi {} catch { return }
            UserDefaults.standard.removeObject(forKey: not)
        }.value
    }
    /// Daha önce silinemeyen işleri siler
    func artiklariSil() async {
        let on = artikOnEki
        for a in UserDefaults.standard.dictionaryRepresentation().keys where a.hasPrefix(on) { if let no = Int(a.dropFirst(on.count)) { await isiSil(no) } }
    }

    /// Ayarları kaydetmeden önce depoya gerçekten yazılabildiğini ve iş dosyasının orada olduğunu gösterir.
    func denetle() async throws {
        _ = try await istek("GET", "/contents/.github/workflows/derle.yml")
        await isiSil(try await isAc("deneme-" + UUID().uuidString))
    }

    func gonder(_ zip: Data, apk: Bool = false, gitti: (@Sendable (Double) -> Void)? = nil) async throws -> Int {
        let kilitli = Self.gecici(); defer { try? FileManager.default.removeItem(at: kilitli) }
        try MacKilidi.kilitle(zip, h.anahtar, dosya: kilitli)
        // Tam bu sırada iptal edilirse numarası bilinmeyen bir iş kalmasın diye açma isteği yarıda kesilmez
        let no = try await Task.detached { try await isAc("is-" + UUID().uuidString) }.value
        do {
            try Task.checkCancellation()
            _ = try await istek("POST", "https://uploads.github.com/repos/\(h.depo)/releases/\(no)/assets?name=proje", dosya: kilitli, tur: "application/octet-stream", gitti: gitti)
            _ = try await istek("POST", "/dispatches", govde: try veri(["event_type": "derle", "client_payload": ["id": String(no), "hedef": apk ? "apk" : "ios"]]))
            return no
        } catch { await isiSil(no); throw error }
    }

    /// Sonucu bekler. İşi GitHub'dan çağıran siler; sonuç telefona yazılmadan silinmemelidir. Uygulama arka plana geçince bekleme durur, dönünce kaldığı yerden sürer.
    func bekle(_ no: Int, apk: Bool = false, durum: @escaping @MainActor @Sendable (String) -> Void) async throws -> Data {
        var hatalar = 0, devam: Data?
        while true {
            do {
                let i = try isOku(await istek("GET", "/releases/\(no)").0); hatalar = 0
                if let s = i.dosyalar.first(where: { $0.ad == "sonuc" || $0.ad == "hata" }) {
                    let inen = try await sonucIndir(s, &devam, durum); defer { try? FileManager.default.removeItem(at: inen) }
                    let ham = try Data(contentsOf: inen, options: .mappedIfSafe)
                    guard let v = try? MacKilidi.ac(ham, h.anahtar) else { throw Sorun("Mac'ten gelen dosyanın kilidi açılamadı. GitHub'da derleme ayarından kilit anahtarını yeniden ekle.") }
                    if s.ad == "hata" {
                        var tam = ""
                        if let g = i.dosyalar.first(where: { $0.ad == "gunluk" }), let ham = try? await istek("GET", g.adres, kabul: "application/octet-stream").0, let t = try? MacKilidi.ac(ham, h.anahtar) { tam = String(decoding: t, as: UTF8.self) }
                        throw DerlemeHatasi(ozet: String(decoding: v, as: UTF8.self), gunluk: tam)
                    }
                    return v
                }
                switch i.durum {
                case "bekliyor": await durum(apk ? "Sıra bekleniyor…" : "Mac sırası bekleniyor…")
                case "derleniyor": await durum(apk ? "GitHub derliyor…" : "Mac derliyor…")
                case "anahtar-yok": throw Sorun("Kilit anahtarı GitHub'a eklenmemiş. GitHub'da derleme ayarındaki 1. adımı yap.")
                case "anahtar-yanlis": throw Sorun("GitHub'daki kilit anahtarı bu telefondakiyle aynı değil. GitHub'da derleme ayarından yeniden ekle.")
                case "kod-yok": throw Sorun("GitHub projenin kodunu veremedi. İndirme adresinin süresi dolmuş olabilir, yeniden dene.")
                case "iptal": throw Sorun("GitHub şu an boş \(apk ? "makine" : "Mac") bulamadı. Biraz sonra yeniden dene.")
                case "durdu": throw Sorun("GitHub'daki iş yarıda kaldı: makine çöktü ya da derleme 1 saati aştı. Yeniden derle.")
                default: break
                }
            } catch let e where e is URLError || e is GeciciHata {
                hatalar += 1
                // Zipa arka plandan dönünce ilk istek hep yarıda kalmış olur; bu bağlantı sorunu değildir
                if hatalar == 1 { try await Task.sleep(nanoseconds: 1_000_000_000); continue }
                // Derleme GitHub'da sürdüğü için ne kadar uzarsa uzasın vazgeçilmez
                await durum(e is URLError ? "Bağlantı yok, yeniden deneniyor…" : "GitHub yanıt vermiyor, yeniden deneniyor…")
            } catch is YokHatasi { throw Sorun("Bu derleme GitHub'da artık yok. Yeniden derle.") }
            try await Task.sleep(nanoseconds: hatalar > 20 ? 30_000_000_000 : 8_000_000_000)
        }
    }

    static let iniyor = "Derlendi, indiriliyor"
    /// Biten derlemeyi ne kadarı indiğini göstererek alır. Yarıda kesilirse sonraki deneme kaldığı yerden sürer.
    private func sonucIndir(_ s: Dosya, _ devam: inout Data?, _ durum: @escaping @MainActor @Sendable (String) -> Void) async throws -> URL {
        let mb = { (n: Int) in max(1, n >> 20) }, boy = s.boy, onceki = devam; devam = nil
        await durum(Self.iniyor + (boy > 5 << 20 ? " (\(mb(boy)) MB)…" : "…"))
        // Zipa'dan çıkılırsa iOS kısa bir süre daha tanır; ekran da bu sırada kararmaz
        let sure = await EkSure(); defer { Task { @MainActor in sure.bitir() } }
        do {
            return try await indir(s.adres, kabul: "application/octet-stream", devam: onceki) { n in if boy > 5 << 20 { await durum(Self.iniyor + "\n\(min(mb(n), mb(boy))) / \(mb(boy)) MB") } }
        } catch let e as URLError { devam = e.downloadTaskResumeData; throw e }
        // Kaldığı yerin adresi eskimişse baştan indirilir
        catch where onceki != nil && !(error is CancellationError) { throw URLError(.networkConnectionLost) }
    }

    /// "Telefona kur" için iOS'un dışarıdan istediği küçük bilgi dosyası. Yalnızca ad, Bundle ID ve sürüm içerir.
    func kurulumBilgisi(kimlik: String, ad: String, surum: String, http: Bool) async throws -> URL {
        let kayit = "bilgi|\(h.depo)|\(kimlik)|\(ad)|\(surum)|\(http)"
        if let s = UserDefaults.standard.string(forKey: kayit), let u = URL(string: s) { return u }
        let p: [String: Any] = ["items": [["assets": [["kind": "software-package", "url": (http ? "http://127.0.0.1:8017" : "https://127.0.0.1:8443") + "/yerel/uygulama.ipa"]],
                                           "metadata": ["bundle-identifier": kimlik, "bundle-version": surum, "kind": "software", "title": ad]]]]
        let icerik = try PropertyListSerialization.data(fromPropertyList: p, format: .xml, options: 0), yol = "/contents/yerel/\(kimlik)\(http ? "-http" : "").plist"
        let c = try await yaz(yol, icerik)
        guard let u = URL(string: "https://raw.githubusercontent.com/\(h.depo)/\(c)\(yol.replacingOccurrences(of: "/contents", with: ""))") else { throw Sorun("Kurulum bilgisi yazılamadı.") }
        UserDefaults.standard.set(u.absoluteString, forKey: kayit)
        return u
    }

    /// Dosyayı depoya yazar, işlemin numarasını döner
    private func yaz(_ yol: String, _ icerik: Data) async throws -> String {
        var g: [String: Any] = ["message": "Zipa", "content": icerik.base64EncodedString()]
        do { g["sha"] = json(try await istek("GET", yol).0)["sha"] } catch is YokHatasi {}
        guard let c = (json(try await istek("PUT", yol, govde: try veri(g)).0)["commit"] as? [String: Any])?["sha"] as? String else { throw Sorun("GitHub'a yazılamadı.") }
        return c
    }
    private func sil(_ yol: String) async throws {
        do {
            guard let sha = json(try await istek("GET", yol).0)["sha"] as? String else { return }
            _ = try await istek("DELETE", yol, govde: try veri(["message": "Zipa", "sha": sha]))
        } catch is YokHatasi {}
    }

    // MARK: yayın
    private func surumBul(_ etiket: String) async throws -> [String: Any]? { do { return json(try await istek("GET", "/releases/tags/\(etiket)").0) } catch is YokHatasi { return nil } }

    /// İmzalı uygulamayı yükler; önce dosya, sonra kurulum bilgisi, en son duyuru. Yarıda kalırsa eski yayın bozulmaz.
    func yayinla(_ u: KurulacakUygulama, not: String, ilerleme: @escaping @MainActor (Double) -> Void) async throws -> Yayin {
        let ad = "\(u.yayin).\(u.kod == nil ? "ipa" : "apk")", etiket = "\(u.kod == nil ? "yayin" : "apk")-\(u.kimlik)"
        var parmak: String?
        if u.kod != nil {
            parmak = try await ApkAnahtarDeposu.ortak.al().parmakIzi
            // Başka anahtarla yayınlanmış bir uygulamaya bu güncelleme kurulamazdı
            if let e = try await yayinOku(u.kimlik, apk: true), let i = e.imza, i != parmak { throw Sorun("Bu uygulama daha önce başka bir imza anahtarıyla yayınlanmış, telefonlar bu sürümü kabul etmez. Ayarlar'daki APK imzası bölümünden eski anahtarın yedeğini geri yükle. Yedeği yoksa eski yayını kaldırıp yeniden yayınla; herkesin uygulamayı silip yeniden kurması gerekir.") }
        }
        var adres: String?
        for n in 1...3 where adres == nil {
            do {
                var s = try await surumBul(etiket)
                if s == nil { s = json(try await istek("POST", "/releases", govde: try veri(["tag_name": etiket, "name": u.kod == nil ? u.ad : u.ad + " (Android)", "body": "Zipa ile yayınlandı.", "prerelease": true, "make_latest": "false"])).0) }
                guard let no = s?["id"] as? Int else { throw Sorun("GitHub'da yayın açılamadı.") }
                for a in s?["assets"] as? [[String: Any]] ?? [] where a["name"] as? String == ad { if let i = a["id"] as? Int { _ = try await istek("DELETE", "/releases/assets/\(i)") } }
                let y = json(try await istek("POST", "https://uploads.github.com/repos/\(h.depo)/releases/\(no)/assets?name=\(ad)", dosya: u.ipa, tur: "application/octet-stream", gitti: { o in Task { @MainActor in ilerleme(o * 0.92) } }).0)
                adres = y["browser_download_url"] as? String
                if adres == nil { throw Sorun("Dosya GitHub'a yüklenemedi.") }
            } catch let e where e is URLError || e is GeciciHata { if n == 3 { throw e }; try await Task.sleep(nanoseconds: 3_000_000_000) }
        }
        await ilerleme(0.96)
        if let kod = u.kod {
            let (ozet, boy) = try await Task.detached { () throws -> (String, Int) in let v = try Data(contentsOf: u.ipa, options: .mappedIfSafe); return (SHA256.hash(data: v).map { String(format: "%02x", $0) }.joined(), v.count) }.value
            let y = Yayin(ad: u.ad, kimlik: u.kimlik, surum: u.surum, yayin: u.yayin, not: not, kur: "", simge: u.simge.flatMap { Simge.kucuk($0) }?.base64EncodedString(), kod: kod, apk: adres!, boy: boy, ozet: ozet, imza: parmak)
            _ = try await yaz("/contents/yayin/\(u.kimlik)/android.json", try JSONEncoder().encode(y))
            await eskileriSil(etiket); await ilerleme(1); return y
        }
        let p: [String: Any] = ["items": [["assets": [["kind": "software-package", "url": adres!]], "metadata": ["bundle-identifier": u.kimlik, "bundle-version": u.surum, "kind": "software", "title": u.ad]]]]
        let c = try await yaz("/contents/yayin/\(u.kimlik)/manifest.plist", try PropertyListSerialization.data(fromPropertyList: p, format: .xml, options: 0))
        let y = Yayin(ad: u.ad, kimlik: u.kimlik, surum: u.surum, yayin: u.yayin, not: not, kur: "https://raw.githubusercontent.com/\(h.depo)/\(c)/yayin/\(u.kimlik)/manifest.plist", simge: u.simge.flatMap { Simge.kucuk($0) }?.base64EncodedString())
        _ = try await yaz("/contents/yayin/\(u.kimlik)/bilgi.json", try JSONEncoder().encode(y))
        await eskileriSil(etiket)
        await ilerleme(1)
        return y
    }
    /// Bir önceki dosya o sırada indiren olabilir diye durur, daha eskiler silinir
    private func eskileriSil(_ etiket: String) async {
        let eski = (try? await surumBul(etiket))?["assets"] as? [[String: Any]] ?? []
        for a in eski.sorted(by: { ($0["id"] as? Int ?? 0) > ($1["id"] as? Int ?? 0) }).dropFirst(2) { if let i = a["id"] as? Int { _ = try? await istek("DELETE", "/releases/assets/\(i)") } }
    }
    private func yayinOku(_ kimlik: String, apk: Bool) async throws -> Yayin? {
        do { return try JSONDecoder().decode(Yayin.self, from: try await istek("GET", "/contents/yayin/\(kimlik)/\(apk ? "android" : "bilgi").json", kabul: "application/vnd.github.raw+json").0) } catch is YokHatasi { return nil }
    }
    func yayinlar() async throws -> [Yayin] {
        let d: Data
        do { d = try await istek("GET", "/contents/yayin").0 } catch is YokHatasi { return [] }
        let l = ((try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] ?? []).compactMap { $0["type"] as? String == "dir" ? $0["name"] as? String : nil }
        var s: [Yayin] = []
        for k in l { for apk in [false, true] { if let y = try? await yayinOku(k, apk: apk) { s.append(y) } } }
        return s.sorted { $0.yayin > $1.yayin }
    }
    func yayindanKaldir(_ y: Yayin) async throws {
        let etiket = "\(y.android ? "apk" : "yayin")-\(y.kimlik)"
        for d in y.android ? ["android.json"] : ["bilgi.json", "manifest.plist"] { try await sil("/contents/yayin/\(y.kimlik)/\(d)") }
        if let no = try await surumBul(etiket)?["id"] as? Int { _ = try await istek("DELETE", "/releases/\(no)") }
        _ = try? await istek("DELETE", "/git/refs/tags/\(etiket)")
    }
}
