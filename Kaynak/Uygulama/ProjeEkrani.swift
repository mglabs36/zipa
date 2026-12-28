import SwiftUI

/// Tek bir proje: ad, kimlik, imza, çevirme sonucu ve derleme.
struct ProjeEkrani: View {
    @ObservedObject var depo: ProjeDeposu
    @ObservedObject var imza: ImzaDeposu
    @StateObject private var derleyici = Derleyici()
    @State private var proje: Proje

    init(proje: Proje, depo: ProjeDeposu, imza: ImzaDeposu) { _proje = State(initialValue: proje); self.depo = depo; self.imza = imza }

    private var eksik: [String] { proje.eksikModuller }
    private var hazir: Bool {
        derleyici.durum != .calisiyor && eksik.isEmpty && !proje.kaynaklar.isEmpty && !proje.ad.trimmingCharacters(in: .whitespaces).isEmpty && Derleyici.kimlikGecerli(proje.kimlik)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    AyarAlani("Uygulama adı", $proje.ad)
                    AyarAlani("Bundle ID", $proje.kimlik, kod: true)
                    ImzaSecimi(imzali: $proje.imzali, imza: imza)
                }
                if !eksik.isEmpty {
                    Section {
                        Label("Bu proje Apple SDK'sını bekliyor", systemImage: "clock.fill").foregroundStyle(.orange).fontWeight(.semibold)
                        Text(eksik.joined(separator: ", ")).font(.footnote).foregroundStyle(.secondary)
                    } footer: { Text("Proje açıldı ve çevrildi. Kullandığı bu Apple modülleri Zipa'nın içinde henüz olmadığı için derlenemiyor.") }
                }
                Section("Proje") {
                    satir("Tür", proje.tur)
                    satir("Sürüm", proje.surum)
                    satir("En düşük iOS", proje.enDusuk)
                    satir("Kod dosyası", "\(proje.kaynaklar.count)")
                    satir("Kaynak dosyası", "\(proje.dosyalar.count)")
                }
                let n = proje.notlar
                if !n.isEmpty {
                    Section("Çevirme notları") {
                        ForEach(n, id: \.self) { x in
                            Label { Text(x.metin) } icon: { Image(systemName: x.tur == "uyari" ? "info.circle" : "exclamationmark.triangle.fill").foregroundStyle(x.tur == "uyari" ? Color.secondary : .orange) }.font(.footnote)
                        }
                    }
                }
            }
            SonucAlani(derleyici: derleyici, hesap: imza.hesap, ad: proje.ad, hazir: hazir) {
                derleyici.basla(.proje(proje), ad: proje.ad.trimmingCharacters(in: .whitespaces), kimlik: proje.kimlik, hesap: proje.imzali ? imza.hesap : nil)
            }
        }
        .navigationTitle(proje.ad)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { depo.kaydet(proje) }
        .onChange(of: proje.imzali) { _ in depo.kaydet(proje) }
        .onSubmit { depo.kaydet(proje) }
    }
    private func satir(_ a: String, _ b: String) -> some View { HStack { Text(a); Spacer(); Text(b).foregroundStyle(.secondary) } }
}
