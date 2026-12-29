import SwiftUI
import UniformTypeIdentifiers

/// APK imza anahtarını Keychain'de saklar. iPhone'un şifreli yedeğine girer ki telefon değişince kaybolmasın.
@MainActor
final class ApkAnahtarDeposu: ObservableObject {
    static let ortak = ApkAnahtarDeposu()
    @Published private(set) var anahtar: ApkAnahtari?
    /// Yedeği alınan anahtarın parmak izi
    @Published private(set) var yedekli = UserDefaults.standard.string(forKey: "apkyedek")
    var yedekVar: Bool { anahtar != nil && anahtar?.parmakIzi == yedekli }
    private static var sorgu: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.mglabs.zipa.apk", kSecAttrAccount as String: "imza"] }

    /// Anahtar var ama şu an okunamıyorsa yenisi üretilmemeli
    private func oku() throws {
        guard anahtar == nil else { return }
        var q = Self.sorgu; q[kSecReturnData as String] = true
        var o: CFTypeRef?; let s = SecItemCopyMatching(q as CFDictionary, &o)
        if s == errSecItemNotFound { return }
        guard s == errSecSuccess, let d = o as? Data, let a = try? JSONDecoder().decode(ApkAnahtari.self, from: d) else { throw Sorun("APK imza anahtarı Keychain'den okunamadı (\(s)). Telefonun kilidini açıp yeniden dene.") }
        anahtar = a
    }
    private init() { try? oku() }
    /// Varsa saklananı verir, yoksa bir kez üretir
    func al() async throws -> ApkAnahtari {
        try oku(); if let anahtar { return anahtar }
        let a = try await Task.detached(priority: .userInitiated) { try ApkAnahtari.uret() }.value
        try oku(); if let anahtar { return anahtar }
        try kaydet(a); return a
    }
    func kaydet(_ a: ApkAnahtari) throws {
        let v: [String: Any] = [kSecValueData as String: try JSONEncoder().encode(a), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        var s = SecItemUpdate(Self.sorgu as CFDictionary, v as CFDictionary)
        if s == errSecItemNotFound { s = SecItemAdd(Self.sorgu.merging(v) { $1 } as CFDictionary, nil) }
        guard s == errSecSuccess else { throw Sorun("Anahtar Keychain'e kaydedilemedi (\(s)).") }
        anahtar = a
    }
    func yedeklendi() { yedekli = anahtar?.parmakIzi; UserDefaults.standard.set(yedekli, forKey: "apkyedek") }
}

struct ApkAnahtarEkrani: View {
    @ObservedObject var depo = ApkAnahtarDeposu.ortak
    @Environment(\.dismiss) private var kapat
    @State private var parola = ""
    @State private var parola2 = ""
    @State private var yedek: URL?
    @State private var calisiyor = false
    @State private var secici = false
    @State private var gelen: Data?
    @State private var gelenParola = ""
    @State private var degissin: ApkAnahtari?
    @State private var mesaj = ""
    @State private var hata = false

