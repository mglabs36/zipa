import SwiftUI

/// GitHub'da depo açma, adını değiştirme ve silme. Hepsi ekranda ayrıca onaylanır.
extension MacBaglantisi {
    static let anahtarSayfasi = URL(string: "https://github.com/settings/personal-access-tokens")!
    private static let zipa = "mglabs36/zipa"
    var sahip: String { String(h.depo.split(separator: "/").first ?? "") }

    /// Zipa'nın kendi çalıştığı depolar buradan değiştirilemez ve silinemez
    func korumali(_ d: String) -> Bool { [h.depo.lowercased(), Self.zipa].contains(d.lowercased()) }
    private func denetle(_ d: String) throws {
        if korumali(d) { throw Sorun("Zipa bu depoyla çalışıyor. Buradan değiştirilemez ve silinemez.") }
        guard d.lowercased().hasPrefix(sahip.lowercased() + "/"), d.split(separator: "/").count == 2 else { throw Sorun("Yalnızca kendi depoların değiştirilebilir.") }
    }
    private func yonet(_ yontem: String, _ adres: String, _ g: [String: Any], _ d: String?) async throws -> [String: Any] {
        do { return try await yaz(yontem, "https://api.github.com" + adres, g) }
        catch let e as IzinHatasi where !e.reddedildi { throw e }
        catch is IzinHatasi { throw YonetimIzni() }
        catch let e as YokHatasi { if d == nil { throw YonetimIzni() }; throw Sorun("\(d ?? e.depo) GitHub'da bulunamadı ya da Zipa anahtarında bu depo seçili değil.") }
        catch let e as GeciciHata where e.kod == 422 { throw Sorun("GitHub bu adı kabul etmedi. Bu adda bir depon zaten olabilir.") }
    }
    struct YonetimIzni: LocalizedError { var errorDescription: String? { "GitHub anahtarının buna izni yok. Anahtarda **All repositories** seçili ve **Administration: Read and write** izni açık olmalı." } }

    func depoAc(_ ad: String, aciklama: String, gizli: Bool) async throws -> GitHubDeposu {
        guard DepoAdi.gecerli(ad) else { throw Sorun("Depo adı geçersiz.") }
        guard let d = Self.depoOku(try await yonet("POST", "/user/repos", ["name": ad, "description": aciklama, "private": gizli], nil)) else { throw Sorun("GitHub'dan beklenmeyen yanıt geldi.") }
        return d
    }
    func depoDuzenle(_ d: GitHubDeposu, ad: String, aciklama: String) async throws -> GitHubDeposu {
        try denetle(d.id); guard DepoAdi.gecerli(ad) else { throw Sorun("Depo adı geçersiz.") }
        var g: [String: Any] = ["description": aciklama]; if ad != d.ad { g["name"] = ad }
        guard let y = Self.depoOku(try await yonet("PATCH", "/repos/" + d.id, g, d.id)) else { throw Sorun("GitHub'dan beklenmeyen yanıt geldi.") }
        return y
    }
    /// yazilan: kullanıcının elle yazdığı ad. Deponun adıyla aynı değilse istek hiç gitmez.
    func depoSil(_ d: GitHubDeposu, yazilan: String) async throws {
        try denetle(d.id); guard yazilan == d.ad else { throw Sorun("Yazdığın ad deponun adıyla aynı değil.") }
        _ = try await yonet("DELETE", "/repos/" + d.id, [:], d.id)
    }
}

