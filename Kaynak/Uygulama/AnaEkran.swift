import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

/// Dört sekme: projeler, yayınlar, telefonlar, ayarlar
struct AnaEkran: View {
    @StateObject private var guncelleme = Guncelleme()
    @StateObject private var imza = ImzaDeposu()
    @StateObject private var depo = ProjeDeposu()
    @ObservedObject private var mac = MacDeposu.ortak
    @State private var sekme = 0
    @Environment(\.scenePhase) private var evre
    private var uyarilar: [Sureler.Uyari] { Sureler.uyarilar(apple: imza.hesap != nil, github: mac.hesap != nil) }

    var body: some View {
        TabView(selection: $sekme) {
            ProjelerEkrani(depo: depo, imza: imza, guncelleme: guncelleme, mac: mac, uyarilar: uyarilar).tabItem { Label("Projeler", systemImage: "square.stack.3d.up.fill") }.tag(0)
            YayinlarEkrani(mac: .ortak).tabItem { Label("Yayınlar", systemImage: "paperplane.fill") }.tag(1)
            TelefonlarSekmesi(imza: imza).tabItem { Label("Telefonlar", systemImage: "iphone") }.tag(2)
            AyarlarEkrani(projeler: depo, imza: imza, mac: .ortak, guncelleme: guncelleme).tabItem { Label("Ayarlar", systemImage: "gearshape.fill") }.badge((guncelleme.yeni == nil ? 0 : 1) + uyarilar.count).tag(3)
        }
        .task(id: evre) { if evre == .active { if let m = mac.hesap { Derleyici.surdur(depo.projeler, m) }; await guncelleme.denetle(); await Sureler.bildirimleriKur(); if let m = mac.hesap { await MacBaglantisi(m).artiklariSil(); await depo.yeniKodaBak(m) } } }
        .onChange(of: evre) { e in if e == .background { Haberci.ortak?.arkaPlanda() } else if e == .active { Haberci.ortak?.onde() } }
        .onAppear {
            Haberci.acilacak = { no in
                sekme = 0; let id = Proje.projeNo(no)
                if var p = depo.projeler.first(where: { $0.id == id }), p.isNo != no { p.apk.toggle(); depo.kaydet(p) }
                depo.acilacak = id
            }
        }
        // Paylaş menüsünden ya da Dosyalar'dan gönderilen zip
        .onOpenURL { u in guard u.isFileURL else { return }; sekme = 0; Task { await depo.ekleVeAc(u, sil: u.path.contains("/Inbox/")) } }
    }
}

/// Projeler listesi. Zip buradan eklenir.
struct ProjelerEkrani: View {
    @ObservedObject var depo: ProjeDeposu
    @ObservedObject var imza: ImzaDeposu
    @ObservedObject var guncelleme: Guncelleme
    @ObservedObject var mac: MacDeposu
    let uyarilar: [Sureler.Uyari]
    @State private var github = false
    @State private var yeni = false
    @State private var yol: [String] = []
    @State private var seciliyor = false
    @State private var silinecek: Proje?

