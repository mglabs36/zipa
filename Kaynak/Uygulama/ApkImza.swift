import CommonCrypto
import CryptoKit
import Foundation
import Security

/// Android uygulamalarının imza anahtarı. Bu telefonda bir kez üretilir; hep aynı kalmalıdır, yoksa Android yeni sürümü eskisinin üstüne kurmaz.
struct ApkAnahtari: Codable, Equatable {
    struct Hata: LocalizedError { let errorDescription: String?; init(_ m: String) { errorDescription = m } }
    var ozel: Data        // RSA 2048, PKCS#1
    var sertifika: Data   // öz imzalı X.509

    static func uret() throws -> ApkAnahtari {
        var h: Unmanaged<CFError>?
        guard let k = SecKeyCreateRandomKey([kSecAttrKeyType as String: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits as String: 2048] as CFDictionary, &h), let v = SecKeyCopyExternalRepresentation(k, &h) as Data? else { throw Hata("İmza anahtarı üretilemedi.") }
        var a = ApkAnahtari(ozel: v, sertifika: Data())
        // Ad = Zipa, sha256WithRSAEncryption, 2026-2076
        let alg = Der.dizi(Data([0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x0b, 0x05, 0x00]))
        let ad = Der.dizi(Der.koy(0x31, Der.dizi(Data([0x06, 0x03, 0x55, 0x04, 0x03]) + Der.koy(0x0c, Data("Zipa".utf8)))))
        var no = Data((0..<16).map { _ in UInt8.random(in: 0...255) }); no[0] = no[0] & 0x3f | 0x40
        let tbs = Der.dizi(Data([0xa0, 0x03, 0x02, 0x01, 0x02]) + Der.koy(0x02, no) + alg + ad + Der.dizi(Der.koy(0x17, Data("260101000000Z".utf8)) + Der.koy(0x18, Data("20760101000000Z".utf8))) + ad + (try a.acik()))
        a.sertifika = Der.dizi(tbs + alg + Der.koy(0x03, Data([0]) + (try a.imzala(tbs))))
        return a
    }
    private func anahtar() throws -> SecKey {
        guard let k = SecKeyCreateWithData(ozel as CFData, [kSecAttrKeyType as String: kSecAttrKeyTypeRSA, kSecAttrKeyClass as String: kSecAttrKeyClassPrivate] as CFDictionary, nil) else { throw Hata("İmza anahtarı okunamadı.") }
        return k
    }
    func imzala(_ v: Data) throws -> Data {
        guard let i = SecKeyCreateSignature(try anahtar(), .rsaSignatureMessagePKCS1v15SHA256, v as CFData, nil) as Data? else { throw Hata("İmza atılamadı.") }
        return i
    }
    /// SubjectPublicKeyInfo
    func acik() throws -> Data {
        guard let p = SecKeyCopyPublicKey(try anahtar()), let v = SecKeyCopyExternalRepresentation(p, nil) as Data? else { throw Hata("İmza anahtarı okunamadı.") }
        return Der.dizi(Der.dizi(Data([0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00])) + Der.koy(0x03, Data([0]) + v))
    }
    /// Sertifikanın özeti: iki uygulamanın aynı anahtarla imzalandığını gösterir
    var parmakIzi: String { SHA256.hash(data: sertifika).map { String(format: "%02x", $0) }.joined() }
    var gecerli: Bool { SecCertificateCreateWithData(nil, sertifika as CFData).flatMap(SecCertificateCopyKey).flatMap { SecKeyCopyExternalRepresentation($0, nil) as Data? }.map { v in (try? acik())?.suffix(v.count) == v } ?? false }

    // MARK: parolalı yedek
    private struct Yedek: Codable { var zipa: String, tur: Int, tuz: Data, kutu: Data }
    private static func turet(_ parola: String, _ tuz: Data, _ tur: Int) throws -> SymmetricKey {
        let p = Array(parola.precomposedStringWithCanonicalMapping.utf8), t = Array(tuz); var o = [UInt8](repeating: 0, count: 32)
        let s = p.withUnsafeBufferPointer { b in b.withMemoryRebound(to: CChar.self) { CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), $0.baseAddress, p.count, t, t.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(tur), &o, 32) } }
        guard s == kCCSuccess else { throw Hata("Parola işlenemedi.") }
        return SymmetricKey(data: o)
    }
    func yedekle(_ parola: String) throws -> Data {
        let tuz = Data((0..<16).map { _ in UInt8.random(in: 0...255) }), tur = 600_000
        return try JSONEncoder().encode(Yedek(zipa: "apk-anahtari", tur: tur, tuz: tuz, kutu: try AES.GCM.seal(JSONEncoder().encode(self), using: Self.turet(parola, tuz, tur)).combined!))
    }
    static func yedekten(_ v: Data, _ parola: String) throws -> ApkAnahtari {
        guard let y = try? JSONDecoder().decode(Yedek.self, from: v), y.zipa == "apk-anahtari", (1000...5_000_000).contains(y.tur) else { throw Hata("Bu dosya Zipa'nın APK anahtarı yedeği değil.") }
        guard let b = try? AES.GCM.SealedBox(combined: y.kutu), let ham = try? AES.GCM.open(b, using: turet(parola, y.tuz, y.tur)) else { throw Hata("Parola yanlış ya da dosya bozulmuş.") }
        guard let a = try? JSONDecoder().decode(ApkAnahtari.self, from: ham), a.gecerli else { throw Hata("Yedekteki anahtar okunamadı.") }
        return a
    }
}

