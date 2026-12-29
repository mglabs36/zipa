import CoreImage.CIFilterBuiltins
import SwiftUI

/// Yerel sunucuyu ekranlara bağlar.
@MainActor
final class Kurulum: ObservableObject {
    @Published var gelenler: [GelenTelefon] = []
    @Published var hata = ""
    @Published private(set) var adres = ""
    @Published private(set) var olaylar: [String] = []
    private let sunucu = YerelSunucu()
    private var gorev = UIBackgroundTaskIdentifier.invalid

    init() {
        sunucu.telefonGeldi = { t in Task { @MainActor [weak self] in if let self, !self.gelenler.contains(where: { $0.udid == t.udid }) { self.gelenler.append(t) } } }
        sunucu.olay = { o in Task { @MainActor [weak self] in if let self, self.olaylar.last != o { self.olaylar = self.olaylar.suffix(11) + [o] } } }
        sunucu.hataOldu = { h in Task { @MainActor [weak self] in self?.hata = h } }
    }
    func ayarla(_ u: KurulacakUygulama?) { sunucu.uygulama = u }
    @discardableResult func baslat(ag: Bool) async -> Bool {
        do { try await sunucu.baslat(ag: ag); hata = ""; adres = ag ? sunucu.httpKok : ""; return true } catch { hata = error.localizedDescription; adres = ""; return false }
    }
    func durdur() { sunucu.durdur(); adres = "" }

    /// iOS, Zipa arka plana geçtikten sonra da dosyayı indirebilsin diye kısa süre ister.
    private func sureIste() {
        guard gorev == .invalid else { return }
        gorev = UIApplication.shared.beginBackgroundTask { [weak self] in Task { @MainActor in self?.sureBitti() } }
    }
    private func sureBitti() { if gorev != .invalid { UIApplication.shared.endBackgroundTask(gorev); gorev = .invalid } }
    private func ac(_ u: URL?) { guard let u else { return }; sureBitti(); sureIste(); UIApplication.shared.open(u) }

    func sertifikaIndir() async { if await baslat(ag: false) { ac(URL(string: sunucu.httpKok + "/zipa.mobileconfig")) } }
    func telefonaKur(http: Bool = false) async {
        olaylar = []; hata = ""
        guard let u = sunucu.uygulama, await baslat(ag: false) else { return }
        olaylar.append("Sunucu çalışıyor")
        var bilgi = YerelSunucu.disBilgi(u.kimlik, http: http)
        if let m = MacDeposu.ortak.hesap {
            do { bilgi = try await MacBaglantisi(m).kurulumBilgisi(kimlik: u.kimlik, ad: u.ad, surum: u.surum, http: http) } catch { hata = error.localizedDescription; return }
        }
        var i = URLRequest(url: bilgi); i.cachePolicy = .reloadIgnoringLocalCacheData; i.timeoutInterval = 15
        do {
            var kod = 0
            for n in 0..<5 where kod != 200 { // yeni yazılan dosya birkaç saniye geç görünebilir
                if n > 0 { try await Task.sleep(nanoseconds: 2_000_000_000) }
                kod = (try await URLSession.shared.data(for: i).1 as? HTTPURLResponse)?.statusCode ?? 0
            }
            guard kod == 200 else { hata = "\(u.kimlik) için kurulum bilgisi henüz hazırlanmamış. Ayarlar'dan GitHub'da derlemeyi ayarlarsan bu dosya kendiliğinden hazırlanır."; return }
        } catch { hata = "Kurulum bilgisi alınamadı: \(error.localizedDescription)"; return }
        olaylar.append("Kurulum bilgisi hazır (\(http ? "HTTP" : "HTTPS"))")
        ac(URL(string: YerelSunucu.itms(bilgi.absoluteString)))
        olaylar.append("iOS'a kurulum isteği gönderildi")
    }
}

/// Bu telefona kurma: sertifika yalnızca ilk seferde istenir.
struct TelefonaKurEkrani: View {
    @ObservedObject var kurulum: Kurulum
    let ad: String
    @Environment(\.dismiss) private var kapat
    @Environment(\.scenePhase) private var evre
    @State private var guven: Bool?
    @State private var neden = ""
    @State private var basladi = false