enum DepoAdi {
    static func gecerli(_ s: String) -> Bool { s.range(of: #"^[A-Za-z0-9._-]{1,100}$"#, options: .regularExpression) != nil && s != "." && s != ".." && !s.lowercased().hasSuffix(".git") }
    /// "Yılan Oyunu" → "Yilan-Oyunu"
    static func oner(_ s: String) -> String {
        let d = s.replacingOccurrences(of: "ı", with: "i").folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US"))
        let t = d.replacingOccurrences(of: "[^A-Za-z0-9._-]+", with: "-", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: "-."))
        return String(t.prefix(60))
    }
}

extension ProjeDeposu {
    func bagli(_ d: String) -> [Proje] { projeler.filter { $0.depo?.depo.lowercased() == d.lowercased() } }
    /// Derlenen projenin deposu o sırada değişmemeli
    func mesgul(_ d: String) -> Proje? { bagli(d).first { Derleyici.suruyor($0.id) } }
    func depoAdiDegisti(_ eski: String, _ yeni: String) {
        for var p in bagli(eski) { guard var k = p.bilgi["kaynakDepo"] as? [String: String] else { continue }; k["depo"] = yeni; p.bilgi["kaynakDepo"] = k; kaydet(p) }
    }
    /// Silinen deponun telefondaki projesi durur, başka depoya yüklenebilir. Kodu telefonda olmayan büyük projede bağ kalır.
    func depoSilindi(_ d: String) {
        for var p in bagli(d) where !p.hafif { p.bilgi["kaynakDepo"] = nil; p.silinenler = []; p.yerelDegisti = true; kaydet(p) }
    }
}

private struct HataBolumu: View {
    let hata: String
    var body: some View {
        if !hata.isEmpty { Section {
            Text(.init(hata)).foregroundStyle(.red)
            if hata.contains("Administration") { Link(destination: MacBaglantisi.anahtarSayfasi) { Label("Anahtarı GitHub'da düzenle", systemImage: "arrow.up.right.square") } }
        } }
    }
}

struct DepolarEkrani: View {
    @ObservedObject var projeler: ProjeDeposu
    let hesap: MacHesabi
    @Environment(\.dismiss) private var kapat
    @State private var depolar: [GitHubDeposu]?
    @State private var hata = ""
    @State private var ara = ""
    @State private var yeni = false
    @State private var secilen: GitHubDeposu?
    private var b: MacBaglantisi { MacBaglantisi(hesap) }

    var body: some View {
        NavigationStack {
            List {
                HataBolumu(hata: hata)
                if let depolar {
                    Section {
                        ForEach(depolar.filter { ara.isEmpty || $0.ad.localizedCaseInsensitiveContains(ara) }) { d in
                            if b.korumali(d.id) { LabeledContent { Text("Korumalı") } label: { satir(d) } }
                            else { Button { secilen = d } label: { HStack { satir(d); Spacer(); Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary) } }.foregroundStyle(Color.primary) }
                        }
                    } footer: { Text("Gizli depon burada yoksa GitHub'da Zipa anahtarına onu da ekle.") }
                    Section { Link(destination: MacBaglantisi.anahtarSayfasi) { Label("Anahtarı GitHub'da düzenle", systemImage: "arrow.up.right.square") } } footer: { Text("Depo açmak, düzenlemek ve silmek için anahtarda **All repositories** seçili ve **Administration: Read and write** izni açık olmalı.") }
                } else if hata.isEmpty { HStack(spacing: 10) { ProgressView(); Text("Depolar alınıyor…").foregroundStyle(.secondary) } }
            }
            .searchable(text: $ara, prompt: "Depo ara")
            .navigationTitle("Depolarım").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Kapat") { kapat() } }
                ToolbarItem(placement: .primaryAction) { Button { yeni = true } label: { Label("Yeni depo", systemImage: "plus") } }
            }
            .sheet(isPresented: $yeni) { YeniDepoEkrani(hesap: hesap) { d in depolar = [d] + (depolar ?? []) } }
            .sheet(item: $secilen) { d in
                DepoEkrani(projeler: projeler, hesap: hesap, depo: d) { y in
                    if let y { depolar = depolar?.map { $0.id == d.id ? y : $0 } } else { depolar?.removeAll { $0.id == d.id } }
                }
            }
            // Pencere kapanınca liste yeniden sorulmaz: GitHub'ın listesi birkaç saniye geriden gelebiliyor
            .task {
                guard depolar == nil else { return }
                do { let s = b.sahip.lowercased() + "/"; depolar = try await b.depolar().filter { $0.id.lowercased().hasPrefix(s) } } catch { hata = error.localizedDescription }
            }
        }
    }
    private func satir(_ d: GitHubDeposu) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) { Text(d.ad); if d.gizli { Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary).accessibilityLabel("Gizli") } }
            if !d.aciklama.isEmpty { Text(d.aciklama).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
        }
    }
}

