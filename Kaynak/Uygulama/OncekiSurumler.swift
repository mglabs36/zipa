import SwiftUI

/// Saklanan son derlemeler. Yenisi bozuk çıkarsa buradan öncekine dönülür.
struct OncekiSurumlerEkrani: View {
    let proje: Proje
    @ObservedObject var derleyici: Derleyici
    @Environment(\.dismiss) private var kapat
    @State private var liste: [Derleyici.Kayit] = []
    private var secili: Int? { if case .bitti(let u) = derleyici.durum { return Int(u.deletingLastPathComponent().lastPathComponent) }; return nil }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(liste) { r in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Sürüm \(r.surum)").font(.headline)
                                Text("\(r.tarih.formatted(date: .abbreviated, time: .shortened)), \(Derleyici.boy(proje.id, r) >> 20) MB, \(r.imzali ? "Ad Hoc" : "imzasız")").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if secili == r.yayin { Label("Seçili", systemImage: "checkmark").font(.subheadline).foregroundStyle(.secondary) }
                            else { Button("Buna dön") { derleyici.don(proje, r); kapat() }.buttonStyle(.bordered).fontWeight(.semibold) }
                        }
                        .deleteDisabled(secili == r.yayin)
                    }
                    .onDelete { i in for x in i { Derleyici.kayitSil(proje.id, liste[x]) }; yenile() }
                } footer: { Text("Son üç derleme saklanır. Döndükten sonra **Telefona kur**'a bas. Uygulamanın içindeki verilerin kalır, ama eski sürüm yeni sürümün kaydettiklerini okuyamayabilir.") }
            }
            .navigationTitle("Önceki sürümler").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { kapat() } } }
            .onAppear(perform: yenile)
        }
        .presentationDetents([.medium, .large])
    }
    private func yenile() { liste = Derleyici.kayitlar(proje.id) }
}
