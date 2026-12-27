import SwiftUI

struct AnaEkran: View {
    @StateObject private var derleyici = Derleyici()
    @State private var kod = Self.ornek
    @AppStorage("ad") private var ad = "İlk Uygulamam"
    @AppStorage("kimlik") private var kimlik = "com.mglabs.zipa.deneme"

    private static var ornek: String {
        Bundle.main.url(forResource: "ornek", withExtension: "m", subdirectory: "MiniSDK").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }
    private var hazir: Bool {
        derleyici.durum != .calisiyor && !ad.trimmingCharacters(in: .whitespaces).isEmpty && Derleyici.kimlikGecerli(kimlik)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 10) {
                    alan("Uygulama adı", $ad)
                    Divider()
                    alan("Bundle ID", $kimlik, kod: true)
                }
                .padding(14)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                .padding([.horizontal, .bottom])
                KodAlani(metin: $kod).ignoresSafeArea(.container, edges: .horizontal)
                sonuc
            }
            .navigationTitle("Zipa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Derle") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        derleyici.basla(kod: kod, ad: ad.trimmingCharacters(in: .whitespaces), kimlik: kimlik)
                    }
                    .fontWeight(.semibold)
                    .disabled(!hazir)
                }
            }
        }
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

    @ViewBuilder private var sonuc: some View {
        if derleyici.durum != .bekliyor {
            VStack(alignment: .leading, spacing: 12) {
                ScrollView {
                    Text(derleyici.gunluk)
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(derleyici.durum == .hata ? Color.red : .primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: derleyici.durum == .hata ? 180 : 60)
                if derleyici.durum == .calisiyor { ProgressView().frame(maxWidth: .infinity) }
                if case .bitti(let ipa) = derleyici.durum {
                    ShareLink(item: ipa) {
                        Label("IPA'yı paylaş", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }
            .padding()
            .background(.bar)
        }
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
