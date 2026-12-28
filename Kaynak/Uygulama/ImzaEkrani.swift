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
                    TelefonlarBolumu(hesap: h)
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

/// Apple hesabındaki telefonlar ve arkadaş telefonu ekleme.
struct TelefonlarBolumu: View {
    let hesap: ImzaHesabi
    @State private var liste: [AppleBaglantisi.Telefon] = []
    @State private var ad = ""
    @State private var udid = ""
    @State private var calisiyor = false
    @State private var mesaj = ""
    @State private var hata = false

    var body: some View {
        Section {
            ForEach(liste) { t in
                LabeledContent {
                    Text(t.durum == "ENABLED" ? "…" + t.udid.suffix(4) : t.durum == "DISABLED" ? "Kapalı" : "Apple onayı bekleniyor")
                } label: { Text(t.ad) }
            }
            if liste.isEmpty && calisiyor { ProgressView() }
        } header: { Text("Telefonlar") } footer: { Text("Ad Hoc imzalı uygulamalar bu telefonlarda çalışır.") }
        .task { await yenile() }

        Section {
            TextField("Ad (ör. Ahmet)", text: $ad).autocorrectionDisabled()
            TextField("UDID", text: $udid).font(.system(.body, design: .monospaced)).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button(action: ekle) { HStack { Text("Telefonu ekle"); if calisiyor { Spacer(); ProgressView() } } }
                .disabled(calisiyor || udid.isEmpty || ad.trimmingCharacters(in: .whitespaces).isEmpty)
            if !mesaj.isEmpty { Text(mesaj).foregroundStyle(hata ? Color.red : .secondary) }
        } header: { Text("Arkadaş telefonu ekle") } footer: { Text("Apple bir üyelik yılında en fazla 100 iPhone kaydettirir. Eklenen telefon o yıl içinde yer açmak için silinemez.") }
    }

    private func yenile() async {
        calisiyor = true; defer { calisiyor = false }
        do { liste = try await AppleBaglantisi(hesap).telefonListesi() } catch is CancellationError {} catch { mesaj = error.localizedDescription; hata = true }
    }
    private func ekle() {
        guard let u = AppleBaglantisi.udidDuzelt(udid) else { mesaj = "UDID eksik ya da hatalı. 00000000-0000000000000000 biçiminde olmalı."; hata = true; return }
        let a = ad.trimmingCharacters(in: .whitespaces)
        calisiyor = true; mesaj = ""
        Task {
            do {
                mesaj = try await AppleBaglantisi(hesap).telefonEkle(ad: a, udid: u); hata = false; ad = ""; udid = ""
                await yenile()
            } catch { mesaj = error.localizedDescription; hata = true; calisiyor = false }
        }
    }
}
