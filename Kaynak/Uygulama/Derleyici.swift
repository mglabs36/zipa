import UIKit

enum Dil: String, CaseIterable, Identifiable {
    case swift = "Swift", objc = "Objective-C"
    var id: String { rawValue }
    var uzanti: String { self == .swift ? "swift" : "m" }
    var ornek: String {
        Bundle.main.url(forResource: "ornek", withExtension: uzanti, subdirectory: "MiniSDK").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }
}

enum Derlenecek {
    case kod(String, Dil), proje(Proje), mac(Proje, MacHesabi)
    var apk: Bool { if case .mac(let p, _) = self { return p.apk }; return false }
}

/// Kodu telefonda derleyip IPA'ya çeviren akış.
@MainActor
final class Derleyici: ObservableObject {
    enum Durum: Equatable { case bekliyor, calisiyor, imzaBekliyor, bitti(URL), hata }
    @Published var durum: Durum = .bekliyor { didSet { aciklama = durum == .hata && !imzadaTakildi ? HataAciklama.bul(gunluk + "\n" + tamGunluk) : []; gunlukDosyasi = durum == .hata ? gunlukYaz() : nil } }
    /// Hatanın Türkçe açıklaması
    @Published private(set) var aciklama: [String] = []
    /// Hata olunca paylaşılabilen metin dosyası
    @Published private(set) var gunlukDosyasi: URL?
    private var tamGunluk = "", isBilgisi = ""
    @Published var gunluk = ""
    /// Fermuarın ne kadarının kapandığı (0-1)
    @Published private(set) var ilerleme = 0.0

    /// Ad Hoc imzalı son sonuç; telefona yalnızca bu kurulabilir.
    private(set) var kurulacak: KurulacakUygulama?
    private var yenidenImza = false
    private var gorev: Task<Void, Never>?
    /// Her derlemenin sırası. İptal edilen bir iş geç biterse ekrana dokunamaz.
    private var sira = 0
    /// Derleme bitti ama imzada takıldı: imza yeniden sorulur, baştan derlenmez
    @Published private(set) var imzadaTakildi = false

    /// Derleme bitince sorulan imza. hesap nil ise imzasız.
    func imzaSec(_ hesap: ImzaHesabi?, _ guncel: Derlenecek? = nil) {
        guard let i = guncel ?? suren, durum != .calisiyor else { return }
        yenidenImza = true
        basla(i, ad: surenAd, kimlik: surenKimlik, hesap: hesap, sor: false)
    }
    /// Hazır uygulama için imzayı yeniden sorar
    func imzaSor(_ i: Derlenecek, ad: String, kimlik: String) {
        guard durum != .calisiyor else { return }
        suren = i; surenAd = ad; surenKimlik = kimlik; kurulacak = nil; ilerleme = 0.88; gunluk = Self.soru; durum = .imzaBekliyor
    }
    /// Sorudan vazgeçilince önceki hazır derlemeye döner
    func imzaVazgec(_ p: Proje) { guard durum == .imzaBekliyor else { return }; UserDefaults.standard.removeObject(forKey: "macimza|" + p.isNo); ilerleme = 0; durum = .bekliyor; geriYukle(p) }
    static func hazirVar(_ p: Proje) -> Bool { secili(p.isNo) != nil }
    private static let soru = "Derlendi. Şimdi imzayı seç."
    private var surenAd = "", surenKimlik = ""
    /// Derleme GitHub'da sürüyor ama telefon izleyemedi (internet ya da erişim anahtarı)
    private var izlenemedi = false
    private var suren: Derlenecek?

    /// Derlemeyi bırakır. Mac'teki iş geri alınır, önceki hazır derleme varsa o görünür.
    func iptal() {
        guard durum == .calisiyor else { return }
        birak()
        switch suren {
        case .mac(let p, let m)?:
            if let no = Self.bekleyen(p) { UserDefaults.standard.removeObject(forKey: Self.isAnahtari(p.isNo)); Task { await MacBaglantisi(m).isiSil(no) } }
            geriYukle(p)
        case .proje(let p)?: geriYukle(p)
        default: break
        }
    }
    private func birak() { sira += 1; gorev?.cancel(); gorev = nil; yenidenImza = false; ilerleme = 0; gunluk = ""; durum = .bekliyor }