    var body: some View {
        NavigationStack {
            Form {
                durumBolumu
                if depo.anahtar != nil { yedekBolumu }
                geriBolumu
            }
            .navigationTitle("APK imza anahtarı").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { kapat() } } }
            .fileImporter(isPresented: $secici, allowedContentTypes: [.json, .data]) { s in
                guard case .success(let u) = s else { return }
                let izin = u.startAccessingSecurityScopedResource(); defer { if izin { u.stopAccessingSecurityScopedResource() } }
                gelenParola = ""; mesaj = ""; gelen = try? Data(contentsOf: u); if gelen == nil { goster("Dosya okunamadı.", true) }
            }
            .confirmationDialog("Şimdiki anahtarın yerine geçsin mi?", isPresented: Binding(get: { degissin != nil }, set: { if !$0 { degissin = nil } }), titleVisibility: .visible, presenting: degissin) { a in
                Button("Yedekteki anahtarı kullan", role: .destructive) { koy(a) }
            } message: { _ in Text("Şimdiki anahtarla kurduğun Android uygulamaları artık güncellenemez. Yedeği yoksa bu geri alınamaz.") }
            .onDisappear { if let yedek { try? FileManager.default.removeItem(at: yedek) } }
        }
        .interactiveDismissDisabled(calisiyor)
    }
    private var durumBolumu: some View {
        Section {
            Label(depo.anahtar == nil ? "Henüz anahtar yok" : depo.yedekVar ? "Yedeği alındı" : "Yedeği alınmadı", systemImage: depo.anahtar == nil ? "key" : depo.yedekVar ? "checkmark.shield.fill" : "exclamationmark.shield.fill").foregroundStyle(depo.anahtar == nil ? Color.secondary : depo.yedekVar ? .green : .orange)
            if !mesaj.isEmpty { Text(mesaj).font(.subheadline).foregroundStyle(hata ? Color.red : .secondary) }
        } footer: { Text(depo.anahtar == nil ? "İlk APK'nı derlediğinde anahtar kendiliğinden üretilir. Para ya da hesap gerekmez." : "Bütün Android uygulamaların bu anahtarla imzalanır. Kaybolursa kurulu uygulamalara güncelleme gönderemezsin, silip yeniden kurmak gerekir.") }
    }
    private var yedekBolumu: some View {
        Section {
            SecureField("Yedek parolası", text: $parola).textContentType(.newPassword)
            SecureField("Parolayı yinele", text: $parola2).textContentType(.newPassword)
            Button { yedekle() } label: { HStack { Text("Yedek dosyası hazırla"); if calisiyor { Spacer(); ProgressView() } } }.disabled(calisiyor || parola.count < 8 || parola != parola2)
            if let yedek { ShareLink(item: yedek) { Label("Yedeği kaydet", systemImage: "square.and.arrow.up").fontWeight(.semibold) } }
        } header: { Text("Yedek al") } footer: { Text(!parola2.isEmpty && parola != parola2 ? "Parolalar aynı değil." : "En az 8 karakter. Parolayı unutursan yedek açılamaz. Dosyayı iCloud Drive gibi telefonun dışında bir yere kaydet.") }
    }
    private var geriBolumu: some View {
        Section {
            Button { secici = true } label: { Label(gelen == nil ? "Yedek dosyasını seç" : "Dosya seçildi", systemImage: gelen == nil ? "doc.badge.plus" : "checkmark.circle.fill") }
            if gelen != nil {
                SecureField("Yedeğin parolası", text: $gelenParola)
                Button("Geri yükle") { geriYukle() }.disabled(calisiyor || gelenParola.isEmpty)
            }
        } header: { Text("Yedekten geri yükle") } footer: { Text("Yeni telefona geçtiğinde ya da Zipa'yı silip yeniden kurduğunda kullan.") }
    }
    private func goster(_ m: String, _ h: Bool) { mesaj = m; hata = h }
    private func yedekle() {
        guard let a = depo.anahtar else { return }
        let p = parola; calisiyor = true
        Task {
            defer { calisiyor = false }
            do {
                let v = try await Task.detached(priority: .userInitiated) { try a.yedekle(p) }.value, u = FileManager.default.temporaryDirectory.appendingPathComponent("zipa-apk-anahtari.json")
                try v.write(to: u, options: [.atomic, .completeFileProtection]); yedek = u; parola = ""; parola2 = ""; depo.yedeklendi(); goster("Yedek hazır. Şimdi aşağıdan kaydet.", false)
            } catch { goster(error.localizedDescription, true) }
        }
    }
    private func geriYukle() {
        guard let v = gelen else { return }
        let p = gelenParola; calisiyor = true
        Task {
            defer { calisiyor = false }
            do {
                let a = try await Task.detached(priority: .userInitiated) { try ApkAnahtari.yedekten(v, p) }.value
                if let e = depo.anahtar, e != a { degissin = a } else { koy(a) }
            } catch { goster(error.localizedDescription, true) }
        }
    }
    private func koy(_ a: ApkAnahtari) {
        do { try depo.kaydet(a); depo.yedeklendi(); gelen = nil; gelenParola = ""; goster("Anahtar geri yüklendi.", false) } catch { goster(error.localizedDescription, true) }
    }
}
