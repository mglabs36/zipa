import SwiftUI

/// Yüklenecek değişikliklerin listesi. Hiçbir şey yazılmadan önce ekranda gösterilir.
struct YuklemePlani { var yeni: [String] = [], degisen: [String] = [], silinen: [String] = [], bas: String?, agac: DepoAgaci?; var bos: Bool { yeni.isEmpty && degisen.isEmpty && silinen.isEmpty } }

extension MacBaglantisi {
    private static func kok(_ d: String) -> String { "https://api.github.com/repos/\(d)" }

    func planla(_ p: Proje, _ k: GitHubKaynagi) async throws -> YuklemePlani {
        var bas: String?
        do { bas = try await sonSha(k) } catch let e as GeciciHata where e.kod == 409 { bas = nil } // boş depo
        let bagli = p.depo == k && p.sha != nil
        if bagli, let b = bas, let s = p.sha, !b.hasPrefix(s) { throw Sorun("Bu depo sen kodu aldıktan sonra başka bir yerden değişmiş. Üstüne yazmamak için yüklenmedi. Değişikliklerini bir yere kopyala, son kodu al, sonra yeniden uygula.") }
        if !bagli, p.hafif { throw Sorun("Bu projenin kodunun tamamı telefonda değil, yalnızca kendi deposuna yüklenebilir.") }
        var a: DepoAgaci?
        if let b = bas {
            a = bagli ? p.agac : nil
            if a == nil { a = try await agac(k.depo, b) }
            guard a != nil else { throw Sorun("Bu deponun dosya listesi Zipa için çok büyük.") }
        }
        a?.sha = bas ?? ""
        let kok = p.depoKoku, bakilan = a
        let l = await Task.detached { (bakilan ?? DepoAgaci(sha: "", dosyalar: [:])).degisenler(kok) }.value.filter { a?.eslesen($0) != nil || !YuklemeKurali.artik($0) }
        var s = YuklemePlani(bas: bas, agac: a)
        for y in l { if a?.eslesen(y) != nil { s.degisen.append(y) } else { s.yeni.append(y) } }
        if !bagli, !s.degisen.isEmpty { throw Sorun("Bu depoda aynı adlı ama içeriği farklı \(s.degisen.count) dosya var (örneğin \(s.degisen[0])). Üstlerine yazmamak için yüklenmedi. Boş bir depo seç ya da projeyi bu depodan al.") }
        s.silinen = bagli ? p.silinenler.filter { a?.eslesen($0) != nil } : []
        for y in s.yeni + s.degisen {
            let u = kok.appendingPathComponent(y), boy = ((try? FileManager.default.attributesOfItem(atPath: u.path)[.size]) as? Int) ?? 0
            if boy > 40 << 20 { throw Sorun("\(y) çok büyük (\(boy >> 20) MB). Zipa en çok 40 MB'lık dosya yükler.") }
            if let v = try? Data(contentsOf: u, options: .mappedIfSafe), YuklemeKurali.gizli(y, v) { throw Sorun("\(y) içinde gizli bir anahtar ya da sertifika var. Güvenliğin için hiçbir şey yüklenmedi. O dosyayı projeden çıkar.") }
        }
        return s
    }

