import SwiftUI

/// Mac'te derlemenin bir kez yapılan ayarı
struct MacEkrani: View {
    @ObservedObject var depo: MacDeposu
    @Environment(\.dismiss) private var kapat
    @State private var ad = ""
    @State private var jeton = ""
    @State private var anahtar = MacKilidi.yeniAnahtar()
    @State private var kopyalandi = false
    @State private var calisiyor = false
    @State private var mesaj = ""

    /// Yalnızca kullanıcı adı yazılırsa deponun adı zipa-derle sayılır
    private var temizAd: String { let a = ad.trimmingCharacters(in: .whitespacesAndNewlines); return a.isEmpty || a.contains("/") ? a : a + "/zipa-derle" }
    private var sahip: String { String(temizAd.split(separator: "/").first ?? "") }

    var body: some View {
        NavigationStack {
            Form {
                if let h = depo.hesap {
                    Section { LabeledContent("Depo", value: h.depo) } header: { Text("Hazır") } footer: { Text("Apple modülü kullanan projeler GitHub'daki Mac'te, APK'lar GitHub'daki Linux makinesinde derlenir. Projen kilitli gider, imza telefonunda atılır.") }
                    Section { Button("Bağlantıyı kaldır", role: .destructive) { ad = h.depo; depo.sil(); anahtar = MacKilidi.yeniAnahtar(); kopyalandi = false; mesaj = "" } }
                } else {
                    Section {
                        TextField("GitHub kullanıcı adın", text: $ad).textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        if !temizAd.isEmpty { LabeledContent("Depo", value: temizAd) }
                        if sahip.lowercased() != "mglabs36" {
                            Link(destination: URL(string: "https://github.com/mglabs36/zipa-derle/fork")!) { Label("Depoyu hesabına kopyala", systemImage: "arrow.triangle.branch") }
                            if !temizAd.isEmpty, let u = URL(string: "https://github.com/\(temizAd)/actions") { Link(destination: u) { Label("Actions'a izin ver", systemImage: "play.circle") } }
                        }
                    } header: { Text("Derleme deposu") } footer: { if sahip.lowercased() != "mglabs36" { Text("İlk kez kuruyorsan önce depoyu hesabına kopyala (**Create fork**). Sonra kopyanın Actions sayfasında iş akışlarını aç, yoksa derleme başlamaz.") } }
                    Section {
                        Button {
                            UIPasteboard.general.setItems([["public.utf8-plain-text": anahtar.base64EncodedString()]], options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(600)]); kopyalandi = true
                        } label: { Label(kopyalandi ? "Kopyalandı" : "Kilit anahtarını kopyala", systemImage: kopyalandi ? "checkmark" : "doc.on.doc") }
                        if !temizAd.isEmpty, let u = URL(string: "https://github.com/\(temizAd)/settings/secrets/actions/new") { Link(destination: u) { Label("GitHub'da ekle", systemImage: "arrow.up.right.square") } }
                    } header: { Text("1. Kilit anahtarı") } footer: { Text("Name alanına **ZIPA_ANAHTAR** yaz, Secret alanına yapıştır, **Add secret**'a bas.") }
                    Section {
                        if let u = URL(string: "https://github.com/settings/personal-access-tokens/new?name=Zipa&target_name=\(sahip)&expires_in=365&contents=write") { Link(destination: u) { Label("Erişim anahtarı oluştur", systemImage: "arrow.up.right.square") } }
                        SecureField("github_pat_… yapıştır", text: $jeton).textInputAutocapitalization(.never).autocorrectionDisabled()
                    } header: { Text("2. Erişim anahtarı") } footer: { Text("**Only select repositories** altında yalnızca bu depoyu seç. Permissions'ta **Contents: Read and write** olsun.") }
                    Section {
                        Button(action: kaydet) { HStack { Text("Denetle ve kaydet"); if calisiyor { Spacer(); ProgressView() } } }.disabled(calisiyor || jeton.isEmpty || !temizAd.contains("/"))
                        if !mesaj.isEmpty { Text(mesaj).foregroundStyle(.red) }
                    } footer: { Text("İkisi de yalnızca bu telefonun Keychain'inde saklanır.") }
                }
            }
            .navigationTitle("GitHub'da derleme")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) { AltDugme(depo.hesap == nil ? "Vazgeç" : "Tamam") { kapat() } }
        }
        .interactiveDismissDisabled(calisiyor || kopyalandi)
    }
    private func kaydet() {
        calisiyor = true; mesaj = ""
        let h = MacHesabi(depo: temizAd, jeton: jeton.trimmingCharacters(in: .whitespacesAndNewlines), anahtar: anahtar)
        Task {
            defer { calisiyor = false }
            do { try await MacBaglantisi(h).denetle(); try depo.kaydet(h); jeton = "" } catch { mesaj = error.localizedDescription }
        }
    }
}