struct YeniDepoEkrani: View {
    let hesap: MacHesabi
    var oneri = ""
    let acildi: (GitHubDeposu) -> Void
    @Environment(\.dismiss) private var kapat
    @State private var ad = ""
    @State private var aciklama = ""
    @State private var gizli = true
    @State private var sor = false
    @State private var calisiyor = false
    @State private var hata = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Depo adı", text: $ad).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Açıklama (isteğe bağlı)", text: $aciklama)
                } footer: { if !ad.isEmpty, !DepoAdi.gecerli(ad) { Text("Yalnızca İngilizce harf, rakam, nokta, tire ve alt çizgi kullanılabilir. Boşluk olmaz.").foregroundStyle(.orange) } }
                Section { Toggle("Gizli depo", isOn: $gizli) } footer: {
                    if gizli { Text("Kodunu yalnızca sen görürsün.") } else { Label("Bu depoya yüklediğin kodu herkes görebilir.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                }
                HataBolumu(hata: hata)
            }
            .disabled(calisiyor)
            .navigationTitle("Yeni depo").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { kapat() }.disabled(calisiyor) }
                ToolbarItem(placement: .confirmationAction) { if calisiyor { ProgressView() } else { Button("Aç") { sor = true }.disabled(!DepoAdi.gecerli(ad)) } }
            }
            .alert("“\(ad)” açılsın mı?", isPresented: $sor) { Button("Vazgeç", role: .cancel) {}; Button("Depoyu aç", action: ac) } message: { Text(gizli ? "Gizli depo olarak açılacak." : "Herkese açık olacak. Yüklediğin kodu herkes görebilir.") }
            .onAppear { if ad.isEmpty { ad = DepoAdi.oner(oneri) } }
        }
        .interactiveDismissDisabled(calisiyor)
    }
    private func ac() {
        calisiyor = true; hata = ""
        Task { defer { calisiyor = false }; do { let d = try await MacBaglantisi(hesap).depoAc(ad, aciklama: aciklama.trimmingCharacters(in: .whitespacesAndNewlines), gizli: gizli); acildi(d); kapat() } catch { hata = error.localizedDescription } }
    }
}

/// Bir deponun adı, açıklaması ve silinmesi
private struct DepoEkrani: View {
    @ObservedObject var projeler: ProjeDeposu
    let hesap: MacHesabi, depo: GitHubDeposu
    /// nil: depo silindi
    let bitti: (GitHubDeposu?) -> Void
    @Environment(\.dismiss) private var kapat
    @State private var ad: String
    @State private var aciklama: String
    @State private var kaydetSor = false
    @State private var calisiyor = false
    @State private var hata = ""

