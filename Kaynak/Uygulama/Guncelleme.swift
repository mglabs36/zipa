import SwiftUI

/// Yeni sürümü denetler ve kurulumu uygulamanın içinden başlatır.
@MainActor
final class Guncelleme: ObservableObject {
    struct Yeni: Decodable, Equatable { let v: String; let not: String }
    @Published var yeni: Yeni?
    @Published var basladi = false
    private var son = Date.distantPast

    static let surum = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    /// Ad Hoc kurulumda imza adımı bu işareti yazar. İşaret yoksa uygulama SideStore ile kurulmuştur.
    private static let adhoc = Bundle.main.object(forInfoDictionaryKey: "ZipaDagitim") as? String == "adhoc"
    private static let dosyalar = "https://raw.githubusercontent.com/mglabs36/zipa/gh-pages"
    private static let depo = "https://github.com/mglabs36/zipa/releases"

    func denetle() async {
        guard Date().timeIntervalSince(son) > 60, let u = URL(string: "\(Self.dosyalar)/surum.json?t=\(Int(Date().timeIntervalSince1970))") else { return }
        son = Date()
        var istek = URLRequest(url: u); istek.cachePolicy = .reloadIgnoringLocalCacheData; istek.timeoutInterval = 15
        guard let (veri, yanit) = try? await URLSession.shared.data(for: istek), (yanit as? HTTPURLResponse)?.statusCode == 200,
              let y = try? JSONDecoder().decode(Yeni.self, from: veri),
              y.v.range(of: #"^\d+\.\d+\.\d+$"#, options: .regularExpression) != nil else { return }
        yeni = y.v.compare(Self.surum, options: .numeric) == .orderedDescending ? y : nil
    }

    func kur() {
        guard let y = yeni else { return }
        let hedef = Self.adhoc ? "\(Self.dosyalar)/kurulum/\(y.v).plist" : "\(Self.depo)/download/v\(y.v)/Zipa-imzasiz.ipa"
        guard let k = hedef.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
              let u = URL(string: Self.adhoc ? "itms-services://?action=download-manifest&url=\(k)" : "sidestore://install?url=\(k)") else { return }
        UIApplication.shared.open(u) { oldu in
            Task { @MainActor in
                if oldu { self.basladi = true } else if let s = URL(string: "\(Self.depo)/latest") { await UIApplication.shared.open(s) }
            }
        }
    }
}

struct GuncellemeKarti: View {
    @ObservedObject var g: Guncelleme

    var body: some View {
        if let y = g.yeni {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Zipa \(y.v) hazır").font(.headline)
                    Spacer()
                    Button("Güncelle") { g.kur() }.buttonStyle(.borderedProminent)
                }
                if !y.not.isEmpty { Text(y.not).font(.footnote).foregroundStyle(.secondary) }
                if g.basladi { Text("Kurulumu onayladıktan sonra ana ekrana dön, güncelleme orada tamamlanır.").font(.footnote) }
            }
            .padding(14)
            .background(Color.zipaTuruncu.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
            .padding([.horizontal, .bottom])
        }
    }
}
