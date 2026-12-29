import SwiftUI

/// Tek bir proje: üstte durum, ortada ayarlar, altta sıradaki adım.
struct ProjeEkrani: View {
    @ObservedObject var depo: ProjeDeposu
    @ObservedObject var imza: ImzaDeposu
    @ObservedObject private var mac = MacDeposu.ortak
    @ObservedObject private var derleyici: Derleyici
    @StateObject private var kurulum = Kurulum()
    @State private var proje: Proje
    @State private var sayfa: Sayfa?
    @State private var silinsinMi = false
    @State private var iptalMi = false
    @Environment(\.dismiss) private var kapat

    private enum Sayfa: String, Identifiable { case mac, kur, arkadas, yayinla; var id: String { rawValue } }

    init(proje: Proje, depo: ProjeDeposu, imza: ImzaDeposu) { _proje = State(initialValue: proje); self.depo = depo; self.imza = imza; derleyici = Derleyici.icin(proje) }

    private var calisiyor: Bool { derleyici.durum == .calisiyor }
    private var hazir: Bool {
        !calisiyor && !proje.engelli && (!proje.macGerekli || mac.hesap != nil) && !proje.ad.trimmingCharacters(in: .whitespaces).isEmpty && Derleyici.kimlikGecerli(proje.kimlik) && Proje.surumGecerli(proje.surum)
    }
    private var ipa: URL? { if case .bitti(let u) = derleyici.durum { return u }; return nil }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    UygulamaSimgesi(dosya: proje.simge, boy: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(proje.ad).font(.title2.bold()).lineLimit(2)
                        Text(derleyici.kurulacak.map { "Derlenen sürüm \($0.surum)" } ?? "Sürüm \(proje.surum)").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .listRowSeparator(.hidden)
                DurumPaneli(derleyici: derleyici, bos: bosMetin, yerine: derleyici.durum == .imzaBekliyor && !imzaSorulsun ? "Derlendikten sonra ad ya da Bundle ID değişti. Yeniden derle ya da eskisini geri yaz." : nil).listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 0, trailing: 0))
            }
            .listRowBackground(Color.clear)
            Section {
                Group {
                    AyarAlani("Uygulama adı", $proje.ad)
                    AyarAlani("Bundle ID", $proje.kimlik, kod: true)
                    AyarAlani("Sürüm", $proje.surum, kod: true)
                }
                .disabled(calisiyor)
                if proje.macGerekli && !proje.engelli { Toggle("Uygulama içi güncelleme", isOn: $proje.guncelleme).font(.subheadline).disabled(calisiyor) }
            } footer: { Text(!Proje.surumGecerli(proje.surum) ? "Sürüm yalnızca sayı ve noktadan oluşur, örneğin 1.2 ya da 1.2.3." : "Sürüm her yayından sonra kendiliğinden artar." + (proje.macGerekli && !proje.engelli ? " Uygulama içi güncelleme açıkken, Zipa'dan yayınladığın yeni sürüm uygulamanın içinde \"Güncelleme var\" diye sorulur." : "")) }
            let n = proje.notlar.filter { !proje.macGerekli || $0.tur == "eksik" || $0.tur == "engel" }
            if !n.isEmpty {
                Section("Dikkat") {
                    ForEach(n, id: \.self) { x in
                        Label { Text(x.metin) } icon: { Image(systemName: x.tur == "uyari" ? "info.circle" : "exclamationmark.triangle.fill").foregroundStyle(x.tur == "uyari" ? Color.secondary : .orange) }.font(.footnote)
                    }
                }
            }
            Section {
                DisclosureGroup("Ayrıntılar") {
                    satir("Derlendiği yer", proje.macGerekli ? "GitHub'daki Mac" : "Bu telefon")
                    satir("Tür", proje.tur)
                    if let k = proje.depo { satir("GitHub", "\(k.ad), \(k.dal)") }
                    if !proje.cerceveli { satir("En düşük iOS", proje.enDusuk) }
                    if !proje.cerceveli { satir("Kod dosyası", "\(proje.kaynaklar.count)") }
                    if !proje.eksikModuller.isEmpty { VStack(alignment: .leading, spacing: 4) { Text("Apple modülleri"); Text(proje.eksikModuller.joined(separator: ", ")).foregroundStyle(.secondary) } }
                }
                .font(.subheadline)
            }
        }
        .safeAreaInset(edge: .bottom) { eylemler }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .primaryAction) { menu } }
        .sheet(item: $sayfa) { s in
            switch s {
            case .mac: MacEkrani(depo: mac)
            case .kur: TelefonaKurEkrani(kurulum: kurulum, ad: derleyici.kurulacak?.ad ?? proje.ad)
            case .arkadas: if let h = imza.hesap { ArkadasEkrani(kurulum: kurulum, derleyici: derleyici, hesap: h) }
            case .yayinla: if let u = derleyici.kurulacak, let h = mac.hesap { YayinlaEkrani(uygulama: u, hesap: h) { y in if proje.surum.compare(y.surum, options: .numeric) != .orderedDescending { proje.surum = Proje.sonraki(y.surum); depo.kaydet(proje) } } } else { MacEkrani(depo: mac) }
            }
        }
        .confirmationDialog("\(proje.ad) silinsin mi?", isPresented: $silinsinMi, titleVisibility: .visible) {
            Button("Projeyi sil", role: .destructive) { depo.sil(proje); kapat() }
        } message: { Text("Zipa'daki kopyası silinir. Zip dosyan yerinde kalır.") }
        .onAppear { if derleyici.durum == .bekliyor, Derleyici.bekleyen(proje) != nil, hazir { derle() } }
        .onDisappear { if FileManager.default.fileExists(atPath: proje.klasor.path) { depo.kaydet(proje) }; if sayfa == nil { kurulum.durdur() } }
        .confirmationDialog("Derleme iptal edilsin mi?", isPresented: $iptalMi, titleVisibility: .visible) {
            Button("Derlemeyi iptal et", role: .destructive) { derleyici.iptal() }
            Button("Sürsün", role: .cancel) {}
        }
        .onChange(of: proje.guncelleme) { _ in depo.kaydet(proje) }
        .onSubmit { depo.kaydet(proje) }
    }

    private var bosMetin: String {
        if proje.engelli { return "Bu proje derlenemiyor. Aşağıdaki nota bak." }
        if proje.macGerekli && mac.hesap == nil { return "Bu proje Xcode istiyor. Bir kez Mac'te derlemeyi ayarla." }
        if proje.cerceveli { return "Derlemeye hazır. \(proje.tur) projesi GitHub'daki Mac'te önce iOS'a hazırlanır, 5-25 dakika sürebilir." }
        return proje.macGerekli ? "Derlemeye hazır. GitHub'daki Mac'te birkaç dakika sürer." : "Derlemeye hazır. Bu telefonda birkaç saniye sürer."
    }

    /// Ad ya da Bundle ID derlemeden sonra değiştiyse yeniden derlemek gerekir
    private var imzaSorulsun: Bool { (derleyici.durum == .imzaBekliyor || derleyici.imzadaTakildi) && !calisiyor && (!proje.macGerekli || Derleyici.yenidenImzalanir(proje)) }

    @ViewBuilder private var eylemler: some View {
        if imzaSorulsun {
            VStack(spacing: 10) {
                ImzaSorusu(imza: imza) { depo.kaydet(proje); derleyici.imzaSec($0, is_) }
                if derleyici.durum == .imzaBekliyor, Derleyici.hazirVar(proje) { Button("Vazgeç") { derleyici.imzaVazgec(proje) }.font(.subheadline) }
                if let g = derleyici.gunlukDosyasi { ShareLink(item: g) { Label("Günlüğü paylaş", systemImage: "square.and.arrow.up") }.font(.subheadline) }
            }
            .padding().background(.bar)
        } else { dugmeler }
    }
    private var dugmeler: some View {
        HStack(spacing: 12) {
            if proje.macGerekli && !proje.engelli && mac.hesap == nil {
                genis("Mac'te derlemeyi ayarla", "desktopcomputer") { sayfa = .mac }.buttonStyle(.borderedProminent)
            } else if calisiyor {
                Button(role: .destructive) { iptalMi = true } label: { Label("İptal et", systemImage: "xmark").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
            } else if let u = derleyici.kurulacak, ipa != nil {
                genis("Telefona kur", "arrow.down.app.fill") { kurulum.ayarla(u); sayfa = .kur }.buttonStyle(.borderedProminent)
                genis("Yayınla", "paperplane.fill") { sayfa = .yayinla }.buttonStyle(.bordered)
            } else if let ipa {
                ShareLink(item: ipa) { Label("IPA'yı paylaş", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent)
                genis("Derle", "hammer.fill", derle).buttonStyle(.bordered).disabled(!hazir)
            } else if let g = derleyici.gunlukDosyasi {
                genis("Derle", "hammer.fill", derle).buttonStyle(.borderedProminent).disabled(!hazir)
                ShareLink(item: g) { Label("Günlüğü paylaş", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
            } else { genis("Derle", "hammer.fill", derle).buttonStyle(.borderedProminent).disabled(!hazir) }
        }
        .fontWeight(.semibold).controlSize(.large).lineLimit(1).minimumScaleFactor(0.8).padding().background(.bar)
    }
    private func genis(_ ad: String, _ simge: String, _ is_: @escaping () -> Void) -> some View { Button(action: is_) { Label(ad, systemImage: simge).frame(maxWidth: .infinity) } }

    private var menu: some View {
        Menu {
            Section {
                Button(action: derle) { Label(ipa == nil ? "Derle" : "Yeniden derle", systemImage: "hammer") }.disabled(!hazir)
                if ipa != nil, !proje.macGerekli || Derleyici.yenidenImzalanir(proje) {
                    Button { depo.kaydet(proje); derleyici.imzaSor(is_, ad: proje.ad.trimmingCharacters(in: .whitespaces), kimlik: proje.kimlik) } label: { Label("Farklı imzala", systemImage: "arrow.left.arrow.right") }
                }
                if let h = imza.hesap, derleyici.kurulacak != nil, let m = mac.hesap, Derleyici.yenidenImzalanir(proje) {
                    Button { depo.kaydet(proje); derleyici.yenidenImzala(proje, m, hesap: h) } label: { Label("Yeni telefonlar için yeniden imzala", systemImage: "signature") }.disabled(calisiyor)
                }
            }
            if let k = proje.depo, let m = mac.hesap {
                Button { kapat(); depo.kaydet(proje); Task { await depo.gitHubdanAl(k, m) } } label: { Label("Son kodu GitHub'dan al", systemImage: "arrow.triangle.2.circlepath") }.disabled(calisiyor || depo.aciliyor)
            }
            Section {
                if let ipa { ShareLink(item: ipa) { Label("IPA'yı paylaş", systemImage: "square.and.arrow.up") } }
                if let u = derleyici.kurulacak, ipa != nil { Button { kurulum.ayarla(u); sayfa = .arkadas } label: { Label("Yanındaki arkadaşına kur", systemImage: "person.line.dotted.person") } }
            }
            Button(role: .destructive) { silinsinMi = true } label: { Label("Projeyi sil", systemImage: "trash") }.disabled(calisiyor)
        } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("Seçenekler")
    }

    private var is_: Derlenecek { proje.macGerekli ? mac.hesap.map { .mac(proje, $0) } ?? .proje(proje) : .proje(proje) }
    private func derle() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        depo.kaydet(proje) // seçilen ad ve Bundle ID Mac'e zipa.json ile gider
        derleyici.basla(is_, ad: proje.ad.trimmingCharacters(in: .whitespaces), kimlik: proje.kimlik)
    }
    private func satir(_ a: String, _ b: String) -> some View { HStack { Text(a); Spacer(); Text(b).foregroundStyle(.secondary) } }
}
