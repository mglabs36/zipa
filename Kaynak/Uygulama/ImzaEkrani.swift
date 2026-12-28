import SwiftUI
import UniformTypeIdentifiers

/// App Store Connect anahtarının bir kez girildiği ekran.
struct ImzaEkrani: View {
    @ObservedObject var depo: ImzaDeposu
    @Environment(\.dismiss) private var kapat
    @State private var p8 = ""
    @State private var dosyaAdi = ""
    @State private var anahtarNo = ""
    @State private var verenNo = ""
    @State private var secici = false
    @State private var calisiyor = false
    @State private var mesaj = ""
    @State private var hata = false

    var body: some View {
        NavigationStack {
            Form {
                if let h = depo.hesap {
                    Section {
                        LabeledContent("Key ID", value: h.anahtarNo)
                        if !mesaj.isEmpty { Text(mesaj).foregroundStyle(hata ? Color.red : .secondary) }
                    } header: { Text("Anahtar hazır") } footer: { Text("Anahtar yalnızca bu telefonun Keychain'inde duruyor.") }
                    Section { NavigationLink("Telefonlar") { TelefonlarEkrani(hesap: h) } } footer: { Text("Ad Hoc uygulamalar yalnızca burada kayıtlı telefonlarda çalışır.") }
                    Section { Button("Anahtarı bu telefondan sil", role: .destructive) { depo.sil(); mesaj = "" } }
                } else {
                    Section {
                        Button { secici = true } label: { Label(dosyaAdi.isEmpty ? ".p8 dosyasını seç" : dosyaAdi, systemImage: dosyaAdi.isEmpty ? "doc.badge.plus" : "checkmark.circle.fill") }
                        TextField("Key ID", text: $anahtarNo).textInputAutocapitalization(.characters).autocorrectionDisabled()
                        TextField("Issuer ID", text: $verenNo).textInputAutocapitalization(.never).autocorrectionDisabled()
                    } footer: {
                        Text("GitHub'a eklediğin anahtarın aynısı. Yalnızca Apple'a bağlanmak için kullanılır ve bu telefonun Keychain'inde saklanır. Zipa, imzaladığın her Bundle ID için Apple hesabında bir uygulama kimliği ve Ad Hoc profili açar.")
                    }
                    Section {
                        Button(action: kaydet) {
                            HStack { Text("Denetle ve kaydet"); if calisiyor { Spacer(); ProgressView() } }
                        }
                        .disabled(calisiyor || p8.isEmpty || anahtarNo.isEmpty || verenNo.isEmpty)
                        if !mesaj.isEmpty { Text(mesaj).foregroundStyle(hata ? Color.red : .secondary) }
                    }
                }
            }
            .navigationTitle("Ad Hoc imza")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button { kapat() } label: { Text(depo.hesap == nil ? "Vazgeç" : "Tamam").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered).controlSize(.large).padding()
            }
            .fileImporter(isPresented: $secici, allowedContentTypes: [.data, .item]) { s in
                guard case .success(let u) = s else { return }
                let izin = u.startAccessingSecurityScopedResource(); defer { if izin { u.stopAccessingSecurityScopedResource() } }
                guard let t = try? String(contentsOf: u, encoding: .utf8), t.contains("PRIVATE KEY") else { goster("Bu dosya bir .p8 anahtarı değil.", true); return }
                p8 = t; dosyaAdi = u.lastPathComponent; mesaj = ""
                // Apple dosyayı AuthKey_XXXXXXXXXX.p8 adıyla verir
                if anahtarNo.isEmpty, let r = dosyaAdi.range(of: #"(?<=AuthKey_)[A-Z0-9]{10}"#, options: .regularExpression) { anahtarNo = String(dosyaAdi[r]) }
            }
        }
        .interactiveDismissDisabled(calisiyor)
    }

    private func goster(_ m: String, _ h: Bool) { mesaj = m; hata = h }
    private func kaydet() {
        calisiyor = true; goster("Apple ile bağlantı deneniyor…", false)
        let (a, b, c) = (p8, anahtarNo.trimmingCharacters(in: .whitespacesAndNewlines), verenNo.trimmingCharacters(in: .whitespacesAndNewlines))
        Task {
            defer { calisiyor = false }
            do {
                let h = try await Task.detached(priority: .userInitiated) { try ImzaHesabi.olustur(p8Metni: a, anahtarNo: b, verenNo: c) }.value
                let ozet = try await AppleBaglantisi(h).denetle()
                try depo.kaydet(h); p8 = ""; dosyaAdi = ""; goster(ozet, false)
            } catch { goster(error.localizedDescription, true) }
        }
    }
}