    /// Bütün değişiklikler tek bir işlemde gider; yarıda kalırsa depo hiç değişmez. Dönen: deponun yeni hâli.
    func yukle(_ p: Proje, _ k: GitHubKaynagi, _ plan: YuklemePlani, not: String, ilerleme: @escaping @MainActor (Double) -> Void) async throws -> DepoAgaci {
        let r = Self.kok(k.depo), yerel = p.depoKoku; var a = plan.agac ?? DepoAgaci(sha: "", dosyalar: [:]), bas = plan.bas, l = plan.yeni + plan.degisen
        let ad = { (y: String) in y.precomposedStringWithCanonicalMapping }
        if bas == nil { // boş depoda ilk işlem ancak tek dosyayla açılabiliyor
            guard let y = l.min(by: { $0.count < $1.count }) else { throw Sorun("Yüklenecek dosya yok.") }
            let v = try Data(contentsOf: yerel.appendingPathComponent(y))
            guard let yolu = ad(y).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { throw Sorun("Dosya adı kullanılamıyor: \(y)") }
            let c = try await yaz("PUT", r + "/contents/" + yolu, ["message": not, "content": v.base64EncodedString(), "branch": k.dal])
            bas = (c["commit"] as? [String: Any])?["sha"] as? String; l.removeAll { $0 == y }; a.dosyalar[ad(y)] = .init(sha: DepoAgaci.ozet(v), mod: "100644", boy: v.count)
        }
        guard let bas else { throw Sorun("GitHub depoyu açamadı.") }
        a.sha = bas
        if l.isEmpty && plan.silinen.isEmpty { return a }
        guard let agac = ((try JSONSerialization.jsonObject(with: await al(r + "/git/commits/\(bas)"))) as? [String: Any])?["tree"] as? [String: Any], let taban = agac["sha"] as? String else { throw Sorun("GitHub'dan beklenmeyen yanıt geldi.") }
        var parca: [[String: Any]] = []
        for (i, y) in l.enumerated() {
            try Task.checkCancellation()
            let v = try Data(contentsOf: yerel.appendingPathComponent(y)), eski = a.eslesen(y), mod = eski?.mod ?? (y.hasSuffix(".sh") ? "100755" : "100644")
            var g: [String: Any] = ["path": ad(y), "mode": mod, "type": "blob"]
            if v.count < 60_000, !v.contains(0), let m = String(data: v, encoding: .utf8) { g["content"] = m }
            else {
                guard let s = try await yaz("POST", r + "/git/blobs", ["content": v.base64EncodedString(), "encoding": "base64"])["sha"] as? String else { throw Sorun("\(y) yüklenemedi.") }
                g["sha"] = s
            }
            parca.append(g); if eski != nil, a.dosyalar[ad(y)] == nil { a.dosyalar[y] = nil }
            a.dosyalar[ad(y)] = .init(sha: DepoAgaci.ozet(v), mod: mod, boy: v.count)
            await ilerleme(Double(i + 1) / Double(l.count) * 0.85)
        }
        for y in plan.silinen { parca.append(["path": y, "mode": a.eslesen(y)?.mod ?? "100644", "type": "blob", "sha": NSNull()]); a.dosyalar[y] = nil }
        guard let t = try await yaz("POST", r + "/git/trees", ["base_tree": taban, "tree": parca])["sha"] as? String,
              let c = try await yaz("POST", r + "/git/commits", ["message": not, "tree": t, "parents": [bas]])["sha"] as? String else { throw Sorun("GitHub değişiklikleri kabul etmedi.") }
        guard let dal = k.dal.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else { throw Sorun("Dal adı kullanılamıyor.") }
        do { _ = try await yaz("PATCH", r + "/git/refs/heads/" + dal, ["sha": c, "force": false]) } catch let e as GeciciHata where e.kod == 422 { throw Sorun("Depo tam bu sırada başka yerden değişti. Üstüne yazılmadı, yeniden dene.") }
        a.sha = c; await ilerleme(1)
        return a
    }
}

struct YukleEkrani: View {
    @ObservedObject var depo: ProjeDeposu
    let proje: Proje, hesap: MacHesabi
    let bitti: () -> Void
    @Environment(\.dismiss) private var kapat
    @State private var hedef: GitHubKaynagi?
    @State private var depolar: [GitHubDeposu] = []
    @State private var plan: YuklemePlani?
    @State private var not = ""
    @State private var hata = ""
    @State private var oran: Double?
    @State private var tamam = false
    @State private var yeniDepo = false
    private var acikDepo: Bool { depolar.first { $0.id == hedef?.depo }.map { !$0.gizli } ?? false }

