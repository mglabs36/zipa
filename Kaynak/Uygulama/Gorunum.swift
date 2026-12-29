import SwiftUI

extension Color {
    static let zipaDis = Color(red: 1, green: 0.76, blue: 0.44)
    static let zipaMor = Color(red: 0.17, green: 0.12, blue: 0.40)
}

/// Zipa'nın simgesindeki fermuar. Derleme ilerledikçe kapanır.
struct Fermuar: View, Animatable {
    var ilerleme: Double
    var animatableData: Double { get { ilerleme } set { ilerleme = newValue } }

    var body: some View {
        Canvas { c, b in
            let orta: CGFloat = b.height / 2, uc: CGFloat = 11 + CGFloat(min(max(ilerleme, 0), 1)) * (b.width - 22)
            let renk = GraphicsContext.Shading.linearGradient(Gradient(colors: [.zipaDis, Color(red: 1, green: 0.48, blue: 0.18)]), startPoint: .zero, endPoint: CGPoint(x: b.width, y: 0))
            var i = 0
            var x: CGFloat = 0
            while x < b.width {
                let acik: CGFloat = min(max((x - uc) / 110, 0), 1)
                let kay: CGFloat = 4 + acik * (2 - acik) * 10
                let y: CGFloat = i % 2 == 0 ? orta - kay : orta + kay
                var d = c
                d.opacity = x < uc ? 1 : 0.5
                d.fill(Path(roundedRect: CGRect(x: x, y: y - 8, width: 9, height: 16), cornerRadius: 3), with: renk)
                i += 1; x += 11
            }
            let k = CGRect(x: uc - 10, y: orta - 18, width: 20, height: 36)
            c.fill(Path(roundedRect: k, cornerRadius: 7), with: .color(.white))
            c.fill(Path(roundedRect: k.insetBy(dx: 6.5, dy: 10), cornerRadius: 3), with: .color(.zipaMor))
        }
        .frame(height: 48)
        .accessibilityHidden(true)
    }
}

/// Derlemenin durumu: fermuar ve altında ne olduğu
struct DurumPaneli: View {
    @ObservedObject var derleyici: Derleyici
    let bos: String
    /// Derleyicinin yazısı artık geçerli değilse onun yerine görünür
    var yerine: String?
    @Environment(\.accessibilityReduceMotion) private var sakin

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Fermuar(ilerleme: derleyici.ilerleme).animation(sakin ? nil : .easeInOut(duration: 0.9), value: derleyici.ilerleme)
            if derleyici.durum == .hata {
                ScrollView { yazi(derleyici.gunluk).font(.system(.footnote, design: .monospaced)) }.frame(maxHeight: derleyici.aciklama.isEmpty ? 260 : 170)
                if !derleyici.aciklama.isEmpty { HataAciklamalari(liste: derleyici.aciklama) }
            } else { yazi(yerine ?? (derleyici.durum == .bekliyor ? bos : derleyici.gunluk)).font(.subheadline) }
        }
        .foregroundStyle(.white)
        .padding(18)
        .background(Color.zipaMor, in: RoundedRectangle(cornerRadius: 20))
    }
    private func yazi(_ s: String) -> some View { Text(s).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
}

struct UygulamaSimgesi: View {
    let dosya: URL?
    var veri: Data?
    var boy: CGFloat = 48
    var body: some View {
        Group {
            if let r = resim { Image(uiImage: r).resizable() }
            else { Image(systemName: "app.dashed").resizable().scaledToFit().padding(boy * 0.18).foregroundStyle(.secondary) }
        }
        .frame(width: boy, height: boy)
        .clipShape(RoundedRectangle(cornerRadius: boy * 0.225, style: .continuous))
        .accessibilityHidden(true)
    }
    private var resim: UIImage? {
        if let veri { return UIImage(data: veri) }
        return dosya.flatMap { UIImage(contentsOfFile: $0.path)?.preparingThumbnail(of: CGSize(width: boy * 3, height: boy * 3)) }
    }
}

struct HataAciklamalari: View {
    let liste: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Ne yapmalı?", systemImage: "lightbulb.fill").font(.subheadline.bold())
            ForEach(liste, id: \.self) { Text((try? AttributedString(markdown: $0, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString($0)).font(.footnote).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .padding(12).background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
    }
}