    // MARK: derleme klasörleri
    /// Her derleme kendi klasöründe çalışır; aynı anda süren ya da iptal edilip henüz durmamış başka bir derlemeyle karışmaz.
    /// Zipa'nın önceki açılışından kalanlar ilk kullanımda silinir.
    nonisolated private static let yapiKoku: URL = {
        let k = FileManager.default.temporaryDirectory.appendingPathComponent("derleme", isDirectory: true)
        try? FileManager.default.removeItem(at: k); return k
    }()
    nonisolated private static func yeniYapi() throws -> URL {
        let k = yapiKoku.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: k, withIntermediateDirectories: true); return k
    }
    nonisolated private static func yapiSil(_ k: URL?) { if let k { try? FileManager.default.removeItem(at: k) } }
    /// Sonucu hâlâ kullanılan klasör; sıradaki derlemede silinir
    private var sonYapi: URL?

    private func gunlukYaz() -> URL? {
        let ad = isBilgisi.split(separator: "\n").first?.dropFirst(10).prefix { $0 != "(" }.filter { $0.isLetter || $0.isNumber || $0 == " " }.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "-") ?? ""
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("Zipa-gunluk-\(ad.isEmpty ? "uygulama" : ad).txt")
        var m = "Zipa \(Guncelleme.surum), iOS \(UIDevice.current.systemVersion)\n\(Date().formatted(date: .long, time: .shortened))\n\(isBilgisi)\n\n=== HATA ===\n\(gunluk)\n"
        if !aciklama.isEmpty { m += "\n=== NE YAPMALI ===\n\(aciklama.joined(separator: "\n"))\n" }
        if !tamGunluk.isEmpty { m += "\n=== XCODE GÜNLÜĞÜ ===\n\(tamGunluk)\n" }
        return (try? Data(m.utf8).write(to: u, options: .atomic)).map { u }
    }

    /// Yeni telefon eklendikten sonra aynı uygulamayı yeniden imzalar. Zipa kapanıp açıldıysa saklanan derlemeyi kullanır.
    func yenidenDerle(_ hesap: ImzaHesabi) -> Bool {
        guard suren != nil, durum != .calisiyor else { return false }
        imzaSec(hesap); return true
    }

    nonisolated static func kimlikGecerli(_ s: String) -> Bool {
        s.range(of: #"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$"#, options: .regularExpression) != nil
    }

    /// sor: derleme bitince imzayı sorar. Değilse verilen imzayla sonuna kadar gider.
    func basla(_ is_: Derlenecek, ad: String, kimlik: String, hesap: ImzaHesabi? = nil, sor: Bool = true) {
        guard durum != .calisiyor else { return }
        durum = .calisiyor
        tamGunluk = ""; sira += 1; suren = is_; surenAd = ad; surenKimlik = kimlik; imzadaTakildi = false; izlenemedi = false
        let benim = sira
        switch is_ {
        case .kod(_, let d): isBilgisi = "Uygulama: \(ad) (\(kimlik))\nTür: tek dosya, \(d.rawValue)\nDerlendiği yer: bu telefon"
        case .proje(let p): isBilgisi = "Uygulama: \(ad) (\(kimlik)), sürüm \(p.surum)\nTür: \(p.tur)\nDerlendiği yer: bu telefon"
        case .mac(let p, _): isBilgisi = "Uygulama: \(ad) (\(kimlik)), sürüm \(p.surum)\nTür: \(p.tur)\nDerlendiği yer: GitHub\(p.apk ? " (Android)" : "'daki Mac")"
        }
        isBilgisi += "\nİmza: \(is_.apk ? "APK anahtarı" : sor ? "henüz seçilmedi" : hesap == nil ? "imzasız" : "Ad Hoc")"
        ilerleme = 0.06; kurulacak = nil
        if Yetkiler.zipaninKimligi(kimlik) { gunluk = "\(kimlik) Zipa'nın kendi Bundle ID'si. Projeye başka bir Bundle ID ver."; yenidenImza = false; durum = .hata; return }
        Self.yapiSil(sonYapi); sonYapi = nil
        gunluk = "Derleniyor…"
        if case .mac(let p, let m) = is_ { macte(p, m, ad: ad, kimlik: kimlik, hesap: hesap, sor: sor); return }
        gorev = Task {
            let t0 = Date()
            var imza: ImzaPaketi?
            if let hesap {
                gunluk = "İmza hazırlanıyor…"; ilerleme = 0.2
                do { imza = try await AppleBaglantisi(hesap).imzaHazirla(kimlik: kimlik, ad: ad) } catch {
                    guard benim == sira else { return }
                    imzadaTakildi = true; gunluk = "İmza hazırlanamadı.\n\(error.localizedDescription)"; durum = .hata; return
                }
                guard benim == sira else { return }
                gunluk = "Derleniyor…"
            }
            ilerleme = 0.6
            let s = await Task.detached(priority: .userInitiated) { [imza] in Self.yap(is_, ad: ad, kimlik: kimlik, imza: imza) }.value
            var kalsin = false; defer { if !kalsin { Self.yapiSil(s.klasor) } }
            guard benim == sira else { return }
            let sure = Date().timeIntervalSince(t0).formatted(.number.precision(.fractionLength(1)))
            if sor, s.ipa != nil {
                gunluk = Self.soru; ilerleme = 0.88; durum = .imzaBekliyor
            } else if let ipa = s.ipa {
                let boy = ((try? FileManager.default.attributesOfItem(atPath: ipa.path)[.size]) as? Int) ?? 0
                gunluk = s.gunluk + "\(ipa.lastPathComponent) hazır\n\(sure) saniye, \(boy / 1024) KB, \(imza == nil ? "imzasız" : "Ad Hoc imzalı")"
                let yayin = Int(Date().timeIntervalSince1970)
                var kalici = ipa, surum = "1.0", simge: URL?
                if case .proje(let p) = is_ {
                    surum = p.surum; simge = p.simge
                    kalici = (try? sakla(ipa, p, ad: ad, kimlik: kimlik, surum: surum, yayin: yayin, imzali: imza != nil, yazi: gunluk)) ?? ipa
                }
                if kalici == ipa { kalsin = true; sonYapi = s.klasor }
                if imza != nil { kurulacak = KurulacakUygulama(ipa: kalici, ad: ad, kimlik: kimlik, surum: surum, yayin: yayin, simge: simge) }
                ilerleme = 1
                durum = .bitti(kalici)
            } else {
                gunluk = s.gunluk.isEmpty ? "Bilinmeyen hata" : s.gunluk
                durum = .hata
            }
        }
    }

    // MARK: Mac'te derleme
    /// Mac dakikalarca sürebildiği için proje ekranından çıkıp dönünce aynı iş görünmeye devam eder.
    private static var acik: [String: Derleyici] = [:]
    static func icin(_ p: Proje) -> Derleyici { if let d = acik[p.isNo] { return d }; let d = Derleyici(); acik[p.isNo] = d; d.geriYukle(p); return d }

    // MARK: son derlemeyi saklama
    struct Kayit: Codable, Identifiable { var dosya: String, ad: String, kimlik: String, surum: String, yayin: Int, imzali: Bool, yazi: String; var kod: Int?; var id: Int { yayin }; var tarih: Date { Date(timeIntervalSince1970: Double(yayin)) } }
    /// Seçili derleme bugünkü koddan değil, daha eskiden kalma
    @Published private(set) var eski = false
    nonisolated private static func yer(_ id: String) -> URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("derlemeler", isDirectory: true).appendingPathComponent(id, isDirectory: true) }
    /// Hazır IPA'yı kalıcı yere taşır; Zipa kapansa da kurulabilir ve yayınlanabilir. Son üç derleme durur.
    private func sakla(_ ipa: URL, _ p: Proje, ad: String, kimlik: String, surum: String, yayin: Int, imzali: Bool, yazi: String, kod: Int? = nil) throws -> URL {
        _ = Self.kayitlar(p.isNo) // eski düzeni yenisine geçirir
        var ust = Self.yer(p.isNo); let k = ust.appendingPathComponent(String(yayin), isDirectory: true), fm = FileManager.default
        try? fm.removeItem(at: k); try fm.createDirectory(at: k, withIntermediateDirectories: true)
        var r = URLResourceValues(); r.isExcludedFromBackup = true; try? ust.setResourceValues(r)
        let u = k.appendingPathComponent(ipa.lastPathComponent); try fm.moveItem(at: ipa, to: u)
        try JSONEncoder().encode(Kayit(dosya: ipa.lastPathComponent, ad: ad, kimlik: kimlik, surum: surum, yayin: yayin, imzali: imzali, yazi: yazi, kod: kod)).write(to: k.appendingPathComponent("kayit.json"))
        for a in ["secili|", "eskikod|"] { UserDefaults.standard.removeObject(forKey: a + p.isNo) }
        eski = false
        // Eskiler en çok iki tane ve toplam 1 GB
        var toplam = 0, kac = 0
        for x in Self.kayitlar(p.isNo) where x.yayin != yayin { toplam += Self.boy(p.isNo, x); kac += 1; if kac > 2 || toplam > 1 << 30 { Self.kayitSil(p.isNo, x) } }
        return u
    }
    static func dosya(_ id: String, _ r: Kayit) -> URL { yer(id).appendingPathComponent(String(r.yayin)).appendingPathComponent(r.dosya) }
    static func boy(_ id: String, _ r: Kayit) -> Int { ((try? FileManager.default.attributesOfItem(atPath: dosya(id, r).path)[.size]) as? Int) ?? 0 }
    static func kayitSil(_ id: String, _ r: Kayit) { try? FileManager.default.removeItem(at: yer(id).appendingPathComponent(String(r.yayin))) }
    /// Saklanan derlemeler, en yeni üstte
    static func kayitlar(_ id: String) -> [Kayit] {
        let fm = FileManager.default, k = yer(id), oku = { (u: URL) -> Kayit? in (try? Data(contentsOf: u.appendingPathComponent("kayit.json"))).flatMap { try? JSONDecoder().decode(Kayit.self, from: $0) } }
        // 0.1.40 ve öncesi tek derlemeyi doğrudan bu klasörde tutuyordu
        if let e = oku(k) {
            let y = k.appendingPathComponent(String(e.yayin), isDirectory: true); try? fm.createDirectory(at: y, withIntermediateDirectories: true)
            for a in [e.dosya, "kayit.json"] { try? fm.moveItem(at: k.appendingPathComponent(a), to: y.appendingPathComponent(a)) }
        }
        return ((try? fm.contentsOfDirectory(at: k, includingPropertiesForKeys: nil)) ?? []).compactMap(oku).filter { fm.fileExists(atPath: dosya(id, $0).path) }.sorted { $0.yayin > $1.yayin }
    }
    /// Ekranda duran derleme: seçilen, yoksa en yenisi. Kod yenilendiyse yeniden derlenene kadar hiçbiri.
    private static func secili(_ id: String) -> Kayit? {
        let s = UserDefaults.standard.string(forKey: "secili|" + id); if s == "yok" { return nil }
        let l = kayitlar(id); return l.first { String($0.yayin) == s } ?? l.first
    }
    static func sonSurum(_ id: String) -> String? { kayitlar(id).first?.surum }
    /// Saklanan bir derlemeye döner
    func don(_ p: Proje, _ r: Kayit) {
        guard durum != .calisiyor else { return }
        UserDefaults.standard.removeObject(forKey: "macimza|" + p.isNo); UserDefaults.standard.set(String(r.yayin), forKey: "secili|" + p.isNo)
        kurulacak = nil; suren = nil; durum = .bekliyor; geriYukle(p)
    }
    /// Projenin kodu yenilendi: önceki derlemeler yeni klasöre geçer, Mac'ten kalan yarım paket atılır
    static func tasi(_ eski: String, _ yeni: String) { for e in ["", Proje.apkEki] { tasiBir(eski + e, yeni + e) } }
    private static func tasiBir(_ eski: String, _ yeni: String) {
        _ = kayitlar(eski); let fm = FileManager.default
        try? fm.createDirectory(at: yer(yeni).deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fm.moveItem(at: yer(eski), to: yer(yeni))
        if !kayitlar(yeni).isEmpty { UserDefaults.standard.set("yok", forKey: "secili|" + yeni); UserDefaults.standard.set(true, forKey: "eskikod|" + yeni) }
        unutBir(eski)
    }
    private func geriYukle(_ p: Proje) {
        // Zipa kapanmadan önce derlenmiş ama imzası seçilmemiş
        if let m = MacDeposu.ortak.hesap, p.macGerekli, UserDefaults.standard.string(forKey: "macimza|" + p.isNo) != nil, Self.yenidenImzalanir(p) {
            imzaSor(.mac(p, m), ad: p.ad.trimmingCharacters(in: .whitespaces), kimlik: p.kimlik); return
        }
        eski = false
        guard let r = Self.secili(p.isNo) else { return }
        let u = Self.dosya(p.isNo, r)
        eski = UserDefaults.standard.bool(forKey: "eskikod|" + p.isNo) || r.yayin != Self.kayitlar(p.isNo).first?.yayin
        if eski { suren = nil } else if !p.macGerekli { suren = .proje(p) } else if let m = MacDeposu.ortak.hesap, Self.yenidenImzalanir(p) { suren = .mac(p, m) }
        surenAd = r.ad; surenKimlik = r.kimlik
        if r.imzali { kurulacak = KurulacakUygulama(ipa: u, ad: r.ad, kimlik: r.kimlik, surum: r.surum, yayin: r.yayin, simge: p.simge, kod: r.kod) }
        gunluk = r.yazi; ilerleme = 1; durum = .bitti(u)
    }
    static func unut(_ id: String) { for e in ["", Proje.apkEki] { unutBir(id + e) } }
    private static func unutBir(_ id: String) {
        if let d = acik[id], d.durum == .calisiyor { d.birak() }
        acik[id] = nil
        if let no = UserDefaults.standard.object(forKey: isAnahtari(id)) as? Int, let m = MacDeposu.ortak.hesap { Task { await MacBaglantisi(m).isiSil(no) } }
        for u in [yer(id), macKlasoru.appendingPathComponent(id)] { try? FileManager.default.removeItem(at: u) }
        for a in ["macimza|", "machazir|", "macisi|", "macad|", "macbas|", "secili|", "eskikod|"] { UserDefaults.standard.removeObject(forKey: a + id) }
    }
    private static func isAnahtari(_ id: String) -> String { "macisi|" + id }
    /// Projenin iPhone ya da Android derlemesi sürüyor mu?
    static func suruyor(_ id: String) -> Bool { ["", Proje.apkEki].contains { acik[id + $0]?.durum == .calisiyor || UserDefaults.standard.object(forKey: isAnahtari(id + $0)) != nil } }
    /// Zipa kapanıp açılınca GitHub'da süren ya da bu arada biten bütün derlemeleri izlemeye devam eder
    static func surdur(_ l: [Proje], _ m: MacHesabi) {
        for p in l { for h in p.hedefler {
            var q = p; if q.apk != (h == "apk") { q.apk = h == "apk" }
            guard bekleyen(q) != nil else { continue }
            let d = icin(q); guard d.durum != .calisiyor, d.durum != .hata || d.izlenemedi else { continue }
            d.yenidenImza = false; d.basla(.mac(q, m), ad: q.ad.trimmingCharacters(in: .whitespaces), kimlik: q.kimlik)
        } }
    }
    /// Zipa kapanmış olsa bile Mac'te süren iş
    static func bekleyen(_ p: Proje) -> Int? { UserDefaults.standard.object(forKey: isAnahtari(p.isNo)) as? Int }

    private func macte(_ p: Proje, _ m: MacHesabi, ad: String, kimlik: String, hesap: ImzaHesabi?, sor: Bool) {
        let benim = sira
        let anahtar = Self.isAnahtari(p.isNo), b = MacBaglantisi(m)
        // Süre, Zipa kapanıp açılsa da derlemenin başından sayılır
        let baslangic = "macbas|" + p.isNo; if Self.bekleyen(p) == nil || UserDefaults.standard.object(forKey: baslangic) == nil { UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: baslangic) }
        let t0 = Date(timeIntervalSince1970: UserDefaults.standard.double(forKey: baslangic))
        // Yeni telefon eklenince yalnızca imza yenilenir, Mac'e gidilmez
        let hazir = Self.macKlasoru.appendingPathComponent(p.isNo)
        // yarim: Mac'ten geldi, imzası henüz atılmadı
        let yarim = "macimza|" + p.isNo, secim = ad + "|" + kimlik, hazirAnahtari = "machazir|" + p.isNo
        let yalnizImza = yenidenImza; yenidenImza = false
        gunluk = "Proje hazırlanıyor…"
        gorev = Task {
            var imzada = false
            // Sonuç telefona yazılmadan GitHub'daki iş silinmez: Zipa tam o sırada kapanırsa yeniden alınır
            let isiBitir = { if let n = Self.bekleyen(p) { UserDefaults.standard.removeObject(forKey: anahtar); Task { await b.isiSil(n) } } }
            do {
                if !(yalnizImza && FileManager.default.fileExists(atPath: hazir.path)) {
                    var no = Self.bekleyen(p)
                    UserDefaults.standard.set(ad, forKey: "macad|" + p.isNo); Haberci.izinIste()
                    if no == nil {
                        // GitHub'dan alınan projenin kodu telefondan geçmez
                        var uzak: Data?
                        do { uzak = try await b.uzakPaket(p) } catch { try Task.checkCancellation(); if p.hafif { throw error } }
                        if uzak == nil, p.hafif { throw Sorun("Bu projenin kodu GitHub'dan alınamadı. Projeyi GitHub'dan yeniden al.") }
                        let zip: Data
                        if let uzak { zip = uzak } else { zip = try await Task.detached { try Self.ziple(p.klasor) }.value }
                        try Task.checkCancellation()
                        ilerleme = 0.12
                        let boy = zip.count > 5 << 20 ? "\(zip.count >> 20) MB" : "\(zip.count >> 10) KB", uzun = zip.count > 30 << 20
                        gunluk = uzak != nil ? "Kod doğrudan GitHub'dan alınacak…" : "Kilitlenip gönderiliyor (\(boy))…"
                        // Uzun yüklemede ekran kapanırsa iOS bağlantıyı keser
                        UIApplication.shared.isIdleTimerDisabled = uzun; defer { UIApplication.shared.isIdleTimerDisabled = false }
                        no = try await b.gonder(zip, apk: p.apk) { [weak self] o in
                            Task { @MainActor in
                                guard let self, benim == self.sira, self.durum == .calisiyor, self.ilerleme < 0.195 else { return }
                                self.ilerleme = max(self.ilerleme, 0.12 + 0.07 * o)
                                if uzun { self.gunluk = "Gönderiliyor (\(boy)), yüzde \(Int(o * 100))\nBitene kadar Zipa'yı açık tut." }
                            }
                        }
                        if benim != sira { await b.isiSil(no!); return }
                        UserDefaults.standard.set(no, forKey: anahtar)
                    }
                    let sonuc: Data
                    do {
                        sonuc = try await b.bekle(no!, apk: p.apk) { [weak self] m in
                            guard let self, benim == self.sira else { return }
                            let sn = Date().timeIntervalSince(t0)
                            if m.hasPrefix(MacBaglantisi.iniyor) { if self.durum == .calisiyor { self.gunluk = m; self.ilerleme = max(self.ilerleme, 0.77) }; return }
                            self.gunluk = m + " \(Int(sn) / 60) dk" + (m.contains("derliyor") && sn > 35 * 60 ? "\nNormalden uzun sürüyor, GitHub'ın makinesi takılmış olabilir. İstersen iptal edip yeniden derle." : "")
                            // Xcode ne kadar kaldığını söylemez; fermuar giderek yavaşlayarak ilerler
                            self.ilerleme = max(self.ilerleme, m.contains("derliyor") ? 0.25 + 0.5 * (1 - exp(-sn / 180)) : 0.2)
                        }
                    } catch {
                        if benim == sira, !(error is URLError), !(error is CancellationError), !(error is MacBaglantisi.IzinHatasi) { if UIApplication.shared.applicationState != .active { Haberci.haberVer(p.isNo, no!, oldu: false) }; isiBitir() }
                        throw error
                    }
                    try Task.checkCancellation()
                    gunluk = "Paket açılıyor…"; ilerleme = 0.8
                    let acilan = try await Task.detached { () throws -> URL in
                        let k = try Self.yeniYapi(), z = k.appendingPathComponent("sonuc.zip")
                        do {
                            try sonuc.write(to: z); defer { try? FileManager.default.removeItem(at: z) }
                            if let h = zipa_ac(z.path, k.path) { defer { zipa_birak(h) }; throw Sorun(String(cString: h)) }
                            return k
                        } catch { Self.yapiSil(k); throw error }
                    }.value
                    guard benim == sira else { Self.yapiSil(acilan); return }
                    try? FileManager.default.removeItem(at: hazir)
                    try FileManager.default.createDirectory(at: Self.macKlasoru, withIntermediateDirectories: true)
                    try FileManager.default.moveItem(at: acilan, to: hazir)
                    if UIApplication.shared.applicationState != .active { Haberci.haberVer(p.isNo, no!, oldu: true) }
                    if !p.apk { UserDefaults.standard.set(secim, forKey: yarim); UserDefaults.standard.set(secim, forKey: hazirAnahtari); isiBitir() }
                }
                try Task.checkCancellation()
                if p.apk {
                    let kod: (Int, String?, Int)
                    do { kod = try Self.apkOku(hazir, kimlik) } catch { isiBitir(); throw error }
                    try await apkBitir(p, hazir, kod, ad: ad, kimlik: kimlik, benim: benim); if benim == sira { isiBitir() }; return
                }
                if let h = ProjeBilgi.kimlikSorunu(hazir, beklenen: kimlik) {
                    for a in [yarim, hazirAnahtari] { UserDefaults.standard.removeObject(forKey: a) }
                    throw Sorun(h)
                }
                ilerleme = 0.88
                if sor { gunluk = Self.soru; durum = .imzaBekliyor; return }
                imzada = true
                let yayin = Int(Date().timeIntervalSince1970)
                let (cikan, notlar, surum, gercek) = try await imzala(hazir, ad: ad, hesap: hesap, yayin: yayin, yeniSurum: p.surum, adres: p.guncelleme ? "https://raw.githubusercontent.com/\(m.depo)/main/yayin/\(kimlik)/bilgi.json" : nil)
                defer { Self.yapiSil(cikan.deletingLastPathComponent()) } // sakla, IPA'yı kalıcı yerine taşır
                guard benim == sira else { return }
                UserDefaults.standard.removeObject(forKey: yarim)
                let boy = ((try? FileManager.default.attributesOfItem(atPath: cikan.path)[.size]) as? Int) ?? 0
                gunluk = "\(cikan.lastPathComponent) hazır\n\(boy / 1024) KB, \(hesap == nil ? "imzasız" : "Ad Hoc imzalı")" + notlar
                let ipa = try sakla(cikan, p, ad: ad, kimlik: gercek, surum: surum, yayin: yayin, imzali: hesap != nil, yazi: gunluk)
                if hesap != nil { kurulacak = KurulacakUygulama(ipa: ipa, ad: ad, kimlik: gercek, surum: surum, yayin: yayin, simge: p.simge) }
                ilerleme = 1
                durum = .bitti(ipa)
            } catch { guard benim == sira else { return }; imzadaTakildi = imzada; izlenemedi = error is URLError || error is MacBaglantisi.IzinHatasi; tamGunluk = (error as? DerlemeHatasi)?.gunluk ?? ""; gunluk = error.localizedDescription; durum = .hata }
        }
    }
    /// Gelen paketteki sürüm numarası, sürüm ve en düşük Android
    nonisolated private static func apkOku(_ hazir: URL, _ kimlik: String) throws -> (Int, String?, Int) {
        guard let v = try? Data(contentsOf: hazir.appendingPathComponent("apk.json")), let j = (try? JSONSerialization.jsonObject(with: v)) as? [String: Any], let kod = j["kod"] as? Int else { throw Sorun("Derlenen paket eksik geldi.") }
        guard j["kimlik"] as? String == kimlik else { throw Sorun("Derlenen uygulamanın kimliği \(j["kimlik"] as? String ?? "yok"), Zipa'da ise \(kimlik) yazıyor. Başka bir uygulamanın yerine geçmesin diye imzalanmadı.") }
        return (kod, j["surum"] as? String, j["enAz"] as? Int ?? 0)
    }
    /// Derlenen APK'yı bu telefondaki anahtarla imzalar. Soru sorulmaz: Android'de tek imza yolu vardır.
    private func apkBitir(_ p: Proje, _ hazir: URL, _ paket: (Int, String?, Int), ad: String, kimlik: String, benim: Int) async throws {
        defer { try? FileManager.default.removeItem(at: hazir) }
        let (kod, paketSurumu, enAz) = paket
        gunluk = "İmzalanıyor…"; ilerleme = 0.88
        let depo = ApkAnahtarDeposu.ortak, a = try await depo.al(), k = try Self.yeniYapi(); defer { Self.yapiSil(k) }
        let temiz = ad.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(), cikan = k.appendingPathComponent((temiz.isEmpty ? "Uygulama" : temiz) + ".apk")
        try await Task.detached(priority: .userInitiated) { try ApkImza.imzala(hazir.appendingPathComponent("uygulama.apk"), cikan, a) }.value
        guard benim == sira else { return }
        let yayin = Int(Date().timeIntervalSince1970), surum = paketSurumu ?? p.surum, boy = ((try? FileManager.default.attributesOfItem(atPath: cikan.path)[.size]) as? Int) ?? 0
        gunluk = "\(cikan.lastPathComponent) hazır\n\(boy > 10 << 20 ? "\(boy >> 20) MB" : "\(boy >> 10) KB"), \(ProjeBilgi.androidSurumu(max(24, enAz))) ve üstü" + (depo.yedekVar ? "" : "\n\nİmza anahtarının yedeğini al: Ayarlar, APK imzası.")
        let u = try sakla(cikan, p, ad: ad, kimlik: kimlik, surum: surum, yayin: yayin, imzali: true, yazi: gunluk, kod: kod)
        kurulacak = KurulacakUygulama(ipa: u, ad: ad, kimlik: kimlik, surum: surum, yayin: yayin, simge: p.simge, kod: kod)
        ilerleme = 1; durum = .bitti(u)
    }
    /// Mac'ten gelen paket duruyorsa, yeni eklenen telefonlar için yalnızca imza yenilenebilir
    static func yenidenImzalanir(_ p: Proje) -> Bool {
        UserDefaults.standard.string(forKey: "machazir|" + p.isNo) == p.ad.trimmingCharacters(in: .whitespaces) + "|" + p.kimlik && FileManager.default.fileExists(atPath: macKlasoru.appendingPathComponent(p.isNo).path)
    }
    func yenidenImzala(_ p: Proje, _ m: MacHesabi, hesap: ImzaHesabi) {
        guard durum != .calisiyor else { return }
        yenidenImza = true
        basla(.mac(p, m), ad: p.ad.trimmingCharacters(in: .whitespaces), kimlik: p.kimlik, hesap: hesap, sor: false)
    }
    nonisolated private static var macKlasoru: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("mac", isDirectory: true) }
    nonisolated static func ziple(_ k: URL) throws -> Data {
        var h: NSError?, s: Result<Data, Error> = .failure(Sorun("Proje sıkıştırılamadı."))
        NSFileCoordinator().coordinate(readingItemAt: k, options: .forUploading, error: &h) { u in s = Result { try Data(contentsOf: u, options: .mappedIfSafe) } }
        if let h { throw h }
        return try s.get()
    }

    /// Mac'ten gelen uygulamayı içten dışa imzalar: kütüphaneler, eklentiler, en son uygulamanın kendisi.
    private func imzala(_ klasor: URL, ad: String, hesap: ImzaHesabi?, yayin: Int, yeniSurum: String, adres: String?) async throws -> (URL, String, String, String) {
        let fm = FileManager.default, pl = klasor.appendingPathComponent("Payload")
        guard let app = try fm.contentsOfDirectory(at: pl, includingPropertiesForKeys: nil).first(where: { $0.pathExtension == "app" }) else { throw Sorun("Mac'ten gelen paket boş.") }
        func bilgi(_ u: URL) -> [String: Any] { (try? Data(contentsOf: u.appendingPathComponent("Info.plist"))).flatMap { (try? PropertyListSerialization.propertyList(from: $0, format: nil)) as? [String: Any] } ?? [:] }
        var ana = bilgi(app)
        guard !ana.isEmpty else { throw Sorun("Mac'ten gelen paket eksik.") }
        // Uygulama kendi yayın numarasını buradan bilir, yeni yayını bu adresten öğrenir
        ana["ZipaYayin"] = yayin; ana["ZipaAdres"] = adres
        if Proje.surumGecerli(yeniSurum) { ana["CFBundleShortVersionString"] = yeniSurum }
        func plistYaz(_ b: [String: Any], _ u: URL) throws { try PropertyListSerialization.data(fromPropertyList: b, format: .binary, options: 0).write(to: u.appendingPathComponent("Info.plist")) }
        try plistYaz(ana, app)
        let surum = ana["CFBundleShortVersionString"] as? String ?? "1.0", kimlik = ana["CFBundleIdentifier"] as? String ?? ""
        let izinler = (try? Data(contentsOf: klasor.appendingPathComponent("izinler.json"))).flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: [String: Any]] } ?? [:]
        var tarif: [[String: Any]] = [], paket: ImzaPaketi?, eksik: Set<String> = []
        if let hesap {
            var parcalar: [(yer: String, u: URL, ana: Bool)] = []
            for u in (fm.enumerator(at: app, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []) {
                let yer = u.standardizedFileURL.path.replacingOccurrences(of: app.standardizedFileURL.path + "/", with: "")
                if ["framework", "dylib", "appex"].contains(u.pathExtension) { parcalar.append((yer, u, u.pathExtension == "appex")) }
            }
            parcalar.sort { $0.yer.split(separator: "/").count > $1.yer.split(separator: "/").count }
            parcalar.append(("", app, true))
            for p in parcalar {
                var b = bilgi(p.u); let k = b["CFBundleIdentifier"] as? String ?? p.u.deletingPathExtension().lastPathComponent
                var t: [String: Any] = ["yer": p.yer, "kimlik": k, "ana": p.ana, "program": p.u.pathExtension == "dylib" ? "" : b["CFBundleExecutable"] as? String ?? p.u.deletingPathExtension().lastPathComponent]
                if p.ana {
                    gunluk = "İmza hazırlanıyor…\n\(k)"
                    let istenen = izinler[p.yer] ?? [:]
                    let i = try await AppleBaglantisi(hesap).imzaHazirla(kimlik: k, ad: p.yer.isEmpty ? ad : ad + " " + p.u.deletingPathExtension().lastPathComponent, gruplar: istenen["com.apple.security.application-groups"] as? [String] ?? [])
                    let y = Yetkiler.sec(istenen: istenen, profil: Yetkiler.profildeki(try Data(contentsOf: i.profil)), takim: i.takim)
                    // Widget sürümü uygulamanınkiyle aynı olmalı; takım öneki isteyen değerler ancak burada bilinir
                    b["CFBundleShortVersionString"] = surum
                    for (a, v) in b { if let s = v as? String, s.contains("$(AppIdentifierPrefix)") { b[a] = s.replacingOccurrences(of: "$(AppIdentifierPrefix)", with: i.takim + ".") } }
                    try plistYaz(b, p.u)
                    t["yetkiler"] = y.olan; t["profil"] = i.profil.path; eksik.formUnion(y.eksik); paket = i
                }
                tarif.append(t)
            }
        }
        let temiz = ad.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(), cikti = try Self.yeniYapi(), ipa = cikti.appendingPathComponent((temiz.isEmpty ? "Uygulama" : temiz) + ".ipa")
        var bitti = false; defer { if !bitti { Self.yapiSil(cikti) } }
        let metin = String(decoding: try JSONSerialization.data(withJSONObject: tarif), as: UTF8.self)
        try Task.checkCancellation()
        gunluk = "Paketleniyor…"
        let hata = await Task.detached(priority: .userInitiated) { [paket] in Self.imzaIle(paket, kimlik: kimlik) { z in zipa_hazir_paketle(app.path, metin, z, ipa.path) } }.value
        if let hata { throw Sorun(hata) }
        bitti = true
        let n = eksik.isEmpty ? "" : "\n\nApple hesabında açık olmadığı için eklenmeyen izin: " + eksik.map { $0.replacingOccurrences(of: "com.apple.security.application-groups", with: "App Groups").replacingOccurrences(of: "com.apple.developer.", with: "") }.sorted().joined(separator: ", ")
        return (ipa, n, surum, kimlik)
    }

    nonisolated private static func yap(_ is_: Derlenecek, ad: String, kimlik: String, imza: ImzaPaketi?) -> (ipa: URL?, gunluk: String, klasor: URL?) {
        let fm = FileManager.default; var klasor: URL?
        guard let sdk = Bundle.main.url(forResource: "MiniSDK", withExtension: nil) else { return (nil, "MiniSDK uygulamanın içinde bulunamadı.", nil) }
        do {
            let k = try yeniYapi(); klasor = k
            let program = k.appendingPathComponent("Uygulama"), plist = k.appendingPathComponent("Info.plist")
            var kaynaklar: [String], basliklar: [String] = [], modul = "Uygulama", kopru = "", enDusuk = "16.0", surum = "5", silinecek = k.path + "/"
            var bilgi: [String: Any], dosyalar: [String: String] = [:]
            switch is_ {
            case .mac: return (nil, "", k)
            case .kod(let kod, let dil):
                let kaynak = k.appendingPathComponent("main." + dil.uzanti)
                try kod.write(to: kaynak, atomically: true, encoding: .utf8)
                kaynaklar = [kaynak.path]
                bilgi = ProjeBilgi.temel(ad: ad, kimlik: kimlik); bilgi["UISupportedInterfaceOrientations"] = ["UIInterfaceOrientationPortrait"]
            case .proje(let p):
                if let y = ProjeBilgi.disariTasan(p.bilgi) { throw Sorun("Proje, zip'in dışındaki bir dosyayı gösteriyor, derlenmedi: \(y)") }
                let yol = { (y: String) in p.kok.appendingPathComponent(y).standardizedFileURL.path }
                kaynaklar = p.kaynaklar.map(yol); basliklar = p.basliklar.map(yol); kopru = p.kopru.map(yol) ?? ""
                modul = p.modul; enDusuk = p.enDusuk; surum = p.swift; silinecek = p.kok.path + "/"
                var pb = p.bilgi; pb["surum"] = p.surum; bilgi = ProjeBilgi.olustur(pb, kok: p.kok, ad: ad, kimlik: kimlik); dosyalar = p.dosyalar.mapValues(yol)
                if let s = p.simge { dosyalar.merge(Simge.uret(s, klasor: k, plist: &bilgi)) { $1 } }
            }

            var c: UnsafeMutablePointer<CChar>?
            let tamam = kaynaklar.joined(separator: "\n").withCString { a in basliklar.joined(separator: "\n").withCString { b in modul.withCString { m in kopru.withCString { o in enDusuk.withCString { e in surum.withCString { s in
                var z = ZipaIs(kaynaklar: a, basliklar: b, modul: m, kopru: o, enDusuk: e, swiftSurumu: s)
                return zipa_derle(&z, k.path, program.path, sdk.path, &c)
            } } } } } }
            var yazi = c.map { String(cString: $0) } ?? ""
            zipa_birak(c)
            for y in [silinecek, k.path + "/"] { yazi = yazi.replacingOccurrences(of: "/private" + y, with: "").replacingOccurrences(of: y, with: "") }
            guard tamam else { return (nil, yazi, k) }

            try PropertyListSerialization.data(fromPropertyList: bilgi, format: .xml, options: 0).write(to: plist)
            let temiz = ad.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined()
            let ipa = k.appendingPathComponent((temiz.isEmpty ? "Uygulama" : temiz) + ".ipa")
            if let h = paketle(program: program.path, plist: plist.path, dosyalar: dosyalar, ipa: ipa.path, kimlik: kimlik, imza: imza) { return (nil, yazi + h, k) }
            return (ipa, yazi, k)
        } catch { return (nil, error.localizedDescription, klasor) }
    }

    nonisolated private static func paketle(program: String, plist: String, dosyalar: [String: String], ipa: String, kimlik: String, imza: ImzaPaketi?) -> String? {
        let liste = dosyalar.map { $0.key + "\t" + $0.value }.joined(separator: "\n")
        return imzaIle(imza, kimlik: kimlik) { z in zipa_paketle(program, plist, liste, z, ipa) }
    }

    /// İmza bilgisini C yapısına çevirip işi çalıştırır. Dönen metin hatadır.
    nonisolated private static func imzaIle(_ imza: ImzaPaketi?, kimlik: String, _ is_: (UnsafePointer<ZipaImza>?) -> UnsafeMutablePointer<CChar>?) -> String? {
        var h: UnsafeMutablePointer<CChar>?
        if let i = imza {
            guard let ara = Bundle.main.path(forResource: "AppleWWDRCAG3", ofType: "cer"), let kok = Bundle.main.path(forResource: "AppleRootCA", ofType: "cer") else { return "Apple sertifikaları bulunamadı." }
            i.anahtar.withUnsafeBytes { a in
                kimlik.withCString { k in i.takim.withCString { t in i.profil.path.withCString { p in i.sertifika.path.withCString { s in ara.withCString { ar in kok.withCString { ko in
                    var z = ZipaImza(kimlik: k, takim: t, profil: p, sertifika: s, araSertifika: ar, kokSertifika: ko, anahtar: a.bindMemory(to: UInt8.self).baseAddress)
                    h = is_(&z)
                } } } } } }
            }
        } else { h = is_(nil) }
        defer { zipa_birak(h) }
        return h.map { String(cString: $0) }
    }
}