    var body: some View {
        NavigationStack {
            Form {
                switch guven {
                case nil: HStack { ProgressView(); Text("Denetleniyor…").foregroundStyle(.secondary) }
                case true?:
                    Section {
                        Button { Task { await kurulum.telefonaKur() }; basladi = true } label: { Label("\(ad) uygulamasını kur", systemImage: "arrow.down.app.fill") }
                        if basladi { Button("Olmadıysa diğer yoldan dene") { Task { await kurulum.telefonaKur(http: true) } } }
                    } footer: { Text(basladi ? "Yükle'ye bastıktan sonra ana ekrana dön, kurulum orada biter. Zipa'yı kapatma." : "iOS onay isteyecek.") }
                case false?:
                    Section {
                        Button { Task { await kurulum.sertifikaIndir() } } label: { Label("Sertifikayı indir", systemImage: "square.and.arrow.down") }
                    } header: { Text("1. İndir") } footer: { Text("Safari açılır, izin ver.") }
                    Section { Text("Ayarlar'ı aç, en üstteki **Profil İndirildi**'ye gir ve **Yükle**'ye bas.") } header: { Text("2. Yükle") }
                    Section { Text("Ayarlar › Genel › Hakkında › **Sertifika Güven Ayarları**'nda **Zipa Kurulum**'u aç.") } header: { Text("3. Güven") } footer: {
                        Text("Bu adımlar yalnızca ilk seferde gerekir. Sertifika bu telefonda üretildi ve yalnızca ev ağı adreslerinde geçerli, internetteki siteler için kullanılamaz. Bitince Zipa'ya dön.")
                    }
                    Section {
                        Button("Yeniden denetle") { Task { await denetle() } }
                        Button("Yine de kurmayı dene") { Task { await kurulum.telefonaKur() } }
                    } header: { Text("iOS'un yanıtı") } footer: { Text(neden) }
                }
                if !kurulum.hata.isEmpty { Text(kurulum.hata).foregroundStyle(.red) }
                if !kurulum.olaylar.isEmpty {
                    Section("Kurulum kaydı") { ForEach(Array(kurulum.olaylar.enumerated()), id: \.offset) { Text($0.element).font(.footnote.monospaced()) } }
                }
            }
            .navigationTitle("Telefona kur")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { AltDugme("Kapat") { kapat() } }
            .task(id: evre) { if evre == .active { await denetle() } }
        }
    }
    private func denetle() async {
        let h = await Task.detached { SunucuKimligi.guvenHatasi() }.value
        neden = h ?? ""; guven = h == nil
    }
}

struct AltDugme: View {
    let ad: String, is_: () -> Void
    init(_ ad: String, _ i: @escaping () -> Void) { self.ad = ad; is_ = i }
    var body: some View { Button(action: is_) { Text(ad).frame(maxWidth: .infinity) }.buttonStyle(.bordered).controlSize(.large).padding() }
}

/// Aynı Wi-Fi'daki arkadaşın telefonu: karekodla UDID alınır, eklenir ve uygulama kurulur.
struct ArkadasEkrani: View {
    @ObservedObject var kurulum: Kurulum
    @ObservedObject var derleyici: Derleyici
    let hesap: ImzaHesabi
    @Environment(\.dismiss) private var kapat
    @Environment(\.scenePhase) private var evre
    @State private var eklenen: Set<String> = []
    @State private var eklenecek: GelenTelefon?
    @State private var mesaj = ""
    @State private var hata = false
    @State private var calisiyor = false

