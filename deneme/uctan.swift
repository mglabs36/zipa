// Zipa'nın gerçek kodunu Mac'te çalıştırır (Catalyst): depodan alma, düzenleme, yükleme, şablonlar. Kullanım: uctan <çıktı klasörü> <deneme dalı>
import SwiftUI
extension Color { static let zipaTuruncu = Color.orange }
setvbuf(stdout, nil, _IONBF, 0)
struct Yanlis: Error, CustomStringConvertible { let description: String }
func dogru(_ d: Bool, _ ne: String) throws { print(d ? "  tamam: \(ne)" : "  YANLIŞ: \(ne)"); if !d { throw Yanlis(description: ne) } }
func atmali(_ ne: String, _ is_: () async throws -> Void) async throws -> String { do { try await is_() } catch { print("  tamam, engellendi: \(ne): \(error.localizedDescription)"); return error.localizedDescription }; throw Yanlis(description: "engellenmedi: \(ne)") }
let cikti = URL(fileURLWithPath: CommandLine.arguments[1]), dal = CommandLine.arguments[2]
let hesap = MacHesabi(depo: "mglabs36/zipa-derle", jeton: ProcessInfo.processInfo.environment["GH_TOKEN"]!, anahtar: MacKilidi.yeniAnahtar())

final class TaklitGitHub: URLProtocol {
    static var kod = 200, son = "", sayi = 0, govde: [String: Any] = [:]
    override class func canInit(with r: URLRequest) -> Bool { r.url?.host == "api.github.com" }
    override class func canonicalRequest(for r: URLRequest) -> URLRequest { r }
    override func stopLoading() {}
    override func startLoading() {
        var v = request.httpBody ?? Data()
        if let s = request.httpBodyStream { s.open(); var t = [UInt8](repeating: 0, count: 4096); while true { let n = s.read(&t, maxLength: 4096); if n <= 0 { break }; v.append(contentsOf: t[0..<n]) }; s.close() }
        let g = (try? JSONSerialization.jsonObject(with: v)) as? [String: Any] ?? [:], m = request.httpMethod ?? "", sil = m == "DELETE"
        Self.govde = g; Self.son = m + " " + (request.url?.path ?? ""); Self.sayi += 1
        let c = Self.kod == 200 ? (sil ? 204 : 200) : Self.kod
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: c, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        if !sil { client?.urlProtocol(self, didLoad: try! JSONSerialization.data(withJSONObject: ["full_name": "mglabs36/" + (g["name"] as? String ?? "?"), "private": g["private"] ?? true, "description": g["description"] ?? NSNull(), "default_branch": "main"])) }
        client?.urlProtocolDidFinishLoading(self)
    }
}