    var body: some View {
        NavigationStack(path: $yol) {
            List {
                if guncelleme.yeni != nil { GuncellemeKarti(g: guncelleme).listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
                ForEach(uyarilar) { SureKarti(uyari: $0) }
                if !depo.hata.isEmpty { Text(depo.hata).foregroundStyle(.red).textSelection(.enabled) }
                if depo.aciliyor { HStack(spacing: 10) { ProgressView(); Text("Proje açılıyor…").foregroundStyle(.secondary) } }
                if depo.projeler.isEmpty && !depo.aciliyor {
                    VStack(alignment: .leading, spacing: 14) {
                        Fermuar(ilerleme: 0.18)
                        Text("Projenin zip'ini ekle").font(.title3.bold())
                        Text("Zipa projeyi açar, derler, imzalar ve telefonuna kurar.").foregroundStyle(.secondary)
                        Button { sec() } label: { Label("Zip dosyası seç", systemImage: "doc.zipper").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).fontWeight(.semibold).controlSize(.large)
                        Button { github = true } label: { Label("GitHub'dan al", systemImage: "arrow.down.circle").frame(maxWidth: .infinity) }.buttonStyle(.bordered).fontWeight(.semibold).controlSize(.large)
                        Button { yeni = true } label: { Label("Yeni proje", systemImage: "plus.square").frame(maxWidth: .infinity) }.buttonStyle(.bordered).fontWeight(.semibold).controlSize(.large)
                    }
                    .padding(.vertical, 10)
                } else {
                    ForEach(depo.projeler) { p in
                        NavigationLink(value: p.id) { ProjeSatiri(proje: p, derleyici: .icin(p), yeniKod: depo.yeniKod.contains(p.id)) }
                            .contextMenu { Button(role: .destructive) { silinecek = p } label: { Label("Projeyi sil", systemImage: "trash") } }
                    }
                    .onDelete { i in silinecek = i.first.map { depo.projeler[$0] } }
                }
            }
            .navigationTitle("Projeler")
            .refreshable { if let m = mac.hesap { await depo.yeniKodaBak(m) } }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button { yeni = true } label: { Label("Yeni proje", systemImage: "plus.square") }
                        Button { sec() } label: { Label("Zip dosyası ekle", systemImage: "doc.zipper") }
                        Button { github = true } label: { Label("GitHub'dan al", systemImage: "arrow.down.circle") }
                        Button { yol = [DenemeEkrani.kimlik] } label: { Label("Tek dosya kod yaz", systemImage: "chevron.left.forwardslash.chevron.right") }
                    } label: { Image(systemName: "plus.circle.fill").font(.title2) }.disabled(depo.aciliyor).accessibilityLabel("Ekle")
                }
            }
            .navigationDestination(for: String.self) { k in
                let p = k.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
                if p.count == 3 { if p[0] == "dosyalar" { DosyalarEkrani(depo: depo, id: p[1], alt: p[2]) } else { DosyaEkrani(depo: depo, id: p[1], yol: p[2]) } }
                else if k == DenemeEkrani.kimlik { DenemeEkrani(imza: imza) }
                else if let p = depo.projeler.first(where: { $0.id == k }) { ProjeEkrani(proje: p, depo: depo, imza: imza).id(p.isNo) }
            }
            .fileImporter(isPresented: $seciliyor, allowedContentTypes: [.zip]) { s in
                switch s {
                case .success(let u): Task { await depo.ekleVeAc(u) }
                case .failure(let h): depo.hata = h.localizedDescription
                }
            }
            .onChange(of: depo.acilacak) { a in if let a { yol = [a]; depo.acilacak = nil } }
            .sheet(isPresented: $yeni) { YeniProjeEkrani(depo: depo) }
            .sheet(isPresented: $github) { if let h = mac.hesap { GitHubEkrani(hesap: h) { k in Task { await depo.gitHubdanAl(k, h) } } } else { MacEkrani(depo: mac) } }
            .confirmationDialog("\(depo.ustuneYazilacak?.ad ?? "Bu proje") listede var", isPresented: Binding(get: { depo.ustuneYazilacak != nil }, set: { if !$0 { depo.ustuneYazilacak = nil } }), titleVisibility: .visible, presenting: depo.ustuneYazilacak) { b in
                Button("Yanına ayrı ekle") { Task { await depo.ustuneYaz(b, ayri: true) } }
                Button("Zip'tekini yerine koy", role: .destructive) { Task { await depo.ustuneYaz(b, ayri: false) } }
                Button("Vazgeç", role: .cancel) { Task { await depo.ustuneYaz(b, ayri: nil) } }
            } message: { _ in Text("Listedeki projede GitHub'a yüklemediğin değişiklikler var. Yerine koyarsan onlar silinir.") }
            .confirmationDialog("\(silinecek?.ad ?? "Proje") silinsin mi?", isPresented: Binding(get: { silinecek != nil }, set: { if !$0 { silinecek = nil } }), titleVisibility: .visible) {
                Button("Projeyi sil", role: .destructive) { if let p = silinecek { depo.sil(p) }; silinecek = nil }
            } message: { Text(silinecek.map(ProjeEkrani.silmeNotu) ?? "") }
        }
    }
    private func sec() { depo.hata = ""; seciliyor = true }
}

