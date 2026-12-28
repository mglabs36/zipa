import Foundation

/// Yazılan kodu ekrandan çıkınca da Zipa kapanınca da korur.
@MainActor
final class DenemeKodu: ObservableObject {
    static let ortak = DenemeKodu()
    @Published private(set) var kodlar: [Dil: String]
    @Published private(set) var hata = ""
    private let ornekler: [Dil: String]
    private var bekleyen: Set<Dil> = []
    private var gorev: Task<Void, Never>?

    private init() {
        let o = Dictionary(uniqueKeysWithValues: Dil.allCases.map { ($0, $0.ornek) })
        ornekler = o; kodlar = Dictionary(uniqueKeysWithValues: Dil.allCases.map { ($0, Self.dosya($0, o[$0] ?? "").oku()) })
    }
    private static func dosya(_ d: Dil, _ ornek: String) -> KodDosyasi {
        KodDosyasi(klasor: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("deneme", isDirectory: true), uzanti: d.uzanti, ornek: ornek)
    }

    func degistir(_ d: Dil, _ kod: String) {
        guard kodlar[d] != kod else { return }
        kodlar[d] = kod; bekleyen.insert(d); gorev?.cancel()
        gorev = Task { // her harfte değil, yazmaya kısa ara verilince kaydeder
            try? await Task.sleep(nanoseconds: 500_000_000)
            if !Task.isCancelled { kaydet() }
        }
    }
    func kaydet() {
        gorev?.cancel()
        for d in bekleyen {
            do { try Self.dosya(d, ornekler[d] ?? "").yaz(kodlar[d] ?? ""); bekleyen.remove(d); hata = "" } catch { hata = "Kod kaydedilemedi: \(error.localizedDescription)" }
        }
    }
    func ornektenFarkli(_ d: Dil) -> Bool { kodlar[d] != ornekler[d] }
    func ornegeDon(_ d: Dil) { degistir(d, ornekler[d] ?? ""); kaydet() }
}