    var body: some View {
        NavigationStack {
            Form {
                if !kurulum.adres.isEmpty {
                    Section {
                        if let k = Self.karekod(kurulum.adres) {
                            Image(uiImage: k).interpolation(.none).resizable().scaledToFit().frame(maxWidth: 230).padding(10).background(.white, in: RoundedRectangle(cornerRadius: 12)).frame(maxWidth: .infinity)
                                .accessibilityLabel("Arkadaşının okutacağı karekod")
                        }
                    } footer: { Text("Arkadaşın aynı Wi-Fi'a bağlanıp bunu iPhone kamerasıyla okutsun, açılan sayfadaki adımları yapsın. Bu ekranı açık tut.") }
                }
                if !kurulum.hata.isEmpty { Section { Text(kurulum.hata).foregroundStyle(.red); Button("Yeniden dene") { Task { await kurulum.baslat(ag: true) } } } }
                Section("Gelen telefonlar") {
                    if kurulum.gelenler.isEmpty { Text("Henüz telefon gelmedi.").foregroundStyle(.secondary) }
                    ForEach(kurulum.gelenler) { t in
                        HStack {
                            VStack(alignment: .leading) { Text(t.ad.isEmpty ? t.model : t.ad); Text(t.udid).font(.caption2.monospaced()).foregroundStyle(.secondary) }
                            Spacer()
                            if eklenen.contains(t.udid) { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("Eklendi") }
                            else { Button("Ekle") { eklenecek = t }.buttonStyle(.borderedProminent).disabled(calisiyor) }
                        }
                    }
                    if !mesaj.isEmpty { Text(mesaj).font(.footnote).foregroundStyle(hata ? Color.red : .secondary) }
                }
            }
            .navigationTitle("Arkadaşına kur")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { AltDugme("Kapat") { kapat() } }
            .telefonEkleOnayi($eklenecek) { t, ad in ekle(t, ad) }
            .task(id: evre) { if evre == .active { await kurulum.baslat(ag: true) } }
            .onChange(of: derleyici.durum) { d in
                if case .bitti = d { calisiyor = false; mesaj = derleyici.kurulacak == nil ? "" : "Hazır. Arkadaşın şimdi sayfadaki Uygulamayı yükle düğmesine basabilir."; kurulum.ayarla(derleyici.kurulacak) }
                if d == .hata { calisiyor = false; hata = true; mesaj = derleyici.gunluk }
            }
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; kurulum.durdur() }
        }
        .interactiveDismissDisabled()
    }

    private func ekle(_ t: GelenTelefon, _ ad: String) {
        calisiyor = true; hata = false; mesaj = "Apple hesabına ekleniyor…"
        Task {
            do {
                try await AppleBaglantisi(hesap).telefonEkle(ad: ad, udid: t.udid); eklenen.insert(t.udid)
                if derleyici.yenidenDerle(hesap) { mesaj = "Eklendi. Uygulama yeni telefon için yeniden imzalanıyor…" } else { calisiyor = false; mesaj = "Eklendi. Şimdi Kapat'a bas, projeyi yeniden derle, Ad Hoc'u seç ve bu ekranı yeniden aç." }
            } catch { calisiyor = false; hata = true; mesaj = error.localizedDescription }
        }
    }
    private static func karekod(_ s: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator(); f.message = Data(s.utf8)
        guard let o = f.outputImage?.transformed(by: .init(scaleX: 8, y: 8)), let c = CIContext().createCGImage(o, from: o.extent) else { return nil }
        return UIImage(cgImage: c)
    }
}

extension View {
    /// Apple'ın yıllık telefon hakkından düştüğü için eklemeden önce ad sorar ve uyarır.
    func telefonEkleOnayi(_ t: Binding<GelenTelefon?>, _ ekle: @escaping (GelenTelefon, String) -> Void) -> some View { modifier(EkleOnayi(t: t, ekle: ekle)) }
}
private struct EkleOnayi: ViewModifier {
    @Binding var t: GelenTelefon?
    let ekle: (GelenTelefon, String) -> Void
    @State private var ad = ""
    func body(content: Content) -> some View {
        content.alert("Telefonu ekle", isPresented: Binding(get: { t != nil }, set: { if !$0 { t = nil } }), presenting: t) { x in
            TextField("Adı (örneğin Ali)", text: $ad)
            Button("Ekle") { ekle(x, ad.trimmingCharacters(in: .whitespaces).isEmpty ? (x.ad.isEmpty ? "iPhone" : x.ad) : ad); ad = "" }
            Button("Vazgeç", role: .cancel) { ad = "" }
        } message: { _ in Text("Apple hesabının yıllık 100 iPhone hakkından birini kullanır. Yıl dolmadan geri alınamaz.") }
    }
}