    init(projeler: ProjeDeposu, hesap: MacHesabi, depo: GitHubDeposu, bitti: @escaping (GitHubDeposu?) -> Void) {
        self.projeler = projeler; self.hesap = hesap; self.depo = depo; self.bitti = bitti
        _ad = State(initialValue: depo.ad); _aciklama = State(initialValue: depo.aciklama)
    }
    private var degisti: Bool { ad != depo.ad || aciklama != depo.aciklama }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Depo adı", text: $ad).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField("Açıklama", text: $aciklama)
                } header: { Text(depo.gizli ? "Gizli depo" : "Herkese açık depo") } footer: { if !DepoAdi.gecerli(ad) { Text("Yalnızca İngilizce harf, rakam, nokta, tire ve alt çizgi kullanılabilir. Boşluk olmaz.").foregroundStyle(.orange) } }
                HataBolumu(hata: hata)
                if let u = URL(string: "https://github.com/\(depo.id)") { Section { Link(destination: u) { Label("GitHub'da aç", systemImage: "arrow.up.right.square") } } }
                Section { NavigationLink { DepoSilEkrani(projeler: projeler, hesap: hesap, depo: depo) { bitti(nil); kapat() } } label: { Label("Depoyu sil", systemImage: "trash").foregroundStyle(.red) } }
            }
            .disabled(calisiyor)
            .navigationTitle(depo.ad).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Kapat") { kapat() }.disabled(calisiyor) }
                ToolbarItem(placement: .confirmationAction) { if calisiyor { ProgressView() } else { Button("Kaydet") { kaydetSor = true }.disabled(!degisti || !DepoAdi.gecerli(ad)) } }
            }
            .alert(ad == depo.ad ? "Açıklama değişsin mi?" : "“\(depo.ad)” adı “\(ad)” olsun mu?", isPresented: $kaydetSor) { Button("Vazgeç", role: .cancel) {}; Button("Değiştir", action: kaydet) } message: {
                Text(ad == depo.ad ? "Yalnızca “\(depo.ad)” deposunun açıklaması değişecek." : "Deponun adresi de değişir. Kurulu bir uygulaman güncellemeyi bu depodan alıyorsa artık bulamayabilir.")
            }
        }
        .interactiveDismissDisabled(calisiyor || degisti)
    }
    private func kaydet() {
        if let p = projeler.mesgul(depo.id) { hata = "\(p.ad) şu an derleniyor. Bitmesini bekle, sonra yeniden dene."; return }
        calisiyor = true; hata = ""
        Task {
            defer { calisiyor = false }
            do { let y = try await MacBaglantisi(hesap).depoDuzenle(depo, ad: ad, aciklama: aciklama.trimmingCharacters(in: .whitespacesAndNewlines)); if y.id != depo.id { projeler.depoAdiDegisti(depo.id, y.id) }; bitti(y); kapat() }
            catch { hata = error.localizedDescription }
        }
    }
}

private struct DepoSilEkrani: View {
    @ObservedObject var projeler: ProjeDeposu
    let hesap: MacHesabi, depo: GitHubDeposu
    let silindi: () -> Void
    @State private var yazilan = ""
    @State private var sor = false
    @State private var calisiyor = false
    @State private var hata = ""
    var body: some View {
        Form {
            Section {
                Label("“\(depo.ad)” içindeki bütün kod, geçmiş ve yayınlar GitHub'dan silinir.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                ForEach(projeler.bagli(depo.id)) { p in
                    Text(p.hafif ? "\(p.ad): kodunun tamamı telefonda değil. Depo silinirse bu proje bir daha derlenemez." : "\(p.ad): telefondaki projen silinmez, istersen başka bir depoya yüklersin.").foregroundStyle(p.hafif ? Color.red : .secondary)
                }
            }
            Section { TextField(depo.ad, text: $yazilan).textInputAutocapitalization(.never).autocorrectionDisabled() } header: { Text("Silmek için deponun adını yaz") }
            HataBolumu(hata: hata)
            Section { Button(role: .destructive) { sor = true } label: { HStack { Text("Depoyu sil"); if calisiyor { Spacer(); ProgressView() } } }.disabled(calisiyor || yazilan != depo.ad) }
        }
        .navigationTitle("Depoyu sil").navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(calisiyor)
        .interactiveDismissDisabled(calisiyor)
        .alert("“\(depo.ad)” silinsin mi?", isPresented: $sor) { Button("Vazgeç", role: .cancel) {}; Button("Evet, sil", role: .destructive, action: sil) } message: { Text("Bu son onay. Zipa bu işlemi geri alamaz.") }
    }
    private func sil() {
        if let p = projeler.mesgul(depo.id) { hata = "\(p.ad) şu an derleniyor. Bitmesini bekle ya da iptal et, sonra yeniden dene."; return }
        calisiyor = true; hata = ""
        Task { defer { calisiyor = false }; do { try await MacBaglantisi(hesap).depoSil(depo, yazilan: yazilan); projeler.depoSilindi(depo.id); silindi() } catch { hata = error.localizedDescription } }
    }
}