private struct ProjeSatiri: View {
    let proje: Proje
    @ObservedObject var derleyici: Derleyici
    let yeniKod: Bool
    var body: some View {
        HStack(spacing: 14) {
            UygulamaSimgesi(dosya: proje.simge, boy: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(proje.ad).font(.headline)
                Text(durum).font(.subheadline).foregroundStyle(derleyici.durum == .hata ? Color.red : .secondary).lineLimit(1)
                if proje.ikisiDe { OtekiDerleme(derleyici: .icin(oteki), ad: oteki.apk ? "Android" : "iPhone") }
            }
            if yeniKod { Spacer(minLength: 4); Text("Yeni kod").font(.caption.bold()).padding(.horizontal, 8).padding(.vertical, 4).foregroundStyle(.white).background(Color.zipaTuruncu, in: Capsule()) }
        }
        .padding(.vertical, 4)
    }
    private var oteki: Proje { var p = proje; p.apk.toggle(); return p }
    private var durum: String {
        switch derleyici.durum {
        case .calisiyor: return derleyici.gunluk.split(separator: "\n").first.map(String.init) ?? "Derleniyor"
        case .bitti: return derleyici.kurulacak.map { "Hazır, sürüm \($0.surum)" } ?? "Hazır"
        case .hata: return "Derlenemedi"
        case .imzaBekliyor: return "Derlendi, imza seçilmedi"
        case .bekliyor: return "Sürüm \(proje.surum)"
        }
    }
}

/// Listede seçili olmayan tarafın süren derlemesi
private struct OtekiDerleme: View {
    @ObservedObject var derleyici: Derleyici
    let ad: String
    var body: some View { if derleyici.durum == .calisiyor { Text("\(ad): \(derleyici.gunluk.split(separator: "\n").first.map(String.init) ?? "derleniyor")").font(.subheadline).foregroundStyle(.secondary).lineLimit(1) } }
}

/// Apple anahtarı, Mac bağlantısı ve sürüm
struct AyarlarEkrani: View {
    let projeler: ProjeDeposu
    @ObservedObject var imza: ImzaDeposu
    @ObservedObject var mac: MacDeposu
    @ObservedObject var guncelleme: Guncelleme
    @State private var imzaAcik = false
    @State private var macAcik = false
    @State private var apkAcik = false
    @State private var depolarAcik = false
    @ObservedObject private var apk = ApkAnahtarDeposu.ortak
    @AppStorage("sureBildirimi") private var bildir = false
    @AppStorage("derlemeBildirimi") private var derlemeBildir = true

    var body: some View {
        NavigationStack {
            List {
                if guncelleme.yeni != nil { GuncellemeKarti(g: guncelleme).listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
                Section {
                    satir("Ad Hoc imza", "key.fill", imza.hesap != nil, Sureler.apple) { imzaAcik = true }
                    satir("GitHub'da derleme", "desktopcomputer", mac.hesap != nil, Sureler.github) { macAcik = true }
                    Button { apkAcik = true } label: { LabeledContent { Text(apk.anahtar == nil ? "İlk APK'da üretilir" : apk.yedekVar ? "Yedekli" : "Yedeğini al").foregroundStyle(apk.anahtar != nil && !apk.yedekVar ? Color.zipaTuruncu : .secondary) } label: { Label { Text("APK imzası").foregroundStyle(Color.primary) } icon: { Image(systemName: "signature") } } }
                } footer: { Text("Anahtarların yalnızca bu telefonun Keychain'inde durur.") }
                if mac.hesap != nil { Section { Button { depolarAcik = true } label: { Label { Text("GitHub depolarım").foregroundStyle(Color.primary) } icon: { Image(systemName: "folder.badge.gearshape") } } } footer: { Text("Yeni depo aç, adını değiştir ya da sil.") } }
                Section {
                    Toggle("Derleme bitince haber ver", isOn: $derlemeBildir)
                } footer: { Text("Zipa kapalıyken GitHub'daki iş biterse bildirim gelir. iOS yüzünden birkaç dakika gecikebilir. Zipa'yı uygulama değiştiriciden yukarı atarsan gelmez.") }
                Section {
                    Toggle("Süre bitmeden haber ver", isOn: $bildir)
                } footer: { Text("Apple imzan ya da GitHub anahtarın bitmeden 30 gün önce bildirim gelir.") }
                Section {
                    LabeledContent("Sürüm", value: Guncelleme.surum)
                    LabeledContent("Geliştiren", value: "MGLabs")
                }
            }
            .navigationTitle("Ayarlar")
            .onChange(of: derlemeBildir) { a in if a { Haberci.izinIste() } }
            .onChange(of: bildir) { acik in
                Task {
                    if acik, (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) != true { bildir = false }
                    await Sureler.bildirimleriKur()
                }
            }
            .sheet(isPresented: $apkAcik) { ApkAnahtarEkrani() }
            .sheet(isPresented: $imzaAcik) { ImzaEkrani(depo: imza) }
            .sheet(isPresented: $macAcik) { MacEkrani(depo: mac) }
            .sheet(isPresented: $depolarAcik) { if let h = mac.hesap { DepolarEkrani(projeler: projeler, hesap: h) } }
        }
    }
    private func satir(_ ad: String, _ simge: String, _ hazir: Bool, _ bitis: Date?, _ is_: @escaping () -> Void) -> some View {
        Button(action: is_) {
            LabeledContent { Text(!hazir ? "Ayarla" : bitis.map { "Bitiş \($0.formatted(date: .abbreviated, time: .omitted))" } ?? "Hazır").foregroundStyle(hazir ? Color.secondary : .zipaTuruncu) } label: { Label { Text(ad).foregroundStyle(Color.primary) } icon: { Image(systemName: simge) } }
        }
    }
}

/// Tek dosyalık kod denemesi
struct DenemeEkrani: View {
    static let kimlik = "deneme"
    @ObservedObject var imza: ImzaDeposu
    @StateObject private var derleyici = Derleyici()
    @ObservedObject private var kod = DenemeKodu.ortak
    @State private var ornekMi = false
    @Environment(\.scenePhase) private var evre
    @AppStorage("denemeDili") private var dil = Dil.swift
    @AppStorage("ad") private var ad = "İlk Uygulamam"
    @AppStorage("kimlik") private var kimlik = "com.mglabs.zipa.deneme"