/// Telefonlar sekmesi: arkadaşın UDID'si elle eklenir, yan yana olmak gerekmez.
struct TelefonlarSekmesi: View {
    @ObservedObject var imza: ImzaDeposu
    @State private var imzaAcik = false
    var body: some View {
        NavigationStack {
            if let h = imza.hesap { TelefonlarEkrani(hesap: h) } else {
                List {
                    Text("Telefon ekleyebilmek için önce Apple anahtarını gir.").foregroundStyle(.secondary)
                    Button { imzaAcik = true } label: { Label("Apple anahtarını gir", systemImage: "key.fill") }
                }
                .navigationTitle("Telefonlar")
            }
        }
        .sheet(isPresented: $imzaAcik) { ImzaEkrani(depo: imza) }
    }
}

struct TelefonlarEkrani: View {
    let hesap: ImzaHesabi
    @State private var liste: [AppleBaglantisi.Telefon]?
    @State private var girdi = ""
    @State private var eklenecek: GelenTelefon?
    @State private var mesaj = ""
    @State private var hata = false
    @State private var calisiyor = false
    /// Mesajın tamamı yapıştırılsa da içindeki UDID bulunur
    private var udid: String? { girdi.range(of: #"(?<![0-9A-Fa-f])([0-9A-Fa-f]{8}-[0-9A-Fa-f]{16}|[0-9A-Fa-f]{40})(?![0-9A-Fa-f])"#, options: .regularExpression).map { String(girdi[$0]) } }
    static let tarif = """
    Sana uygulama kurabilmem için iPhone'unun UDID numarası lazım.

    1. iPhone'unu kabloyla bilgisayara bağla.
    2. Mac'te Finder'ı, Windows'ta Apple Aygıtları ya da iTunes uygulamasını aç, iPhone'unu seç.
    3. Telefon adının altındaki bilgiye (Windows'ta Seri Numarası yazısına) tıkla, UDID görünene kadar devam et.
    4. UDID'ye sağ tıklayıp kopyala, bana gönder.
    """

    var body: some View {
        List {
            Section {
                TextField("00000000-0000000000000000", text: $girdi, axis: .vertical).font(.system(.body, design: .monospaced)).textInputAutocapitalization(.never).autocorrectionDisabled().lineLimit(1...3)
                Button { if let u = udid { eklenecek = GelenTelefon(udid: u, model: "iPhone", surum: "", ad: "") } } label: { HStack { Label("Telefonu ekle", systemImage: "plus.circle.fill"); if calisiyor { Spacer(); ProgressView() } } }
                    .disabled(calisiyor || udid == nil)
                if !girdi.isEmpty && udid == nil { Text("Burada geçerli bir UDID yok.").font(.footnote).foregroundStyle(.secondary) }
                if !mesaj.isEmpty { Text(mesaj).foregroundStyle(hata ? Color.red : .secondary) }
            } header: { Text("UDID ile ekle") } footer: { Text("Arkadaşının yanında olması ya da Wi-Fi gerekmez.") }
            Section { ShareLink(item: Self.tarif) { Label("UDID'sini nasıl bulacağını gönder", systemImage: "paperplane") } }
            Section("Kayıtlı telefonlar") {
                if let liste {
                    ForEach(liste) { t in VStack(alignment: .leading, spacing: 2) { Text(t.ad); Text(t.etkin ? t.model : "\(t.model), etkin değil").font(.caption).foregroundStyle(.secondary) } }
                } else { ProgressView() }
            }
        }
        .navigationTitle("Telefonlar")
        .refreshable { await yenile() }
        .telefonEkleOnayi($eklenecek) { t, ad in
            calisiyor = true; mesaj = ""
            Task {
                do { try await AppleBaglantisi(hesap).telefonEkle(ad: ad, udid: t.udid); girdi = ""; hata = false; mesaj = "\(ad) eklendi. Kurabilmesi için projeyi açıp menüden yeniden imzala ya da derle, sonra Yayınla." } catch { hata = true; mesaj = error.localizedDescription }
                calisiyor = false; await yenile()
            }
        }
        .task { await yenile() }
    }
    private func yenile() async {
        do { liste = try await AppleBaglantisi(hesap).telefonListesi() } catch is CancellationError {} catch let e as URLError where e.code == .cancelled {} catch { liste = liste ?? []; hata = true; mesaj = error.localizedDescription }
    }
}
