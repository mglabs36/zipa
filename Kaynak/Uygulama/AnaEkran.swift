import SwiftUI
import UniformTypeIdentifiers

/// Projeler listesi. Zip buradan eklenir.
struct AnaEkran: View {
    @StateObject private var guncelleme = Guncelleme()
    @StateObject private var imza = ImzaDeposu()
    @StateObject private var depo = ProjeDeposu()
    @Environment(\.scenePhase) private var evre
    @State private var yol: [String] = []
    @State private var seciliyor = false
    @State private var hata = ""
    @State private var silinecek: Proje?

    var body: some View {
        NavigationStack(path: $yol) {
            List {
                Section {
                    if depo.projeler.isEmpty && !depo.aciliyor { Text("Henüz proje yok. Aşağıdan projenin zip dosyasını seç.").foregroundStyle(.secondary) }
                    ForEach(depo.projeler) { p in NavigationLink(value: p.id) { satir(p) } }
                        .onDelete { i in silinecek = i.first.map { depo.projeler[$0] } }
                    if depo.aciliyor { HStack(spacing: 10) { ProgressView(); Text("Proje açılıyor…").foregroundStyle(.secondary) } }
                    if !hata.isEmpty { Text(hata).font(.footnote).foregroundStyle(.red) }
                } header: { Text("Projeler") }
                Section { NavigationLink(value: DenemeEkrani.kimlik) { Label("Deneme kodu", systemImage: "chevron.left.forwardslash.chevron.right") } } footer: { Text("Tek dosyalık kodu yazıp hemen derle.") }
            }
            .safeAreaInset(edge: .top) { GuncellemeKarti(g: guncelleme) }
            .safeAreaInset(edge: .bottom) {
                Button { hata = ""; seciliyor = true } label: { Label("Zip dosyası ekle", systemImage: "doc.zipper").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).fontWeight(.semibold).controlSize(.large).padding().background(.bar).disabled(depo.aciliyor)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text("Zipa").font(.headline)
                        Text(Guncelleme.surum).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationDestination(for: String.self) { k in
                if k == DenemeEkrani.kimlik { DenemeEkrani(imza: imza) }
                else if let p = depo.projeler.first(where: { $0.id == k }) { ProjeEkrani(proje: p, depo: depo, imza: imza) }
            }
            .fileImporter(isPresented: $seciliyor, allowedContentTypes: [.zip]) { s in
                switch s {
                case .success(let u): Task { do { yol = [try await depo.ekle(u)] } catch { hata = error.localizedDescription } }
                case .failure(let h): hata = h.localizedDescription
                }
            }
            .confirmationDialog("\(silinecek?.ad ?? "Proje") silinsin mi?", isPresented: Binding(get: { silinecek != nil }, set: { if !$0 { silinecek = nil } }), titleVisibility: .visible) {
                Button("Projeyi sil", role: .destructive) { if let p = silinecek { depo.sil(p) }; silinecek = nil }
            } message: { Text("Zipa'daki kopyası silinir. Zip dosyan yerinde kalır.") }
            .task(id: evre) { if evre == .active { await guncelleme.denetle() } }
        }
    }

    private func satir(_ p: Proje) -> some View {
        HStack(spacing: 12) {
            Group {
                if let s = p.simge, let r = UIImage(contentsOfFile: s.path)?.preparingThumbnail(of: CGSize(width: 132, height: 132)) { Image(uiImage: r).resizable() }
                else { Image(systemName: "app.dashed").resizable().scaledToFit().padding(8).foregroundStyle(.secondary) }
            }
            .frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) { Text(p.ad); Text(p.kimlik).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
        }
    }
}

/// Tek dosyalık kod denemesi
struct DenemeEkrani: View {
    static let kimlik = "deneme"
    @ObservedObject var imza: ImzaDeposu
    @StateObject private var derleyici = Derleyici()
    @State private var dil = Dil.swift
    @State private var kodlar = Dictionary(uniqueKeysWithValues: Dil.allCases.map { ($0, $0.ornek) })
    @AppStorage("imzali") private var imzali = false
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
                Divider()
                ImzaSecimi(imzali: $imzali, imza: imza)
            }
            .padding(14)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
            .padding([.horizontal, .bottom])
            Picker("Dil", selection: $dil) { ForEach(Dil.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).padding(.horizontal)
            KodAlani(metin: Binding(get: { kodlar[dil] ?? "" }, set: { kodlar[dil] = $0 })).ignoresSafeArea(.container, edges: .horizontal)
            SonucAlani(derleyici: derleyici, hesap: imza.hesap, ad: ad, hazir: hazir) {
                derleyici.basla(.kod(kodlar[dil] ?? "", dil), ad: ad.trimmingCharacters(in: .whitespaces), kimlik: kimlik, hesap: imzali ? imza.hesap : nil)
            }
        }
        .navigationTitle("Deneme kodu")
        .navigationBarTitleDisplayMode(.inline)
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

/// İmzasız ya da Ad Hoc. Ad Hoc ilk kez seçilince Apple anahtarı istenir.
struct ImzaSecimi: View {
    @Binding var imzali: Bool
    @ObservedObject var imza: ImzaDeposu
    @State private var acik = false
    var body: some View {
        HStack(spacing: 12) {
            Text("İmza").foregroundStyle(.secondary)
            Spacer()
            if imza.hesap != nil { Button { acik = true } label: { Image(systemName: "key.fill") }.buttonStyle(.borderless).accessibilityLabel("Apple anahtarı") }
            Picker("İmza", selection: $imzali) {
                Text("İmzasız").tag(false)
                Text("Ad Hoc").tag(true)
            }
            .pickerStyle(.segmented).fixedSize()
        }
        .font(.subheadline)
        .onChange(of: imzali) { yeni in if yeni && imza.hesap == nil { acik = true } }
        .sheet(isPresented: $acik, onDismiss: { if imza.hesap == nil { imzali = false } }) { ImzaEkrani(depo: imza) }
    }
}

/// Alttaki günlük, Derle, Paylaş ve kurma düğmeleri
struct SonucAlani: View {
    @ObservedObject var derleyici: Derleyici
    let hesap: ImzaHesabi?, ad: String, hazir: Bool, derle: () -> Void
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
                .frame(maxHeight: derleyici.durum == .hata ? 180 : derleyici.gunluk.filter { $0 == "\n" }.count > 1 ? 90 : 40)
            }
            HStack(spacing: 12) {
                Button {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    derle()
                } label: { Label("Derle", systemImage: "hammer.fill").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
                .disabled(!hazir)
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
        .sheet(isPresented: $arkadasAcik) { if let h = hesap { ArkadasEkrani(kurulum: kurulum, derleyici: derleyici, hesap: h) } }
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