    var body: some View {
        NavigationStack {
            Form {
                if tamam {
                    Section { Label("GitHub'a yüklendi", systemImage: "checkmark.circle.fill").font(.headline).foregroundStyle(.green); if let h = hedef, let u = URL(string: "https://github.com/\(h.depo)") { Link("Depoyu aç", destination: u) } }
                } else {
                    Section {
                        if proje.hafif || depolar.isEmpty { LabeledContent("Depo", value: hedef?.depo ?? "Alınıyor…") }
                        else {
                            Picker("Depo", selection: Binding(get: { hedef?.depo ?? "" }, set: sec)) {
                                if hedef == nil { Text("Seç").tag("") }
                                ForEach(depolar) { d in Label(d.ad, systemImage: d.gizli ? "lock.fill" : "globe").tag(d.id) }
                            }
                            .pickerStyle(.navigationLink)
                        }
                        if proje.depo == nil { Button { yeniDepo = true } label: { Label("Yeni depo aç", systemImage: "plus") }.disabled(oran != nil) }
                        if let h = hedef { LabeledContent("Dal", value: h.dal) }
                    } footer: {
                        VStack(alignment: .leading, spacing: 8) {
                            if acikDepo { Label("Bu depo herkese açık. Yüklediğin kodu herkes görebilir.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                            if proje.depo == nil { Text("Boş bir depo seç ya da yeni depo aç. Gizli depon listede yoksa [Zipa anahtarına onu da ekle](https://github.com/settings/personal-access-tokens).") }
                        }
                    }
                    if !hata.isEmpty { Section { Text(hata).foregroundStyle(.red).textSelection(.enabled) } }
                    if let p = plan {
                        if p.bos { Section { Text("Depo zaten güncel, yüklenecek bir değişiklik yok.").foregroundStyle(.secondary) } }
                        else {
                            Section("Ne değişti?") { TextField("Örneğin: Renkler düzeltildi", text: $not) }
                            Section("Yüklenecekler") {
                                liste(p.yeni, "plus.circle.fill", .green, "Yeni"); liste(p.degisen, "pencil.circle.fill", .orange, "Değişti"); liste(p.silinen, "minus.circle.fill", .red, "Silindi")
                            }
                        }
                    } else if hedef != nil, hata.isEmpty { HStack(spacing: 10) { ProgressView(); Text("Değişikliklere bakılıyor…").foregroundStyle(.secondary) } }
                    if let oran { Section { ProgressView(value: oran) { Text("Yükleniyor, yüzde \(Int(oran * 100))").font(.subheadline) } } }
                }
            }
            .navigationTitle("GitHub'a yükle").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(tamam ? "Kapat" : "Vazgeç") { kapat() }.disabled(oran != nil) }
                if !tamam { ToolbarItem(placement: .confirmationAction) { Button("Yükle", action: yukle).disabled(oran != nil || plan?.bos ?? true) } }
            }
            .task {
                // Depo listesinden geri dönünce bu bölüm yeniden çalışır; seçilen depo silinmemeli
                guard depolar.isEmpty else { return }
                if hedef == nil { hedef = proje.depo }
                depolar = ((try? await MacBaglantisi(hesap).depolar()) ?? []).filter { $0.id.lowercased().hasPrefix((hesap.depo.split(separator: "/").first ?? "").lowercased() + "/") }
            }
            .task(id: hedef) { await bak() }
            .sheet(isPresented: $yeniDepo) { YeniDepoEkrani(hesap: hesap, oneri: proje.ad) { d in depolar.insert(d, at: 0); hedef = GitHubKaynagi(depo: d.id, dal: d.varsayilan) } }
        }
        .interactiveDismissDisabled(oran != nil)
    }
    @ViewBuilder private func liste(_ l: [String], _ s: String, _ r: Color, _ ne: String) -> some View {
        ForEach(l.prefix(40), id: \.self) { y in Label { Text(y).font(.footnote.monospaced()).lineLimit(1).truncationMode(.middle) } icon: { Image(systemName: s).foregroundStyle(r) }.accessibilityLabel("\(ne): \(y)") }
        if l.count > 40 { Text("ve \(l.count - 40) dosya daha").font(.footnote).foregroundStyle(.secondary) }
    }
    private func sec(_ id: String) { hedef = depolar.first { $0.id == id }.map { d in proje.depo?.depo == d.id ? proje.depo! : GitHubKaynagi(depo: d.id, dal: d.varsayilan) } }
    private func bak() async {
        plan = nil; hata = ""; guard let h = hedef else { return }
        do { let p = try await MacBaglantisi(hesap).planla(proje, h); if !Task.isCancelled { plan = p } } catch { if !Task.isCancelled { hata = error.localizedDescription } }
    }
    private func yukle() {
        guard let h = hedef, let p = plan else { return }
        let n = not.trimmingCharacters(in: .whitespacesAndNewlines); oran = 0; hata = ""
        Task {
            defer { oran = nil }
            do { let a = try await MacBaglantisi(hesap).yukle(proje, h, p, not: n.isEmpty ? "Zipa'dan güncelleme" : n) { oran = $0 }; try depo.yuklendi(proje.id, h, a); tamam = true; bitti() }
            catch { hata = error.localizedDescription }
        }
    }
}

extension ProjeDeposu {
    /// Yüklenen proje artık o depoya bağlıdır
    func yuklendi(_ id: String, _ k: GitHubKaynagi, _ a: DepoAgaci) throws {
        guard var p = projeler.first(where: { $0.id == id }) else { return }
        try a.kaydet(p.klasor); p.bilgi["kaynakDepo"] = ["depo": k.depo, "dal": k.dal, "sha": a.sha]; p.yerelDegisti = false; p.silinenler = []; kaydet(p)
    }
}
