// Yerel kurulum sunucusunu Mac'te gerçek HTTPS istekleriyle dener.
import Foundation
import Security

func dur(_ m: String) -> Never { print("::error::Sunucu denemesi: \(m)"); exit(1) }
@main struct Dene {
    static func main() async {
        do {
            let ipa = URL(fileURLWithPath: "/tmp/deneme.ipa"); let icerik = Data((0..<3_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) }); try icerik.write(to: ipa)
            let s = YerelSunucu(); s.uygulama = .init(ipa: ipa, ad: "Çiçek & <Böcek>", kimlik: "com.a.b"); s.hataOldu = { dur($0) }
            var gelen: GelenTelefon?; s.telefonGeldi = { gelen = $0 }
            try await s.baslat(ag: false)
            for _ in 0..<5 { s.durdur(); try await s.baslat(ag: false); if let h = await s.kendiniDene() { dur("yeniden açılış: \(h)") } }
            if SunucuKimligi.guveniliyor() { dur("yüklenmemiş sertifikaya güvenildi") }
            let o = URLSession(configuration: .ephemeral, delegate: Guven(kok: SecCertificateCreateWithData(nil, try SunucuKimligi.kok().sertifika as CFData)!), delegateQueue: nil)
            func al(_ y: String, _ h: [String: String] = [:], _ g: Data? = nil) async throws -> (Data, HTTPURLResponse) {
                var r = URLRequest(url: URL(string: y)!); for (k, v) in h { r.setValue(v, forHTTPHeaderField: k) }; if let g { r.httpMethod = "POST"; r.httpBody = g }
                let (d, c) = try await o.data(for: r); return (d, c as! HTTPURLResponse)
            }
            let (a, _) = try await al(s.httpKok); guard String(decoding: a, as: UTF8.self).contains("Çiçek &amp; &lt;Böcek&gt;") else { dur("sayfa") }
            let (m, _) = try await al(s.httpsKok + "/kur.plist"); guard String(decoding: m, as: UTF8.self).contains("com.a.b") else { dur("manifest") }
            let (t, tc) = try await al(s.httpsKok + "/uygulama.ipa"); guard t == icerik, tc.statusCode == 200 else { dur("ipa") }
            // bağlantı erken kapatılırsa indirme yaklaşık yüzde bir ihtimalle kopar; bu yüzden çok kez denenir
            for i in 1...200 { let (d, _) = try await al(s.httpsKok + "/uygulama.ipa"); guard d == icerik else { dur("ipa \(i). indirmede eksik") } }
            for k in ["https://127.0.0.1:8443", "http://127.0.0.1:8017"] { let (d, _) = try await al(k + "/yerel/uygulama.ipa"); guard d == icerik else { dur("yerel yol \(k)") } }
            guard YerelSunucu.itms("https://a.b/ç.plist?x=1") == "itms-services://?action=download-manifest&url=https%3A%2F%2Fa%2Eb%2F%C3%A7%2Eplist%3Fx%3D1" else { dur("bağlantı \(YerelSunucu.itms("https://a.b/ç.plist?x=1"))") }
            let (p, pc) = try await al(s.httpsKok + "/uygulama.ipa", ["Range": "bytes=1000-1999"]); guard pc.statusCode == 206, p == icerik[1000..<2000] else { dur("parça") }
            let (_, x) = try await al("http://127.0.0.1:8017/yanlis"); guard x.statusCode == 404 else { dur("yanlış adres açıldı") }
            let g = Data([0x30, 0x80, 1, 2]) + (try PropertyListSerialization.data(fromPropertyList: ["UDID": "00008160-0000000000000001", "PRODUCT": "iPhone17,1"], format: .xml, options: 0)) + Data([0, 0])
            _ = try await al(s.httpsKok + "/telefon", [:], g); guard gelen?.udid == "00008160-0000000000000001", gelen?.model == "iPhone17,1" else { dur("telefon bilgisi") }
            print("::notice::Yerel kurulum sunucusu HTTPS denemelerinin hepsinden geçti"); exit(0)
        } catch { dur("\(error)") }
    }
}
/// Kök sertifika elle güvenilir yapılmış gibi davranır; ad ve kısıt denetimleri yine Apple'ındır.
final class Guven: NSObject, URLSessionDelegate {
    let kok: SecCertificate; init(kok: SecCertificate) { self.kok = kok }
    func urlSession(_ s: URLSession, didReceive c: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        guard let t = c.protectionSpace.serverTrust else { return (.performDefaultHandling, nil) }
        SecTrustSetAnchorCertificates(t, [kok] as CFArray); var h: CFError?
        guard SecTrustEvaluateWithError(t, &h) else { print("::error::Apple sertifikayı reddetti: \(h.map { "\($0)" } ?? "")"); return (.cancelAuthenticationChallenge, nil) }
        return (.useCredential, URLCredential(trust: t))
    }
}
