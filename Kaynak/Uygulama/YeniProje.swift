import SwiftUI

/// Zipa'nın içinde sıfırdan başlanan projeler
enum Sablon: String, CaseIterable, Identifiable {
    case swiftui, basit, web
    var id: String { rawValue }
    var ad: String { switch self { case .swiftui: return "SwiftUI uygulaması"; case .basit: return "Basit Swift uygulaması"; case .web: return "Web sayfası" } }
    var aciklama: String {
        switch self {
        case .swiftui: return "Apple'ın bütün özellikleri. GitHub'daki Mac'te derlenir."
        case .basit: return "Bu telefonda birkaç saniyede derlenir, özellikleri sınırlıdır."
        case .web: return "HTML, CSS ve JavaScript. GitHub'daki Mac'te uygulamaya çevrilir."
        }
    }
    var simge: String { switch self { case .swiftui: return "swift"; case .basit: return "bolt.fill"; case .web: return "globe" } }

    func dosyalar(ad: String, kimlik: String) -> [String: String] {
        let y = ad.replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "\"", with: "")
        let proje = """
        name: Uygulama
        options:
          deploymentTarget: { iOS: "16.0" }
        targets:
          Uygulama:
            type: application
            platform: iOS
            sources: [Kaynak]
            settings:
              base:
                PRODUCT_BUNDLE_IDENTIFIER: \(kimlik)
                INFOPLIST_KEY_CFBundleDisplayName: "\(y)"
                MARKETING_VERSION: "1.0"
                CURRENT_PROJECT_VERSION: "1"
                GENERATE_INFOPLIST_FILE: YES
                INFOPLIST_KEY_UILaunchScreen_Generation: YES
                INFOPLIST_KEY_UIApplicationSceneManifest_Generation: YES
                INFOPLIST_KEY_UISupportedInterfaceOrientations: UIInterfaceOrientationPortrait
                SWIFT_VERSION: "5.0"
                TARGETED_DEVICE_FAMILY: "1"

        """
        switch self {
        case .swiftui:
            return ["project.yml": proje, "Kaynak/Uygulama.swift": """
            import SwiftUI

            @main
            struct Uygulama: App {
                var body: some Scene {
                    WindowGroup { AnaEkran() }
                }
            }

            """, "Kaynak/AnaEkran.swift": """
            import SwiftUI

            struct AnaEkran: View {
                @State private var sayi = 0

                var body: some View {
                    VStack(spacing: 24) {
                        Text("\(y)").font(.largeTitle.bold())
                        Text("\\(sayi)").font(.system(size: 80, weight: .heavy, design: .rounded))
                        Button("Artır") { sayi += 1 }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                    }
                    .padding()
                }
            }

            """]
        case .basit: return ["project.yml": proje, "Kaynak/Uygulama.swift": Dil.swift.ornek]
        case .web:
            return ["index.html": """
            <!doctype html>
            <html lang="tr">
            <head>
              <meta charset="utf-8">
              <meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
              <title>\(y.replacingOccurrences(of: "<", with: "&lt;"))</title>
              <link rel="stylesheet" href="stil.css">
            </head>
            <body>
              <h1>\(y.replacingOccurrences(of: "<", with: "&lt;"))</h1>
              <p id="sayi">0</p>
              <button id="artir">Artır</button>
              <script src="uygulama.js"></script>
            </body>
            </html>

            """, "stil.css": """
            body { font: 18px -apple-system, sans-serif; text-align: center; padding: 20vh 24px 0; }
            #sayi { font-size: 80px; font-weight: 800; margin: 16px 0; }
            button { font: inherit; font-weight: 600; padding: 14px 32px; border: 0; border-radius: 14px; background: #db5e0f; color: #fff; }
            @media (prefers-color-scheme: dark) { body { background: #000; color: #fff; } }

            """, "uygulama.js": """
            let sayi = Number(localStorage.getItem('sayi') || 0);
            const goster = () => { document.getElementById('sayi').textContent = sayi; };
            document.getElementById('artir').onclick = () => { sayi++; localStorage.setItem('sayi', sayi); goster(); };
            goster();

            """]
        }
    }
}

struct YeniProjeEkrani: View {
    @ObservedObject var depo: ProjeDeposu
    @Environment(\.dismiss) private var kapat
    @State private var ad = ""
    @State private var kimlik = ""
    @State private var elle = false
    @State private var sablon = Sablon.swiftui
    @State private var hata = ""
    @State private var calisiyor = false
    private var temiz: String { ad.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AyarAlani("Uygulama adı", $ad)
                    AyarAlani("Bundle ID", Binding(get: { kimlik }, set: { if $0 != kimlik { kimlik = $0; elle = true } }), kod: true)
                } footer: { Text("Bundle ID uygulamanın kimliğidir. İlk kurulumdan sonra değiştirme.") }
                Section("Neyle başlansın?") {
                    ForEach(Sablon.allCases) { s in
                        Button { sablon = s } label: {
                            HStack(spacing: 14) {
                                Image(systemName: s.simge).font(.title3).frame(width: 28).foregroundStyle(Color.zipaTuruncu)
                                VStack(alignment: .leading, spacing: 2) { Text(s.ad).foregroundStyle(Color.primary); Text(s.aciklama).font(.caption).foregroundStyle(.secondary) }
                                Spacer(); if sablon == s { Image(systemName: "checkmark").fontWeight(.semibold) }
                            }
                        }
                        .accessibilityAddTraits(sablon == s ? .isSelected : [])
                    }
                }
                if !hata.isEmpty { Text(hata).foregroundStyle(.red) }
            }
            .navigationTitle("Yeni proje").navigationBarTitleDisplayMode(.inline)
            .onChange(of: ad) { a in if !elle { kimlik = a.trimmingCharacters(in: .whitespaces).isEmpty ? "" : ProjeBilgi.kimlikOner(a) } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { kapat() } }
                ToolbarItem(placement: .confirmationAction) { Button("Oluştur", action: olustur).disabled(calisiyor || temiz.isEmpty || !Derleyici.kimlikGecerli(kimlik)) }
            }
        }
    }
    private func olustur() {
        if Yetkiler.zipaninKimligi(kimlik) || depo.projeler.contains(where: { $0.kimlik.lowercased() == kimlik.lowercased() }) { hata = "Bu Bundle ID başka bir projende kullanılıyor."; return }
        calisiyor = true; hata = ""
        Task { defer { calisiyor = false }; do { try await depo.olustur(sablon, ad: temiz, kimlik: kimlik); kapat() } catch { hata = error.localizedDescription } }
    }
}