@MainActor func calis() async throws {
    let b = MacBaglantisi(hesap), depo = ProjeDeposu()
    for p in depo.projeler { depo.sil(p) }
    func al(_ d: String, _ dal: String, derle: Bool = false) async throws -> Proje {
        depo.acilacak = nil; await depo.gitHubdanAl(GitHubKaynagi(depo: d, dal: dal), hesap, derle: derle)
        guard depo.hata.isEmpty, let i = depo.acilacak, let p = depo.projeler.first(where: { $0.id == i }) else { throw Yanlis(description: "\(d) alınamadı: \(depo.hata)") }
        print("  \(p.ad), \(p.kimlik), sürüm \(p.surum), \(p.tur), hafif: \(p.hafif)"); return p
    }
    print("== Sonucu indirme")
    let zh = MacHesabi(depo: "mglabs36/zipa", jeton: hesap.jeton, anahtar: hesap.anahtar), zb = MacBaglantisi(zh), buyukVeri = Data((0..<(60 << 20)).map { UInt8(truncatingIfNeeded: $0 &* 131 >> 3) })
    let ta = try await zb.yaz("POST", "https://api.github.com/repos/mglabs36/zipa/releases", ["tag_name": "indirme-deneme-" + dal, "name": "Deneme", "draft": true, "body": "derleniyor"])["id"] as! Int
    var yr = URLRequest(url: URL(string: "https://uploads.github.com/repos/mglabs36/zipa/releases/\(ta)/assets?name=sonuc")!); yr.httpMethod = "POST"; yr.setValue("Bearer " + zh.jeton, forHTTPHeaderField: "Authorization"); yr.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
    _ = try await URLSession.shared.upload(for: yr, from: try MacKilidi.kilitle(buyukVeri, zh.anahtar))
    final class Yazilar: @unchecked Sendable { var l: [String] = [] }; let yazilar = Yazilar()
    let gelenVeri = try await zb.bekle(ta, apk: true) { yazilar.l.append($0) }; await zb.isiSil(ta)
    print("  \(yazilar.l.map { $0.replacingOccurrences(of: "\n", with: " ") })"); try dogru(gelenVeri == buyukVeri && yazilar.l.first == "Derlendi, indiriliyor (60 MB)…", "sonuç eksiksiz indi")

    print("== Depo yönetimi (taklit GitHub; gerçek depoya dokunmaz)")
    URLProtocol.registerClass(TaklitGitHub.self)
    let ye = try await b.depoAc("Yeni-Depo", aciklama: "ş", gizli: true)
    try dogru(ye.id == "mglabs36/Yeni-Depo" && ye.gizli && ye.aciklama == "ş" && TaklitGitHub.son == "POST /user/repos" && TaklitGitHub.govde["private"] as? Bool == true, "gizli depo açıldı")
    let yd = try await b.depoDuzenle(ye, ad: "Baska-Ad", aciklama: "yeni"); try dogru(yd.id == "mglabs36/Baska-Ad" && yd.aciklama == "yeni" && TaklitGitHub.son == "PATCH /repos/mglabs36/Yeni-Depo", "ad değişti")
    let onceki = TaklitGitHub.sayi
    _ = try await atmali("adı yanlış yazarak silme") { try await b.depoSil(yd, yazilan: "baska-ad") }
    for d in ["mglabs36/zipa", "mglabs36/zipa-derle", "MGLabs36/Zipa", "apple/swift"] { let k = GitHubDeposu(id: d, gizli: false, tarih: nil, varsayilan: "main")
        _ = try await atmali("\(d) silme") { try await b.depoSil(k, yazilan: k.ad) }; _ = try await atmali("\(d) ad değiştirme") { _ = try await b.depoDuzenle(k, ad: "x", aciklama: "") } }
    try dogru(TaklitGitHub.sayi == onceki, "engellenenlerde istek hiç gitmedi")
    try await b.depoSil(yd, yazilan: "Baska-Ad"); try dogru(TaklitGitHub.son == "DELETE /repos/mglabs36/Baska-Ad", "depo silindi")
    TaklitGitHub.kod = 403; let iz = try await atmali("izinsiz anahtar") { _ = try await b.depoAc("a", aciklama: "", gizli: true) }; try dogru(iz.contains("Administration"), "eksik izin söylendi")
    TaklitGitHub.kod = 401; let sr = try await atmali("süresi dolmuş anahtar") { try await b.depoSil(yd, yazilan: "Baska-Ad") }; try dogru(sr.contains("Süresi"), "anahtar sorunu söylendi")
    TaklitGitHub.kod = 422; let ay = try await atmali("aynı ad") { _ = try await b.depoAc("a", aciklama: "", gizli: true) }; try dogru(ay.contains("zaten"), "aynı ad söylendi")
    URLProtocol.unregisterClass(TaklitGitHub.self)
    try dogru(DepoAdi.oner("Yılan Oyunu: Şahane/2") == "Yilan-Oyunu-Sahane-2" && DepoAdi.oner("İğde") == "Igde" && !DepoAdi.gecerli("a b") && !DepoAdi.gecerli("ş") && !DepoAdi.gecerli("..") && DepoAdi.gecerli("a.b_c-1"), "depo adları")

    print("== Yayın bağlantısı")
    func yb(_ kur: String, _ apk: String?) -> String { Yayin(ad: "A", kimlik: "com.a.b", surum: "1", yayin: 1, not: "", kur: kur, simge: nil, apk: apk).baglanti.absoluteString }
    let yk = "https://mglabs36.github.io/zipa/kur/#"
    try dogru(yb("https://raw.githubusercontent.com/mglabs36/zipa-derle/abc/yayin/com.a.b/manifest.plist", nil) == yk + "com.a.b" && yb("", "https://github.com/mglabs36/zipa-derle/releases/download/x/1.apk") == yk + "com.a.b", "kendi bağlantıların aynı")
    try dogru(yb("https://raw.githubusercontent.com/arkadas/zipa-derle/abc/yayin/com.a.b/manifest.plist", nil) == yk + "arkadas/zipa-derle/com.a.b" && yb("", "https://github.com/arkadas/zipa-derle/releases/download/x/1.apk") == yk + "arkadas/zipa-derle/com.a.b", "başka hesabın bağlantısı kendi deposuna gider")

    print("== Dal sürümleri")
    let dallar = try await b.dallar(GitHubDeposu(id: "mglabs36/MG-Muzik", gizli: false, tarih: nil, varsayilan: "main"))
    for (d, v) in [("surum-2.3", "2.6"), ("main", "2.1")] { let s = await b.surum("mglabs36/MG-Muzik", dallar.first { $0.id == d }!.sha) ?? "yok"; try dogru(s.hasPrefix(v), "\(d) → \(s)") }

    print("== Depodan alma")
    let yilan = try await al("mglabs36/3310-yilan-oyunu", "main"); try dogru(yilan.cerceveli && yilan.sha?.count == 40, "yılan oyunu")
    if !yilan.hafif { try dogru(yilan.agac!.degisenler(yilan.depoKoku) == [], "yeni inen kodda değişiklik görünmüyor") }
    // En büyük açık depo: tamamı inmeden tanınmalı
    let muzik = try await al("mglabs36/MG-Muzik", "surum-2.3")
    let agac = try await b.agac("mglabs36/MG-Muzik", muzik.sha!)!; print("  depo boyu \(agac.toplam >> 20) MB, telefonda \(try FileManager.default.subpathsOfDirectory(atPath: muzik.klasor.path).reduce(0) { $0 + (((try? FileManager.default.attributesOfItem(atPath: muzik.klasor.appendingPathComponent($1).path)[.size]) as? Int) ?? 0) } >> 10) KB")
    try dogru(muzik.macGerekli && !muzik.engelli && muzik.agac!.degisenler(muzik.depoKoku) == [], "MG Müzik tanındı")
    try (try await b.uzakPaket(muzik))!.write(to: cikti.appendingPathComponent("muzik.zip"))

    print("== Zorla hafif alma (yılan)")
    let g = MacBaglantisi.gecici(), k = GitHubKaynagi(depo: "mglabs36/3310-yilan-oyunu", dal: "main"); try FileManager.default.createDirectory(at: g, withIntermediateDirectories: true)
    let ha = try await b.hafifIndir(k, yilan.agac!, g); let hb = try ProjeDeposu.coz(zipa_proje_oku(g.path))
    for a in ["tur", "ad", "kimlik", "surum", "simgeDosyasi", "cerceve", "hedef"] { try dogru(hb[a] as? String == yilan.bilgi[a] as? String, "hafif \(a): \(hb[a] ?? "yok")") }
    try dogru(ha!.dosyalar.values.contains { $0.bos == true }, "büyük dosyalar inmedi")

    print("== Düzenleme ve yükleme (geçici dal)")
    let kz = GitHubKaynagi(depo: "mglabs36/zipa", dal: dal); var z = try await al(kz.depo, kz.dal); let id = z.id
    func guncel() -> Proje { depo.projeler.first { $0.id == id }! }
    let bosmu = try await b.planla(z, kz).bos; try dogru(bosmu, "değişmeyen projede yüklenecek bir şey yok")
    try depo.dosyaYaz(id, "README.md", Data("deneme ş\n".utf8), yeni: false); try depo.klasorAc(id, "Yeni Klasör"); try depo.dosyaYaz(id, "Yeni Klasör/şöyle.txt", Data("içerik\n".utf8), yeni: true)
    let ikili = FileManager.default.temporaryDirectory.appendingPathComponent("resim.bin"); let iv = Data((0..<90_000).map { UInt8(truncatingIfNeeded: $0 &* 31) }); try iv.write(to: ikili); try depo.dosyaEkle(id, "", [ikili])
    try depo.dosyaSil(id, "deneme/kilit.swift"); try depo.dosyaTasi(id, "deneme/hazir.cpp", "deneme/hazir2.cpp")
    _ = try await atmali("var olan dosyayı yeniden açma") { try depo.dosyaYaz(id, "README.md", Data(), yeni: true) }
    _ = try await atmali("proje dışına yazma") { try depo.dosyaYaz(id, "../../x", Data(), yeni: true) }
    await depo.yenidenOku(id); z = guncel(); try dogru(z.yerelDegisti && z.depo == kz && z.silinenler == ["deneme/hazir.cpp", "deneme/kilit.swift"], "değişiklikler not edildi: \(z.silinenler)")
    try (try await b.uzakPaket(z))!.write(to: cikti.appendingPathComponent("zipa.zip"))
    let pl = try await b.planla(z, kz); print("  plan: yeni \(pl.yeni) değişen \(pl.degisen) silinen \(pl.silinen)")
    try dogru(Set(pl.yeni.map(\.precomposedStringWithCanonicalMapping)) == ["Yeni Klasör/şöyle.txt", "resim.bin", "deneme/hazir2.cpp"] && pl.degisen == ["README.md"] && pl.silinen.count == 2, "yükleme planı")
    let once = pl.agac!; let ya = try await b.yukle(z, kz, pl, not: "Zipa yükleme denemesi") { _ in }; try depo.yuklendi(id, kz, ya)
    let uz = try await b.agac(kz.depo, try await b.sonSha(kz))!
    try dogru(uz.sha == ya.sha && Set(uz.dosyalar.keys) == Set(ya.dosyalar.keys) && uz.dosyalar.allSatisfy { ya.dosyalar[$0]?.sha == $1.sha && ya.dosyalar[$0]?.mod == $1.mod }, "depo beklenen hâlde")
    let gelen = try await b.dosya(kz.depo, uz.dosyalar["resim.bin"]!.sha); try dogru(gelen == iv, "ikili dosya bozulmadı")
    try dogru(uz.dosyalar.filter { once.dosyalar[$0]?.sha != $1.sha }.count == 4 && once.dosyalar.count + 1 == uz.dosyalar.count, "başka hiçbir dosya değişmedi")
    let temizmi = try await b.planla(guncel(), kz).bos; try dogru(!guncel().yerelDegisti && temizmi, "yükledikten sonra temiz")
    _ = try await b.yaz("PUT", "https://api.github.com/repos/\(kz.depo)/contents/baska.txt", ["message": "başkası", "content": "YQ==", "branch": dal])
    try depo.dosyaYaz(id, "README.md", Data("ikinci\n".utf8), yeni: false)
    _ = try await atmali("başka yerden değişen depoya yazma") { _ = try await b.planla(guncel(), kz) }
    try depo.dosyaYaz(id, "anahtar.txt", Data(("gh" + "p_" + String(repeating: "a", count: 36)).utf8), yeni: true); depo.projeler.first { $0.id == id }.map { var p = $0; p.bilgi["kaynakDepo"] = ["depo": kz.depo, "dal": kz.dal, "sha": ""]; depo.kaydet(p) }
    await depo.yeniKodaBak(hesap)
    print("== Yeniden alma ve sürüm")
    let y2 = try await al(kz.depo, kz.dal); try dogru(y2.id != id && !y2.yerelDegisti && FileManager.default.fileExists(atPath: y2.depoKoku.appendingPathComponent("baska.txt").path), "son kod geldi")

    print("== Yeni projeler")
    for s in Sablon.allCases {
        try await depo.olustur(s, ad: "Deneme \"Ş\" \(s.rawValue)", kimlik: "com.mglabs.zipa.sab\(s.rawValue)"); let i = depo.acilacak!, p = depo.projeler.first { $0.id == i }!
        print("  \(p.ad), \(p.kimlik), \(p.tur), \(p.notlar.map(\.metin))"); try dogru(!p.engelli && p.kimlik == "com.mglabs.zipa.sab\(s.rawValue)" && p.ad == "Deneme \"Ş\" \(s.rawValue)", s.ad)
        if s == .swiftui {
            try depo.klasorAc(i, "Kaynak/Alt"); try depo.dosyaYaz(i, "Kaynak/Alt/Ek.swift", Data("import SwiftUI\nlet ek = 1\n".utf8), yeni: true); await depo.yenidenOku(i)
            let q = depo.projeler.first { $0.id == i }!; try dogru(q.kaynaklar.count == p.kaynaklar.count + 1 && q.ad == p.ad && q.kimlik == p.kimlik, "yeni dosya derlemeye girdi")
            _ = try await atmali("dolu depoya başka proje yükleme") { _ = try await b.planla(q, kz) }
        }
        if s != .basit { try Derleyici.ziple(p.klasor).write(to: cikti.appendingPathComponent("\(s.rawValue).zip")) }
    }
    print("== Android")
    var moto = try await al("mglabs36/motoplay", "main"); try dogru(moto.apk && !moto.ikisiDe && moto.macGerekli && !moto.engelli && moto.kimlik == "com.motoplay.app" && moto.kimlikUygun, "MotoPlay Android projesi")
    moto.apkHazirla(hesap.depo); depo.kaydet(moto); try dogru(moto.apkKodu > 29_000_000 && (moto.bilgi["apk"] as? [String: Any])?["kimlik"] as? String == "com.motoplay.app", "APK tarifi")
    var maas = try await al("mglabs36/maas-hesapla", "main"); try dogru(maas.ikisiDe && !maas.apk && maas.kimlik == "com.mglabs.maashesapla.ios", "Maaş Hesapla iPhone tarafı")
    maas.surum = "9.1"; maas.apk = true; maas.surum = "3.2"; try dogru(maas.kimlik == "com.mglabs.maashesapla" && maas.isNo == maas.id + "-apk" && maas.surum == "3.2", "Maaş Hesapla Android tarafı"); depo.kaydet(maas)
    maas = try await al("mglabs36/maas-hesapla", "main"); try dogru(maas.apk && maas.surum == "3.2", "kod yenilenince Android seçimi durdu"); maas.apk = false; try dogru(maas.surum == "9.1", "iPhone sürümü durdu"); depo.kaydet(maas)
    // 0.1.41 ile eklenmiş büyük proje: Gradle dosyaları sonradan iner
    if maas.hafif { print("  hafif") }
    maas.bilgi["hedefler"] = nil; depo.kaydet(maas); depo.okunacak.insert(maas.id); await depo.yenidenOku(maas.id); try dogru(depo.projeler.first { $0.id == maas.id }!.ikisiDe, "eski kayıt yeniden okundu")

    print("== Deposu değişen proje")
    let bp = depo.projeler.first { $0.depo != nil && !$0.hafif }!, eskiDepo = bp.depo!.depo, bs = bp.sha
    depo.depoAdiDegisti(eskiDepo, "mglabs36/yeni-ad"); var bg = depo.projeler.first { $0.id == bp.id }!; try dogru(bg.depo?.depo == "mglabs36/yeni-ad" && bg.sha == bs, "ad değişince proje yeni depoya bağlı")
    depo.depoSilindi("mglabs36/yeni-ad"); bg = depo.projeler.first { $0.id == bp.id }!; try dogru(bg.depo == nil && FileManager.default.fileExists(atPath: bg.depoKoku.path), "depo silinince proje telefonda duruyor")
    depo.kaydet(bp)

    print("== Dışa aktarma ve geri ekleme")
    func disari(_ p: Proje) async throws -> URL { let z = try await DisaAktar.hazirla(p, b); print("  \(z.lastPathComponent), \((try FileManager.default.attributesOfItem(atPath: z.path)[.size] as? Int ?? 0) >> 10) KB"); return z }
    func geri(_ z: URL, ayri: Bool = false) async throws -> Proje { let i = try await depo.ekle(z, onayli: true, ayri: ayri); return depo.projeler.first { $0.id == i }! }
    var yl = try await al("mglabs36/3310-yilan-oyunu", "main"); let ylAgac = yl.agac!
    try depo.dosyaYaz(yl.id, "README.md", Data("ek ş\n".utf8), yeni: false); let silinecek = ylAgac.dosyalar.keys.filter { $0.hasSuffix(".md") && $0 != "README.md" || $0.hasSuffix(".yml") }.sorted().first; if let s = silinecek { try depo.dosyaSil(yl.id, s) }
    yl = depo.projeler.first { $0.id == yl.id }!; yl.ad = "Yılan: Şahane/2"; yl.kimlik = "com.mglabs.yilan2"; yl.surum = "7.8"; yl.apk = true; yl.surum = "1.9"; depo.kaydet(yl)
    let yz = try await disari(yl); _ = try await atmali("yüklenmemiş değişikliğin üstüne sormadan yazma") { _ = try await depo.ekle(yz) }
    var g2 = try await geri(yz, ayri: true); try dogru(g2.id != yl.id && depo.projeler.contains { $0.id == yl.id }, "ayrı eklendi")
    try dogru(g2.ad == yl.ad && g2.kimlik == yl.kimlik && g2.surum == "1.9" && g2.apk && g2.depo == yl.depo && g2.sha == yl.sha && g2.yerelDegisti && g2.silinenler == yl.silinenler, "seçimler ve GitHub bağlantısı geri geldi: \(g2.silinenler)"); g2.apk = false; try dogru(g2.surum == "7.8" && g2.kimlik == "com.mglabs.yilan2", "iPhone seçimleri")
    try dogru(g2.agac!.degisenler(g2.depoKoku).map(\.precomposedStringWithCanonicalMapping) == ["README.md"] && !FileManager.default.fileExists(atPath: g2.depoKoku.appendingPathComponent(DisaAktar.dosyaAdi).path), "yalnızca değişen dosya değişik görünüyor: \(g2.agac!.degisenler(g2.depoKoku).prefix(5))")
    depo.sil(g2)
    // Büyük depo: telefonda olmayan kod GitHub'dan tamamlanır
    let mz = try await disari(muzik), mg = try await geri(mz, ayri: true); try dogru(!mg.hafif && mg.ad == muzik.ad && mg.kimlik == muzik.kimlik && !mg.yerelDegisti && mg.silinenler.isEmpty && mg.agac!.degisenler(mg.depoKoku) == [], "büyük proje eksiksiz döndü"); depo.sil(mg)
    // GitHub'da olmayan proje
    let yerel = depo.projeler.first { $0.depo == nil }!, lz = try await disari(yerel), lg = try await geri(lz, ayri: true)
    let l1 = Set(DepoAgaci.yereller(yerel.depoKoku).map(\.precomposedStringWithCanonicalMapping)), l2 = Set(DepoAgaci.yereller(lg.depoKoku).map(\.precomposedStringWithCanonicalMapping)); try dogru(l1 == l2 && lg.ad == yerel.ad && lg.kimlik == yerel.kimlik && lg.tur == yerel.tur, "yerel proje aynen döndü"); depo.sil(lg)
    let yy = try await geri(lz); try dogru(!depo.projeler.contains { $0.id == yerel.id } && yy.ad == yerel.ad, "yerine kondu")
    print("== Önceki derlemeler")
    let fm = FileManager.default, kd = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("derlemeler/\(y2.id)")
    try? fm.removeItem(at: kd); try fm.createDirectory(at: kd, withIntermediateDirectories: true); try Data("ipa".utf8).write(to: kd.appendingPathComponent("A.ipa")); try JSONEncoder().encode(Derleyici.Kayit(dosya: "A.ipa", ad: "A", kimlik: "a.b", surum: "1.5", yayin: 1000, imzali: true, yazi: "")).write(to: kd.appendingPathComponent("kayit.json"))
    try dogru(Derleyici.kayitlar(y2.id).map(\.surum) == ["1.5"] && fm.fileExists(atPath: kd.appendingPathComponent("1000/A.ipa").path), "eski düzen taşındı")
    let y3 = try await al(kz.depo, kz.dal, derle: true); try dogru(Derleyici.kayitlar(y3.id).map(\.surum) == ["1.5"] && y3.surum == "1.5.1" && depo.derlenecek == y3.id, "kod yenilenince derleme saklandı, sürüm arttı: \(y3.surum)")
    let d = Derleyici.icin(y3); try dogru(d.durum == .bekliyor, "yeni kod derlenmeyi bekliyor"); d.don(y3, Derleyici.kayitlar(y3.id)[0]); try dogru(d.kurulacak?.surum == "1.5" && d.eski, "önceki sürüme dönüldü")
    print("== Zipa kapanıp açılınca süren iş")
    let q = depo.projeler.first { $0.id != y3.id && !$0.apk && $0.depo != nil }!
    func eskiKoy(_ p: Proje) throws { let k = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("derlemeler/\(p.isNo)/1500")
        try fm.createDirectory(at: k, withIntermediateDirectories: true); try Data("eski".utf8).write(to: k.appendingPathComponent("A.ipa")); try JSONEncoder().encode(Derleyici.Kayit(dosya: "A.ipa", ad: p.ad, kimlik: p.kimlik, surum: "1.0", yayin: 1500, imzali: true, yazi: "A.ipa hazır")).write(to: k.appendingPathComponent("kayit.json")) }
    func isAc(_ ad: String, _ dosya: String?) async throws -> Int {
        let no = try await zb.yaz("POST", "https://api.github.com/repos/mglabs36/zipa/releases", ["tag_name": ad + "-" + dal, "name": "Deneme", "draft": true, "body": "derleniyor"])["id"] as! Int
        if let dosya { var r = yr; r.url = URL(string: "https://uploads.github.com/repos/mglabs36/zipa/releases/\(no)/assets?name=sonuc"); _ = try await URLSession.shared.upload(for: r, from: try MacKilidi.kilitle(try Data(contentsOf: URL(fileURLWithPath: dosya)), zh.anahtar)) }
        return no
    }
    func silindi(_ no: Int) async throws -> Bool { for _ in 0..<15 { do { _ = try await zb.al("https://api.github.com/repos/mglabs36/zipa/releases/\(no)") } catch is Sorun { return true }; try await Task.sleep(nanoseconds: 2_000_000_000) }; return false }
    func bekle(_ d: Derleyici, _ kosul: (Derleyici.Durum) -> Bool) async throws { for _ in 0..<120 where !kosul(d.durum) { try await Task.sleep(nanoseconds: 500_000_000) } }
    let ud = UserDefaults.standard; ud.set(false, forKey: "derlemeBildirimi") // komut satırı programı bildirim gönderemez
    let paketler = cikti.deletingLastPathComponent()
    // iPhone: eski derleme varken biten iş alınır
    var qi = q; qi.kimlik = "com.mglabs.sonuc"; depo.kaydet(qi); try eskiKoy(qi)
    let n1 = try await isAc("sonuc-ios", paketler.appendingPathComponent("ios.zip").path); ud.set(n1, forKey: "macisi|" + qi.isNo); ud.set(Date().timeIntervalSince1970 - 600, forKey: "macbas|" + qi.isNo)
    let qd = Derleyici.icin(qi); try dogru({ if case .bitti = qd.durum { return true }; return false }(), "açılışta eski derleme duruyor"); try dogru(Derleyici.suruyor(qi.id), "iş sürüyor sayılıyor")
    Derleyici.surdur(depo.projeler, zh); try dogru(qd.durum == .calisiyor, "iş kendiliğinden sürdü"); try await bekle(qd) { $0 != .calisiyor }
    try dogru(qd.durum == .imzaBekliyor, "biten derleme alındı, imza soruluyor: \(qd.gunluk)"); let g1 = try await silindi(n1); try dogru(g1 && Derleyici.bekleyen(qi) == nil && !Derleyici.suruyor(qi.id), "telefona yazıldıktan sonra GitHub'dan silindi")
    // Android: seçili taraf iPhone iken Android'in işi de alınır
    var qa = depo.projeler.first { $0.ikisiDe && $0.depo != nil && $0.id != qi.id }!; qa.apk = false; depo.kaydet(qa); var qb = qa; qb.apk = true; qb.kimlik = "com.mglabs.sonuc"; qa.bilgi["secilenApkKimlik"] = "com.mglabs.sonuc"; depo.kaydet(qa)
    let n2 = try await isAc("sonuc-apk", paketler.appendingPathComponent("apk.zip").path); ud.set(n2, forKey: "macisi|" + qb.isNo); let ad = Derleyici.icin(qb)
    Derleyici.surdur(depo.projeler, zh); try await bekle(ad) { $0 != .calisiyor }; print("  Android: \(ad.durum), \(ad.gunluk.prefix(120))")
    if case .bitti = ad.durum { let g2 = try await silindi(n2); try dogru(g2 && Derleyici.bekleyen(qb) == nil, "APK imzalandı, sonra GitHub'dan silindi") } else { try dogru(ad.durum == .hata && Derleyici.bekleyen(qb) == n2, "imza atılamayınca biten derleme GitHub'da durdu"); Derleyici.unut(qb.id); _ = try await silindi(n2) }
    // Süre ve kodun yenilenmesi
    let n3 = try await isAc("sonuc-suren", nil); ud.set(n3, forKey: "macisi|" + qa.isNo); ud.set(Date().timeIntervalSince1970 - 40 * 60, forKey: "macbas|" + qa.isNo); let sd = Derleyici.icin(qa); Derleyici.surdur(depo.projeler, zh)
    for _ in 0..<40 where !sd.gunluk.contains("40 dk") { try await Task.sleep(nanoseconds: 500_000_000) }; try dogru(sd.gunluk.contains("40 dk") && sd.gunluk.contains("Normalden uzun"), "süre baştan sayılıyor, uyarı çıkıyor: \(sd.gunluk)")
    _ = try await atmali("derleme sürerken kod yenileme") { _ = try await al(qa.depo!.depo, qa.depo!.dal) }
    sd.iptal(); let g3 = try await silindi(n3); try dogru(g3 && !Derleyici.suruyor(qa.id), "iptal GitHub'daki işi sildi")
    let yok = try await atmali("GitHub'da olmayan iş") { _ = try await zb.bekle(n3) { _ in } }; try dogru(yok.contains("artık yok"), "anlaşılır ileti")
}
Task { @MainActor in do { try await calis(); print("UÇTAN UCA TAMAM"); exit(0) } catch { print("HATA: \(error)"); exit(1) } }
dispatchMain()
