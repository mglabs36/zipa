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
    @State private var yenilensin: Bool?
    @State private var okunuyor = false
    @Environment(\.dismiss) private var kapat

    private enum Sayfa: String, Identifiable { case mac, kur, arkadas, yayinla, onceki, yukle, aktar; var id: String { rawValue } }

    init(proje: Proje, depo: ProjeDeposu, imza: ImzaDeposu) { _proje = State(initialValue: proje); self.depo = depo; self.imza = imza; derleyici = Derleyici.icin(proje) }

    private var calisiyor: Bool { derleyici.durum == .calisiyor }
    private var hazir: Bool {
        !calisiyor && !okunuyor && !proje.engelli && (!proje.macGerekli || mac.hesap != nil) && !proje.ad.trimmingCharacters(in: .whitespaces).isEmpty && proje.kimlikUygun && Proje.surumGecerli(proje.surum)
    }
    private var ipa: URL? { if case .bitti(let u) = derleyici.durum { return u }; return nil }

    var body: some View {
        Form { ustBolum; hedefBolumu; yeniKodBolumu; ayarBolumu; altBolum }
        .safeAreaInset(edge: .bottom) { eylemler }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .primaryAction) { menu } }
        .sheet(item: $sayfa) { s in
            switch s {
            case .mac: MacEkrani(depo: mac)
            case .yukle: if let h = mac.hesap { YukleEkrani(depo: depo, proje: proje, hesap: h) { tazele() } } else { MacEkrani(depo: mac) }
            case .aktar: DisaAktarEkrani(proje: proje, hesap: mac.hesap)
            case .onceki: OncekiSurumlerEkrani(proje: proje, derleyici: derleyici)
            case .kur: TelefonaKurEkrani(kurulum: kurulum, ad: derleyici.kurulacak?.ad ?? proje.ad)
            case .arkadas: if let h = imza.hesap { ArkadasEkrani(kurulum: kurulum, derleyici: derleyici, hesap: h) }
            case .yayinla: if let u = derleyici.kurulacak, let h = mac.hesap { YayinlaEkrani(uygulama: u, hesap: h) { y in if proje.surum.compare(y.surum, options: .numeric) != .orderedDescending { proje.surum = Proje.sonraki(y.surum); depo.kaydet(proje) } } } else { MacEkrani(depo: mac) }
            }
        }
        .confirmationDialog("\(proje.ad) silinsin mi?", isPresented: $silinsinMi, titleVisibility: .visible) {
            Button("Projeyi sil", role: .destructive) { depo.sil(proje); kapat() }
        } message: { Text(Self.silmeNotu(proje)) }
        .onAppear { tazele(); if depo.derlenecek == proje.id { depo.derlenecek = nil; if hazir { derle(); return } }; if let m = mac.hesap { Derleyici.surdur([proje], m) } }
        .onDisappear { birak(); if sayfa == nil { kurulum.durdur() } }
        .confirmationDialog("Derleme iptal edilsin mi?", isPresented: $iptalMi, titleVisibility: .visible) {
            Button("Derlemeyi iptal et", role: .destructive) { derleyici.iptal() }
            Button("Sürsün", role: .cancel) {}
        }
        .confirmationDialog("Zipa'da yaptığın değişiklikler silinsin mi?", isPresented: Binding(get: { yenilensin != nil }, set: { if !$0 { yenilensin = nil } }), titleVisibility: .visible, presenting: yenilensin) { d in
            Button("Sil ve son kodu al", role: .destructive) { al(derle: d) }
        } message: { _ in Text("GitHub'a yüklemediğin düzenlemeler gider. Saklamak istiyorsan önce GitHub'a yükle.") }
        .onChange(of: proje.guncelleme) { _ in depo.kaydet(proje) }
        .onSubmit { depo.kaydet(proje) }
    }

    /// Çıkarken yazılanlar saklanır. Hedef başka yerden (bildirim) değiştirildiyse eski seçim onu geri almaz.
    private func birak() {
        guard FileManager.default.fileExists(atPath: proje.klasor.path) else { return }
        var p = proje; if p.ikisiDe, let g = depo.projeler.first(where: { $0.id == p.id }), g.apk != p.apk { p.apk = g.apk }
        depo.kaydet(p)
    }
    /// iPhone ya da Android derlemesi sürerken kod yenilenmez, yoksa o derleme iptal olurdu
    private var suruyor: Bool { calisiyor || Derleyici.suruyor(proje.id) }
    @ViewBuilder private var ustBolum: some View {
            Section {
                HStack(spacing: 16) {
                    UygulamaSimgesi(dosya: proje.simge, boy: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(proje.ad).font(.title2.bold()).lineLimit(2)
                        Text(derleyici.kurulacak.map { "\(derleyici.eski ? "Önceki" : "Derlenen") sürüm \($0.surum)" } ?? "Sürüm \(proje.surum)").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .listRowSeparator(.hidden)
                DurumPaneli(derleyici: derleyici, bos: bosMetin, yerine: derleyici.durum == .imzaBekliyor && !imzaSorulsun ? "Derlendikten sonra ad ya da Bundle ID değişti. Yeniden derle ya da eskisini geri yaz." : nil).listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 0, trailing: 0))
            }
            .listRowBackground(Color.clear)
    }
    @ViewBuilder private var hedefBolumu: some View {
            if proje.ikisiDe {
                Section {
                    Picker("Hangi telefon için?", selection: Binding(get: { proje.apk }, set: hedefSec)) { Text("iPhone").tag(false); Text("Android").tag(true) }.pickerStyle(.segmented).disabled(okunuyor)
                }
                .listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            }
    }
    /// Android'in derlemesi, kimliği ve sürümü ayrı durur; ekran o tarafla yeniden açılır
    private func hedefSec(_ apk: Bool) { guard apk != proje.apk else { return }; proje.apk = apk; depo.kaydet(proje) }
    @ViewBuilder private var yeniKodBolumu: some View {
            if depo.yeniKod.contains(proje.id), proje.depo != nil, mac.hesap != nil {
                Section {
                    Button { yeniKod(derle: true) } label: { Label("Son kodu al ve derle", systemImage: "arrow.triangle.2.circlepath").fontWeight(.semibold) }.disabled(suruyor || depo.aciliyor)
                } header: { Label("GitHub'da yeni kod var", systemImage: "sparkles").foregroundStyle(Color.zipaTuruncu) } footer: { Text(suruyor ? "Önce süren derlemenin bitmesi gerekir." : "Sürüm kendiliğinden artar, derleme hemen başlar.") }
            }
    }
    @ViewBuilder private var ayarBolumu: some View {
            Section {
                Group {
                    AyarAlani("Uygulama adı", $proje.ad)
                    AyarAlani(proje.apk ? "Uygulama kimliği" : "Bundle ID", $proje.kimlik, kod: true)
                    AyarAlani("Sürüm", $proje.surum, kod: true)
                }
                .disabled(calisiyor)
                if proje.macGerekli && !proje.engelli { Toggle("Uygulama içi güncelleme", isOn: $proje.guncelleme).font(.subheadline).disabled(calisiyor) }
            } footer: { Text(ayarNotu) }
    }
    @ViewBuilder private var altBolum: some View {
            let n = proje.notlar.filter { proje.apk ? $0.tur == "eksik" && proje.cerceveli : !proje.macGerekli || $0.tur == "eksik" || $0.tur == "engel" }
            if !n.isEmpty {
                Section("Dikkat") {
                    ForEach(n, id: \.self) { x in
                        Label { Text(x.metin) } icon: { Image(systemName: x.tur == "uyari" ? "info.circle" : "exclamationmark.triangle.fill").foregroundStyle(x.tur == "uyari" ? Color.secondary : .orange) }.font(.footnote)
                    }
                }
            }
            Section {
                NavigationLink(value: "dosyalar|\(proje.id)|") { Label("Dosyalar", systemImage: "folder") }.disabled(calisiyor)
                Button { depo.kaydet(proje); sayfa = .yukle } label: { HStack { Label("GitHub'a yükle", systemImage: "arrow.up.circle"); if proje.yerelDegisti { Spacer(); Text("Değişiklik var").font(.caption).foregroundStyle(.secondary) } } }.disabled(calisiyor)
                Button { depo.kaydet(proje); sayfa = .aktar } label: { Label("Zip olarak dışa aktar", systemImage: "doc.zipper") }.disabled(okunuyor)
            }
            Section {
                DisclosureGroup("Ayrıntılar") {
                    satir("Derlendiği yer", proje.apk ? "GitHub" : proje.macGerekli ? "GitHub'daki Mac" : "Bu telefon")
                    satir("Tür", proje.tur)
                    if let k = proje.depo { satir("GitHub", "\(k.ad), \(k.dal)"); if proje.hafif { satir("Kod", "Derlenirken GitHub'dan alınır") } }
                    if !proje.cerceveli, !proje.apk { satir("En düşük iOS", proje.enDusuk) }
                    if !proje.cerceveli, !proje.apk { satir("Kod dosyası", "\(proje.kaynaklar.count)") }
                    if !proje.apk, !proje.eksikModuller.isEmpty { VStack(alignment: .leading, spacing: 4) { Text("Apple modülleri"); Text(proje.eksikModuller.joined(separator: ", ")).foregroundStyle(.secondary) } }
                }
                .font(.subheadline)
            }
    }

    private var ayarNotu: String {
        if proje.apk, !proje.kimlikUygun { return "Uygulama kimliği com.ornek.uygulama biçimindedir. Türkçe harf ve tire olmaz, noktadan sonra harf gelir." }
        if !Proje.surumGecerli(proje.surum) { return "Sürüm yalnızca sayı ve noktadan oluşur, örneğin 1.2 ya da 1.2.3." }
        let s = "Sürüm her yayından sonra kendiliğinden artar."
        return !proje.macGerekli || proje.engelli ? s : s + " Uygulama içi güncelleme açıkken, Zipa'dan yayınladığın yeni sürüm uygulamanın içinde \"Güncelleme var\" diye sorulur."
    }
    private var bosMetin: String {
        if proje.apk { return mac.hesap == nil ? "APK GitHub'da derlenir. Bir kez GitHub'da derlemeyi ayarla." : "Derlemeye hazır. GitHub'da APK olarak derlenir, 2-20 dakika sürebilir." }
        if proje.engelli { return "Bu proje derlenemiyor. Aşağıdaki nota bak." }
        if proje.macGerekli && mac.hesap == nil { return "Bu proje Xcode istiyor. Bir kez GitHub'da derlemeyi ayarla." }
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
                genis("GitHub'da derlemeyi ayarla", "desktopcomputer") { sayfa = .mac }.buttonStyle(.borderedProminent)
            } else if calisiyor {
                Button(role: .destructive) { iptalMi = true } label: { Label("İptal et", systemImage: "xmark").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
            } else if proje.apk, let ipa {
                ShareLink(item: ipa) { Label("APK'yı paylaş", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent)
                genis("Yayınla", "paperplane.fill") { sayfa = .yayinla }.buttonStyle(.bordered)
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
                if ipa != nil, !derleyici.eski, !proje.macGerekli || Derleyici.yenidenImzalanir(proje) {
                    Button { depo.kaydet(proje); derleyici.imzaSor(is_, ad: proje.ad.trimmingCharacters(in: .whitespaces), kimlik: proje.kimlik) } label: { Label("Farklı imzala", systemImage: "arrow.left.arrow.right") }
                }
                if let h = imza.hesap, derleyici.kurulacak != nil, !derleyici.eski, let m = mac.hesap, Derleyici.yenidenImzalanir(proje) {
                    Button { depo.kaydet(proje); derleyici.yenidenImzala(proje, m, hesap: h) } label: { Label("Yeni telefonlar için yeniden imzala", systemImage: "signature") }.disabled(calisiyor)
                }
            }
            if !Derleyici.kayitlar(proje.isNo).isEmpty { Button { sayfa = .onceki } label: { Label("Önceki sürümler", systemImage: "clock.arrow.circlepath") }.disabled(calisiyor) }
            if proje.depo != nil, mac.hesap != nil {
                Button { yeniKod(derle: false) } label: { Label(suruyor && !calisiyor ? "Son kodu al (öteki derleme sürüyor)" : "Son kodu GitHub'dan al", systemImage: "arrow.triangle.2.circlepath") }.disabled(suruyor || depo.aciliyor)
            }
            Section {
                if let ipa { ShareLink(item: ipa) { Label(proje.apk ? "APK'yı paylaş" : "IPA'yı paylaş", systemImage: "square.and.arrow.up") } }
                if !proje.apk, let u = derleyici.kurulacak, ipa != nil { Button { kurulum.ayarla(u); sayfa = .arkadas } label: { Label("Yanındaki arkadaşına kur", systemImage: "person.line.dotted.person") } }
            }
            Button(role: .destructive) { silinsinMi = true } label: { Label("Projeyi sil", systemImage: "trash") }.disabled(calisiyor)
        } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("Seçenekler")
    }

    private var is_: Derlenecek { proje.macGerekli ? mac.hesap.map { .mac(proje, $0) } ?? .proje(proje) : .proje(proje) }
    private func derle() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if proje.apk, let m = mac.hesap { proje.apkHazirla(m.depo) }
        depo.kaydet(proje) // seçilen ad ve Bundle ID Mac'e zipa.json ile gider
        derleyici.basla(is_, ad: proje.ad.trimmingCharacters(in: .whitespaces), kimlik: proje.kimlik)
    }
    static func silmeNotu(_ p: Proje) -> String {
        p.yerelDegisti ? (p.depo == nil ? "Proje yalnızca bu telefonda duruyor. Silersen kodu da gider. Saklamak istiyorsan önce GitHub'a yükle ya da zip olarak dışa aktar." : "Zipa'da yaptığın ve GitHub'a yüklemediğin değişiklikler gider.") : p.depo != nil ? "Zipa'daki kopyası silinir. GitHub'daki kod yerinde kalır." : "Zipa'daki kopyası silinir. Zip dosyan yerinde kalır."
    }
    /// Dosyalar ekranından dönünce projenin güncel hâli gelir
    private func tazele() {
        if let g = depo.projeler.first(where: { $0.id == proje.id }) { proje = g }
        if proje.bilgi["hedefler"] == nil { depo.okunacak.insert(proje.id) } // 0.1.41 ve öncesinde eklenmiş proje: Android'i de tanınsın
        guard depo.okunacak.contains(proje.id) else { return }
        okunuyor = true
        Task { await depo.yenidenOku(proje.id); if let g = depo.projeler.first(where: { $0.id == proje.id }) { proje = g }; okunuyor = false }
    }
    private func yeniKod(derle d: Bool) { if proje.yerelDegisti { yenilensin = d } else { al(derle: d) } }
    private func al(derle d: Bool) {
        guard let k = proje.depo, let m = mac.hesap else { return }
        kapat(); depo.kaydet(proje); Task { await depo.gitHubdanAl(k, m, derle: d) }
    }
    private func satir(_ a: String, _ b: String) -> some View { HStack { Text(a); Spacer(); Text(b).foregroundStyle(.secondary) } }
}
