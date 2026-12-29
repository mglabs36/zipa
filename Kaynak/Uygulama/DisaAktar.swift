import SwiftUI

/// Projeyi zip olarak dışarı verir. Zip'teki zipa-proje.json, geri eklenince Zipa'da seçilenleri ve GitHub bağlantısını yerine koyar.
enum DisaAktar {
    static let dosyaAdi = "zipa-proje.json", agacAnahtari = "__agac"
    private static let yazilar = ["secilenAd", "secilenKimlik", "secilenApkKimlik", "secilenSurum", "secilenApkSurum", "guncelleme", "seciliHedef", "yerelDegisti"]

    static func ad(_ p: Proje) -> String {
        let t = (p.ad + " " + p.surum).components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>\n")).joined().trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return t.isEmpty ? "Proje" : t
    }

    /// Dönen zip'i çağıran siler (üst klasörüyle)
    static func hazirla(_ p: Proje, _ m: MacBaglantisi?) async throws -> URL {
        let fm = FileManager.default, ust = MacBaglantisi.gecici(), hedef = ust.appendingPathComponent(ad(p), isDirectory: true)
        try fm.createDirectory(at: ust, withIntermediateDirectories: true)
        var bitti = false; defer { if !bitti { try? fm.removeItem(at: ust) } }
        var agac = p.agac
        if p.hafif {
            // Büyük projede kodun tamamı telefonda durmaz: GitHub'dan iner, Zipa'daki değişiklikler üstüne konur
            guard let m, let k = p.depo, let sha = p.sha, var a = agac else { throw Sorun("Bu projenin kodu GitHub'da duruyor. Dışa aktarmak için önce GitHub bağlantısını kur.") }
            let zip = try await m.zipIndir(k.depo, sha), ham = ust.appendingPathComponent("ham", isDirectory: true); defer { try? fm.removeItem(at: zip) }
            try fm.createDirectory(at: ham, withIntermediateDirectories: true)
            if let h = zipa_ac(zip.path, ham.path) { defer { zipa_birak(h) }; throw Sorun(String(cString: h)) }
            guard let kok = try fm.contentsOfDirectory(at: ham, includingPropertiesForKeys: nil).first else { throw Sorun("GitHub'dan boş proje geldi.") }
            try fm.moveItem(at: kok, to: hedef); try fm.removeItem(at: ham)
            let degisen = a.degisenler(p.depoKoku)
            for y in a.dosyalar.keys { a.dosyalar[y]?.bos = nil; a.dosyalar[y]?.yerel = nil }
            a.esitle(hedef); agac = a
            for y in degisen {
                let u = hedef.appendingPathComponent(y); try? fm.removeItem(at: u)
                try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try fm.copyItem(at: p.depoKoku.appendingPathComponent(y), to: u)
            }
            for y in p.silinenler { try? fm.removeItem(at: hedef.appendingPathComponent(y)) }
        } else { try fm.copyItem(at: p.depoKoku, to: hedef) }

        var b: [String: Any] = ["bicim": 1]
        for k in yazilar { b[k] = p.bilgi[k] }
        b["secilenAd"] = p.ad
        if (p.bilgi["tahmin"] as? [String] ?? []).contains("kimlik"), b["secilenKimlik"] == nil { b["secilenKimlik"] = p.bilgi["kimlik"] }
        if let k = p.depo, let sha = p.sha, let a = agac {
            b["kaynakDepo"] = ["depo": k.depo, "dal": k.dal, "sha": sha]; b["agac"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(a))
            // Zip'e baştan girmemiş dosyalar, geri eklenince silinmiş sanılmasın
            let silinen = Set(p.silinenler); b["yok"] = a.dosyalar.keys.filter { !silinen.contains($0) && !fm.fileExists(atPath: hedef.appendingPathComponent($0).path) }.sorted()
        }
        try JSONSerialization.data(withJSONObject: b, options: [.sortedKeys]).write(to: hedef.appendingPathComponent(dosyaAdi))
        try Task.checkCancellation()
        let zip = ust.appendingPathComponent(ad(p) + ".zip")
        var h: NSError?, s: Result<Void, Error> = .failure(Sorun("Proje sıkıştırılamadı."))
        NSFileCoordinator().coordinate(readingItemAt: hedef, options: .forUploading, error: &h) { u in s = Result { try fm.copyItem(at: u, to: zip) } }
        if let h { throw h }; try s.get(); try fm.removeItem(at: hedef)
        bitti = true; return zip
    }