    private var hazir: Bool {
        derleyici.durum != .calisiyor && !ad.trimmingCharacters(in: .whitespaces).isEmpty && Derleyici.kimlikGecerli(kimlik)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                AyarAlani("Uygulama adı", $ad)
                Divider()
                AyarAlani("Bundle ID", $kimlik, kod: true)
            }
            .padding(14)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
            .padding([.horizontal, .bottom])
            Picker("Dil", selection: $dil) { ForEach(Dil.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).padding(.horizontal)
            if !kod.hata.isEmpty { Text(kod.hata).font(.footnote).foregroundStyle(.red).padding(.horizontal) }
            KodAlani(metin: Binding(get: { kod.kodlar[dil] ?? "" }, set: { kod.degistir(dil, $0) })).ignoresSafeArea(.container, edges: .horizontal)
            SonucAlani(derleyici: derleyici, imza: imza, ad: ad, hazir: hazir) {
                kod.kaydet()
                derleyici.basla(.kod(kod.kodlar[dil] ?? "", dil), ad: ad.trimmingCharacters(in: .whitespaces), kimlik: kimlik)
            }
        }
        .navigationTitle("Deneme kodu")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .primaryAction) { Button("Örneğe dön") { ornekMi = true }.disabled(!kod.ornektenFarkli(dil)) } }
        .confirmationDialog("Yazdığın \(dil.rawValue) kodu silinsin mi?", isPresented: $ornekMi, titleVisibility: .visible) {
            Button("Sil ve örneğe dön", role: .destructive) { kod.ornegeDon(dil) }
        } message: { Text("Yerine örnek kod gelir. Bu geri alınamaz.") }
        .onChange(of: evre) { e in if e != .active { kod.kaydet() } }
        .onDisappear { kod.kaydet() }
    }
}

struct AyarAlani: View {
    let baslik: String, kod: Bool
    @Binding var deger: String
    init(_ b: String, _ d: Binding<String>, kod: Bool = false) { baslik = b; _deger = d; self.kod = kod }
    var body: some View {
        HStack {
            Text(baslik).foregroundStyle(.secondary)
            TextField(baslik, text: $deger)
                .multilineTextAlignment(.trailing)
                .autocorrectionDisabled()
                .textInputAutocapitalization(kod ? .never : .words)
                .keyboardType(kod ? .URL : .default)
        }
        .font(.subheadline)
    }
}

