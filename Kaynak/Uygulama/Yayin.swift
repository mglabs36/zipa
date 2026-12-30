import SwiftUI

/// Yayındaki bir uygulama. Aynı bilgiyi kurulum sayfası ve uygulamanın içindeki "Güncelleme var" bildirimi de okur.
struct Yayin: Codable, Identifiable, Equatable {
    var ad: String, kimlik: String, surum: String, yayin: Int, not: String, kur: String, simge: String?
    /// Yalnızca Android: sürüm numarası, APK'nın adresi, boyu, özeti ve imza anahtarının parmak izi
    var kod: Int?, apk: String?, boy: Int?, ozet: String?, imza: String?
    var android: Bool { kod != nil }
    var id: String { kimlik + (android ? Proje.apkEki : "") }
    /// Yayının durduğu depo, dosyasının adresinden okunur
    var depo: String { (URL(string: apk ?? kur)?.pathComponents ?? []).dropFirst().prefix(2).joined(separator: "/") }
    var baglanti: URL { URL(string: "https://mglabs36.github.io/zipa/kur/#" + (depo.isEmpty || depo.lowercased() == "mglabs36/zipa-derle" ? "" : depo + "/") + kimlik)! }
    var tarih: Date { Date(timeIntervalSince1970: TimeInterval(yayin)) }
}

/// Bitmiş uygulamayı yayınlama
struct YayinlaEkrani: View {
    let uygulama: KurulacakUygulama, hesap: MacHesabi
    let bitti: (Yayin) -> Void
    @Environment(\.dismiss) private var kapat
    @State private var not = ""
    @State private var ilerleme: Double?
    @State private var sonuc: Yayin?
    @State private var hata = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        UygulamaSimgesi(dosya: uygulama.simge, boy: 56)
                        VStack(alignment: .leading, spacing: 2) { Text(uygulama.ad).font(.headline); Text("Sürüm \(uygulama.surum)").font(.subheadline).foregroundStyle(.secondary) }
                    }
                }
                if let y = sonuc {
                    Section {
                        Label("Yayınlandı", systemImage: "checkmark.circle.fill").foregroundStyle(.green).fontWeight(.semibold)
                        ShareLink(item: y.baglanti) { Label("Bağlantıyı gönder", systemImage: "paperplane.fill") }
                        Button { UIPasteboard.general.url = y.baglanti } label: { Label("Bağlantıyı kopyala", systemImage: "doc.on.doc") }
                    } footer: { Text("Bağlantı sonraki sürümlerde de aynı kalır. Yeni sürümün görünmesi birkaç dakika sürebilir." + (y.android ? " Bağlantıyı Android telefonda aç." : "")) }
                } else {
                    Section { TextField("Bu sürümde ne yeni?", text: $not, axis: .vertical).lineLimit(3...8).disabled(ilerleme != nil) } footer: { Text("Güncelleme sorusunda ve kurulum sayfasında görünür. Boş bırakabilirsin.") }
                    Section {
                        if let i = ilerleme { ProgressView(value: i) { Text(i < 0.95 ? "Yükleniyor…" : "Tamamlanıyor…").font(.subheadline) } }
                        if !hata.isEmpty { Text(hata).foregroundStyle(.red) }
                    } footer: { Text(uygulama.kod != nil ? "Kodun yüklenmez. Uygulama dosyası ve adı bağlantıyı bilen herkese açık olur, Android telefonu olan herkes kurabilir." : "Kodun yüklenmez. Uygulama dosyası, adı ve içindeki kayıtlı telefon UDID'leri bağlantıyı bilen herkese açık olur. Yalnızca kayıtlı telefonlar kurabilir.") }
                }
            }
            .navigationTitle("Yayınla")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    if sonuc == nil { Button(action: yayinla) { Text("Yayınla").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).disabled(ilerleme != nil) }
                    Button { kapat() } label: { Text(sonuc == nil ? "Vazgeç" : "Tamam").frame(maxWidth: .infinity) }.buttonStyle(.bordered).disabled(ilerleme != nil)
                }
                .fontWeight(.semibold).controlSize(.large).padding().background(.bar)
            }
        }
        .interactiveDismissDisabled(ilerleme != nil)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
    private func yayinla() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        ilerleme = 0; hata = ""
        Task {
            do { sonuc = try await MacBaglantisi(hesap).yayinla(uygulama, not: not.trimmingCharacters(in: .whitespacesAndNewlines)) { i in ilerleme = i }; if let s = sonuc { bitti(s) } } catch { hata = error.localizedDescription }
            ilerleme = nil
        }
    }
}

/// Yayındaki uygulamaların listesi
struct YayinlarEkrani: View {
    @ObservedObject var mac: MacDeposu
    @State private var liste: [Yayin]?
    @State private var hata = ""
    @State private var kaldirilacak: Yayin?

    var body: some View {
        NavigationStack {
            List {
                if !hata.isEmpty { Text(hata).foregroundStyle(.red) }
                if mac.hesap == nil { Text("Yayınlamak için önce Ayarlar'dan GitHub'da derlemeyi ayarla. Yayınlar aynı depoda durur.").foregroundStyle(.secondary) }
                else if let liste {
                    if liste.isEmpty { Text("Henüz yayın yok. Bir projeyi derle, sonra Yayınla'ya bas.").foregroundStyle(.secondary) }
                    ForEach(liste) { y in
                        HStack(spacing: 14) {
                            UygulamaSimgesi(dosya: nil, veri: y.simge.flatMap { Data(base64Encoded: $0) })
                            VStack(alignment: .leading, spacing: 2) {
                                Text(y.ad + (y.android ? " (Android)" : ""))
                                Text("Sürüm \(y.surum), \(y.tarih.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Menu {
                                ShareLink(item: y.baglanti) { Label("Bağlantıyı gönder", systemImage: "paperplane") }
                                Button { UIPasteboard.general.url = y.baglanti } label: { Label("Bağlantıyı kopyala", systemImage: "doc.on.doc") }
                                Button(role: .destructive) { kaldirilacak = y } label: { Label("Yayından kaldır", systemImage: "trash") }
                            } label: { Image(systemName: "ellipsis.circle").font(.title3).frame(width: 44, height: 44) }.accessibilityLabel("\(y.ad) seçenekleri")
                        }
                    }
                } else if hata.isEmpty { HStack(spacing: 10) { ProgressView(); Text("Yayınlar alınıyor…").foregroundStyle(.secondary) } }
            }
            .navigationTitle("Yayınlar")
            .refreshable { await yenile() }
            .task(id: mac.hesap) { await yenile() }
            .confirmationDialog("\(kaldirilacak?.ad ?? "")\(kaldirilacak?.android == true ? " (Android)" : "") yayından kalksın mı?", isPresented: Binding(get: { kaldirilacak != nil }, set: { if !$0 { kaldirilacak = nil } }), titleVisibility: .visible, presenting: kaldirilacak) { y in
                Button("Yayından kaldır", role: .destructive) {
                    guard let h = mac.hesap else { return }
                    Task { do { try await MacBaglantisi(h).yayindanKaldir(y); liste?.removeAll { $0.id == y.id } } catch { hata = error.localizedDescription } }
                }
            } message: { _ in Text("Bağlantı çalışmaz olur, güncelleme de gitmez. Telefonlarda kurulu olanlar durur.") }
        }
    }
    private func yenile() async {
        guard let h = mac.hesap else { liste = nil; return }
        do { liste = try await MacBaglantisi(h).yayinlar(); hata = "" } catch is CancellationError {} catch let e as URLError where e.code == .cancelled {} catch { hata = error.localizedDescription }
    }
}