    /// Yeni eklenen zip Zipa'dan çıkmışsa bilgileri geri koyar. kaynak: zip'in açıldığı klasör, b: tarif
    static func geriAl(_ kaynak: URL, _ b: [String: Any]) throws -> [String: Any] {
        let fm = FileManager.default, ustler = [kaynak] + ((try? fm.contentsOfDirectory(at: kaynak, includingPropertiesForKeys: nil)) ?? []).filter { $0.lastPathComponent != "__MACOSX" }
        guard let u = ustler.map({ $0.appendingPathComponent(dosyaAdi) }).first(where: { fm.fileExists(atPath: $0.path) }), let j = (try? JSONSerialization.jsonObject(with: Data(contentsOf: u))) as? [String: Any], j["bicim"] as? Int == 1 else { return b }
        try fm.removeItem(at: u)
        var s = try ProjeDeposu.coz(zipa_proje_oku(kaynak.path)) // bu dosya uygulamanın içine girmesin
        for k in yazilar { if let v = j[k] as? String, !v.isEmpty, v.count < 200 { s[k] = v } }
        if let k = s["secilenKimlik"] as? String, !Derleyici.kimlikGecerli(k) { s["secilenKimlik"] = nil }
        if let k = s["secilenApkKimlik"] as? String, !ProjeBilgi.androidKimligiGecerli(k) { s["secilenApkKimlik"] = nil }
        for k in ["secilenSurum", "secilenApkSurum"] { if let v = s[k] as? String, !Proje.surumGecerli(v) { s[k] = nil } }
        let kok = u.deletingLastPathComponent()
        if let d = j["kaynakDepo"] as? [String: String], d["depo"]?.range(of: #"^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$"#, options: .regularExpression) != nil, d["dal"] != nil, d["sha"]?.range(of: "^[0-9a-f]{40}$", options: .regularExpression) != nil,
           let ham = j["agac"], let v = try? JSONSerialization.data(withJSONObject: ham), var a = try? JSONDecoder().decode(DepoAgaci.self, from: v) {
            a.dosyalar = a.dosyalar.filter { ProjeBilgi.icinde("", $0.key) }
            // Zip bilgisayarda düzenlenmiş olabilir: silinen ve değişen dosyalar yeniden bulunur
            let yok = Set(j["yok"] as? [String] ?? []), silinen = a.dosyalar.keys.filter { !yok.contains($0) && !fm.fileExists(atPath: kok.appendingPathComponent($0).path) }.sorted()
            s["kaynakDepo"] = ["depo": d["depo"]!, "dal": d["dal"]!, "sha": d["sha"]!]; s["silinen"] = silinen.isEmpty ? nil : silinen
            s["yerelDegisti"] = silinen.isEmpty && a.degisenler(kok).isEmpty ? nil : "1"; s[agacAnahtari] = try JSONEncoder().encode(a)
        }
        return s
    }
}

struct DisaAktarEkrani: View {
    let proje: Proje, hesap: MacHesabi?
    @Environment(\.dismiss) private var kapat
    @State private var zip: URL?
    @State private var hata = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let zip {
                        Label { VStack(alignment: .leading, spacing: 2) { Text(zip.lastPathComponent); Text(boy(zip)).font(.caption).foregroundStyle(.secondary) } } icon: { Image(systemName: "doc.zipper") }
                        ShareLink(item: zip) { Label("Kaydet ya da gönder", systemImage: "square.and.arrow.up").fontWeight(.semibold) }
                    } else if hata.isEmpty { HStack(spacing: 10) { ProgressView(); Text(proje.hafif ? "Kod GitHub'dan alınıyor…" : "Zip hazırlanıyor…").foregroundStyle(.secondary) } }
                    else { Text(hata).foregroundStyle(.red).textSelection(.enabled) }
                } footer: { Text("Telefonunda saklamak için **Dosyalar'a Kaydet**'i seç. Sonra Projeler ekranındaki + menüsünden **Zip dosyası ekle** ile geri alırsın. Uygulama adı, kimlik, sürüm ve GitHub bağlantısı da geri gelir. İmza anahtarların zip'e girmez.") }
            }
            .navigationTitle("Zip olarak dışa aktar").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { kapat() } } }
            .task { do { zip = try await DisaAktar.hazirla(proje, hesap.map(MacBaglantisi.init)) } catch is CancellationError {} catch { hata = error.localizedDescription } }
            .onDisappear { if let zip { try? FileManager.default.removeItem(at: zip.deletingLastPathComponent()) } }
        }
        .presentationDetents([.medium, .large])
    }
    private func boy(_ u: URL) -> String { ByteCountFormatter.string(fromByteCount: Int64((try? FileManager.default.attributesOfItem(atPath: u.path)[.size]) as? Int ?? 0), countStyle: .file) }
}