private enum Der {
    static func koy(_ tur: UInt8, _ v: Data) -> Data {
        var o = Data([tur])
        if v.count < 128 { o.append(UInt8(v.count)) } else { var n = v.count, b: [UInt8] = []; while n > 0 { b.insert(UInt8(n & 255), at: 0); n >>= 8 }; o.append(0x80 | UInt8(b.count)); o.append(contentsOf: b) }
        return o + v
    }
    static func dizi(_ v: Data) -> Data { koy(0x30, v) }
}

/// APK Signature Scheme v2: dosyanın tamamı 1 MB'lık parçalarla özetlenir, imza zip dizininin önüne konur. Android 7 ve sonrası kabul eder.
enum ApkImza {
    private static func u32(_ n: Int) -> Data { withUnsafeBytes(of: UInt32(n).littleEndian) { Data($0) } }
    private static func u64(_ n: Int) -> Data { withUnsafeBytes(of: UInt64(n).littleEndian) { Data($0) } }
    private static func boylu(_ v: Data) -> Data { u32(v.count) + v }
    private static func oku(_ v: Data, _ i: Int, _ n: Int) -> Int { (0..<n).reduce(0) { $0 | Int(v[v.startIndex + i + $1]) << (8 * $1) } }

    static func imzala(_ apk: URL, _ cikti: URL, _ a: ApkAnahtari) throws {
        let v = try Data(contentsOf: apk, options: .mappedIfSafe), bozuk = ApkAnahtari.Hata("Derlenen APK okunamadı.")
        guard v.count > 22 else { throw bozuk }
        // Zip sonu kaydı: açıklama olabileceği için sondan geriye aranır
        guard let son = (max(0, v.count - 22 - 65535)...(v.count - 22)).reversed().first(where: { oku(v, $0, 4) == 0x06054b50 && $0 + 22 + oku(v, $0 + 20, 2) == v.count }) else { throw bozuk }
        let dizin = oku(v, son + 16, 4); guard dizin + oku(v, son + 12, 4) == son, dizin < 0xffff_ffff else { throw bozuk }
        if dizin >= 24, v[(dizin - 16)..<dizin] == Data("APK Sig Block 42".utf8) { throw ApkAnahtari.Hata("APK zaten imzalı geldi.") }

        let mb = 1 << 20; var ozetler = Data(), sayi = 0
        for (b, s) in [(0, dizin), (dizin, son), (son, v.count)] {
            for i in stride(from: b, to: s, by: mb) {
                try autoreleasepool { let p = v[i..<min(i + mb, s)]; var h = SHA256(); h.update(data: Data([0xa5]) + u32(p.count)); h.update(data: p); ozetler.append(contentsOf: h.finalize()); sayi += 1; try Task.checkCancellation() }
            }
        }
        let ozet = Data(SHA256.hash(data: Data([0x5a]) + u32(sayi) + ozetler)), alg = u32(0x0103) // RSA PKCS#1 1.5, SHA-256
        let imzalanan = boylu(boylu(alg + boylu(ozet))) + boylu(boylu(a.sertifika)) + boylu(Data())
        let imzaci = boylu(imzalanan) + boylu(boylu(alg + boylu(try a.imzala(imzalanan)))) + boylu(try a.acik())
        let deger = u32(0x7109871a) + boylu(boylu(imzaci)), govde = u64(deger.count) + deger, boy = u64(govde.count + 24)
        let blok = boy + govde + boy + Data("APK Sig Block 42".utf8)

        guard FileManager.default.createFile(atPath: cikti.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
        let f = try FileHandle(forWritingTo: cikti); defer { try? f.close() }
        for i in stride(from: 0, to: dizin, by: 8 * mb) { try autoreleasepool { try f.write(contentsOf: v[i..<min(i + 8 * mb, dizin)]) } }
        try f.write(contentsOf: blok); try f.write(contentsOf: v[dizin..<son])
        var e = Data(v[son...]); e.replaceSubrange((e.startIndex + 16)..<(e.startIndex + 20), with: u32(dizin + blok.count)); try f.write(contentsOf: e)
    }
}