/// Derleme bitince sorulan soru. Apple anahtarı yoksa Ad Hoc seçilince önce o istenir.
struct ImzaSorusu: View {
    @ObservedObject var imza: ImzaDeposu
    let sec: (ImzaHesabi?) -> Void
    @State private var acik = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Nasıl imzalansın?").font(.headline)
            Button { if let h = imza.hesap { sec(h) } else { acik = true } } label: { satir("Ad Hoc", "Telefonuna kur, arkadaşlarına yayınla") }.buttonStyle(.borderedProminent)
            Button { sec(nil) } label: { satir("İmzasız", "SideStore ile kurmak için IPA dosyası") }.buttonStyle(.bordered)
        }
        .sheet(isPresented: $acik, onDismiss: { if let h = imza.hesap { sec(h) } }) { ImzaEkrani(depo: imza) }
    }
    private func satir(_ a: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(a).fontWeight(.semibold); Text(b).font(.footnote).opacity(0.85) }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4)
    }
}

/// Alttaki günlük, Derle, Paylaş ve kurma düğmeleri
struct SonucAlani: View {
    @ObservedObject var derleyici: Derleyici
    @ObservedObject var imza: ImzaDeposu
    let ad: String, hazir: Bool, derle: () -> Void
    @StateObject private var kurulum = Kurulum()
    @State private var kurAcik = false
    @State private var arkadasAcik = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if derleyici.durum != .bekliyor {
                ScrollView {
                    Text(derleyici.gunluk)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(derleyici.durum == .hata ? Color.red : .primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: derleyici.durum == .hata ? (derleyici.aciklama.isEmpty ? 180 : 110) : derleyici.gunluk.filter { $0 == "\n" }.count > 1 ? 90 : 40)
            }
            if !derleyici.aciklama.isEmpty { HataAciklamalari(liste: derleyici.aciklama).foregroundStyle(.white).background(Color.zipaMor, in: RoundedRectangle(cornerRadius: 12)) }
            if (derleyici.durum == .imzaBekliyor || derleyici.imzadaTakildi) && derleyici.durum != .calisiyor { ImzaSorusu(imza: imza) { derleyici.imzaSec($0) } }
            HStack(spacing: 12) {
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    derle()
                } label: { Label("Derle", systemImage: "hammer.fill").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
                .disabled(!hazir)
                if let g = derleyici.gunlukDosyasi { ShareLink(item: g) { Label("Günlüğü paylaş", systemImage: "square.and.arrow.up").lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity) }.buttonStyle(.bordered) }
                if case .bitti(let ipa) = derleyici.durum {
                    ShareLink(item: ipa) { Label("Paylaş", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
                }
            }
            .fontWeight(.semibold)
            .controlSize(.large)
            if case .bitti = derleyici.durum, let u = derleyici.kurulacak {
                HStack(spacing: 12) {
                    Button { kurulum.ayarla(u); kurAcik = true } label: { Text("Telefona kur").frame(maxWidth: .infinity) }
                    Button { kurulum.ayarla(u); arkadasAcik = true } label: { Text("Arkadaşına kur").frame(maxWidth: .infinity) }
                }
                .buttonStyle(.bordered)
                .fontWeight(.semibold)
                .controlSize(.large)
            }
        }
        .padding()
        .background(.bar)
        .sheet(isPresented: $kurAcik) { TelefonaKurEkrani(kurulum: kurulum, ad: derleyici.kurulacak?.ad ?? ad) }
        .sheet(isPresented: $arkadasAcik) { if let h = imza.hesap { ArkadasEkrani(kurulum: kurulum, derleyici: derleyici, hesap: h) } }
        .onDisappear { if !kurAcik && !arkadasAcik { kurulum.durdur() } }
    }
}

/// Kod yazma alanı. Klavyenin akıllı tırnakları kodu bozduğu için kapatılır.
struct KodAlani: UIViewRepresentable {
    @Binding var metin: String

    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        v.autocorrectionType = .no; v.autocapitalizationType = .none; v.spellCheckingType = .no
        v.smartQuotesType = .no; v.smartDashesType = .no; v.smartInsertDeleteType = .no
        v.keyboardDismissMode = .interactive
        v.alwaysBounceVertical = true
        v.textContainerInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        v.delegate = context.coordinator
        v.text = metin
        return v
    }
    func updateUIView(_ v: UITextView, context: Context) {
        context.coordinator.metin = $metin
        if v.text != metin { v.text = metin }
    }
    func makeCoordinator() -> Yonetici { Yonetici($metin) }

    final class Yonetici: NSObject, UITextViewDelegate {
        var metin: Binding<String>
        init(_ m: Binding<String>) { metin = m }
        func textViewDidChange(_ v: UITextView) { metin.wrappedValue = v.text }
    }
}
