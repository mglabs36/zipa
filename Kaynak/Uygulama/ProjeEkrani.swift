import SwiftUI

/// Tek bir proje: ad, kimlik, imza, çevirme sonucu ve derleme.
struct ProjeEkrani: View {
    @ObservedObject var depo: ProjeDeposu
    @ObservedObject var imza: ImzaDeposu
    @ObservedObject private var mac = MacDeposu.ortak
    @State private var macAcik = false
    @ObservedObject private var derleyici: Derleyici
    @State private var proje: Proje

    init(proje: Proje, depo: ProjeDeposu, imza: ImzaDeposu) { _proje = State(initialValue: proje); self.depo = depo; self.imza = imza; derleyici = Derleyici.icin(proje) }

    private var hazir: Bool {
        derleyici.durum != .calisiyor && !proje.engelli && (!proje.macGerekli || mac.hesap != nil) && !proje.ad.trimmingCharacters(in: .whitespaces).isEmpty && Derleyici.kimlikGecerli(proje.kimlik)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    AyarAlani("Uygulama adı", $proje.ad)
                    AyarAlani("Bundle ID", $proje.kimlik, kod: true)
                    ImzaSecimi(imzali: $proje.imzali, imza: imza)
                }
                if proje.macGerekli && !proje.engelli {
                    Section {
                        if let h = mac.hesap { Button { macAcik = true } label: { LabeledContent { Text(h.depo) } label: { Label("Mac'te derlenecek", systemImage: "desktopcomputer") } }.foregroundStyle(.primary) }
                        else { Button { macAcik = true } label: { Label("Mac'te derlemeyi ayarla", systemImage: "desktopcomputer").fontWeight(.semibold) } }
                    } footer: { Text(proje.eksikModuller.isEmpty ? "Widget ya da Storyboard gibi parçalar Xcode istiyor." : "Kullandığı Apple modülleri Xcode istiyor: " + proje.eksikModuller.joined(separator: ", ")) }
                }
                Section("Proje") {
                    satir("Tür", proje.tur)
                    satir("Sürüm", proje.surum)
                    satir("En düşük iOS", proje.enDusuk)
                    satir("Kod dosyası", "\(proje.kaynaklar.count)")
                    satir("Kaynak dosyası", "\(proje.dosyalar.count)")
                }
                // Xcode bunların hepsini derleyebildiği için Mac yolunda yalnızca gerçek eksikler gösterilir
                let n = proje.notlar.filter { !proje.macGerekli || $0.tur == "eksik" || $0.tur == "engel" }
                if !n.isEmpty {
                    Section("Çevirme notları") {
                        ForEach(n, id: \.self) { x in
                            Label { Text(x.metin) } icon: { Image(systemName: x.tur == "uyari" ? "info.circle" : "exclamationmark.triangle.fill").foregroundStyle(x.tur == "uyari" ? Color.secondary : .orange) }.font(.footnote)
                        }
                    }
                }
            }
            SonucAlani(derleyici: derleyici, hesap: imza.hesap, ad: proje.ad, hazir: hazir, derle: derle)
        }
        .navigationTitle(proje.ad)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $macAcik) { MacEkrani(depo: mac) }
        .onAppear { if derleyici.durum == .bekliyor, Derleyici.bekleyen(proje) != nil, hazir { derle() } }
        .onDisappear { depo.kaydet(proje) }
        .onChange(of: proje.imzali) { _ in depo.kaydet(proje) }
        .onSubmit { depo.kaydet(proje) }
    }
    private func derle() {
        depo.kaydet(proje) // seçilen ad ve Bundle ID Mac'e zipa.json ile gider
        derleyici.basla(proje.macGerekli ? mac.hesap.map { .mac(proje, $0) } ?? .proje(proje) : .proje(proje), ad: proje.ad.trimmingCharacters(in: .whitespaces), kimlik: proje.kimlik, hesap: proje.imzali ? imza.hesap : nil)
    }
    private func satir(_ a: String, _ b: String) -> some View { HStack { Text(a); Spacer(); Text(b).foregroundStyle(.secondary) } }
}
