import SwiftUI

struct AnaEkran: View {
    @StateObject private var derleyici = Derleyici()
    @StateObject private var guncelleme = Guncelleme()
    @Environment(\.scenePhase) private var evre
    @State private var dil = Dil.swift
    @State private var kodlar = Dictionary(uniqueKeysWithValues: Dil.allCases.map { ($0, $0.ornek) })
    @StateObject private var imza = ImzaDeposu()
    @State private var imzaAcik = false
    @StateObject private var kurulum = Kurulum()
    @State private var kurAcik = false
    @State private var arkadasAcik = false
    @AppStorage("imzali") private var imzali = false
    @AppStorage("ad") private var ad = "İlk Uygulamam"
    @AppStorage("kimlik") private var kimlik = "com.mglabs.zipa.deneme"

    private var hazir: Bool {
        derleyici.durum != .calisiyor && !ad.trimmingCharacters(in: .whitespaces).isEmpty && Derleyici.kimlikGecerli(kimlik)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                GuncellemeKarti(g: guncelleme)
                VStack(spacing: 10) {
                    alan("Uygulama adı", $ad)
                    Divider()
                    alan("Bundle ID", $kimlik, kod: true)
                    Divider()
                    HStack(spacing: 12) {
                        Text("İmza").foregroundStyle(.secondary)
                        Spacer()
                        if imza.hesap != nil {
                            Button { imzaAcik = true } label: { Image(systemName: "key.fill") }.accessibilityLabel("Apple anahtarı")
                        }
                        Picker("İmza", selection: $imzali) {
                            Text("İmzasız").tag(false)
                            Text("Ad Hoc").tag(true)
                        }
                        .pickerStyle(.segmented).fixedSize()
                    }
                    .font(.subheadline)
                }
                .padding(14)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                .padding([.horizontal, .bottom])
                Picker("Dil", selection: $dil) { ForEach(Dil.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).padding(.horizontal)
                KodAlani(metin: Binding(get: { kodlar[dil] ?? "" }, set: { kodlar[dil] = $0 })).ignoresSafeArea(.container, edges: .horizontal)
                sonuc
            }
            .navigationTitle("Zipa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text("Zipa").font(.headline)
                        Text(Guncelleme.surum).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            .onChange(of: imzali) { yeni in if yeni && imza.hesap == nil { imzaAcik = true } }
            .sheet(isPresented: $imzaAcik, onDismiss: { if imza.hesap == nil { imzali = false } }) { ImzaEkrani(depo: imza) }
            .sheet(isPresented: $kurAcik) { TelefonaKurEkrani(kurulum: kurulum, ad: derleyici.kurulacak?.ad ?? ad) }
            .sheet(isPresented: $arkadasAcik) { if let h = imza.hesap { ArkadasEkrani(kurulum: kurulum, derleyici: derleyici, hesap: h) } }
            .task(id: evre) { if evre == .active { await guncelleme.denetle() } }
        }
    }

    private func derle() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        derleyici.basla(kod: kodlar[dil] ?? "", dil: dil, ad: ad.trimmingCharacters(in: .whitespaces), kimlik: kimlik, hesap: imzali ? imza.hesap : nil)
    }

    private func alan(_ baslik: String, _ deger: Binding<String>, kod: Bool = false) -> some View {
        HStack {
            Text(baslik).foregroundStyle(.secondary)
            TextField(baslik, text: deger)
                .multilineTextAlignment(.trailing)
                .autocorrectionDisabled()
                .textInputAutocapitalization(kod ? .never : .words)
                .keyboardType(kod ? .URL : .default)
        }
        .font(.subheadline)
    }

    private var sonuc: some View {
        VStack(alignment: .leading, spacing: 12) {
            if derleyici.durum != .bekliyor {
                ScrollView {
                    Text(derleyici.gunluk)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(derleyici.durum == .hata ? Color.red : .primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: derleyici.durum == .hata ? 180 : 40)
            }
            HStack(spacing: 12) {
                Button(action: derle) {
                    Label("Derle", systemImage: "hammer.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!hazir)
                if case .bitti(let ipa) = derleyici.durum { paylas(ipa) }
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
    }

    private func paylas(_ ipa: URL) -> some View {
        ShareLink(item: ipa) { Label("Paylaş", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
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
