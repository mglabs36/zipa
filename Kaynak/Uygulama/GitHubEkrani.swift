import SwiftUI

struct GitHubKaynagi: Hashable, Sendable { let depo: String, dal: String; var ad: String { String(depo.split(separator: "/").last ?? "") } }
struct GitHubDeposu: Identifiable, Hashable, Sendable { let id: String, gizli: Bool, tarih: Date?, varsayilan: String; var aciklama = ""; var ad: String { String(id.split(separator: "/").last ?? "") } }
struct GitHubDali: Identifiable, Hashable, Sendable { let id: String, sha: String; var tarih: Date?, not: String }

/// Zip indirmeden GitHub'daki depodan proje alma
struct GitHubEkrani: View {
    let hesap: MacHesabi
    let al: (GitHubKaynagi) -> Void
    @Environment(\.dismiss) private var kapat
    @State private var depolar: [GitHubDeposu]?
    @State private var ara = ""
    @State private var hata = ""

    var body: some View {
        NavigationStack {
            List {
                if !hata.isEmpty { Text(hata).foregroundStyle(.red) }
                if let depolar {
                    Section {
                        ForEach(depolar.filter { ara.isEmpty || $0.ad.localizedCaseInsensitiveContains(ara) }) { d in
                            NavigationLink(value: d) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) { Text(d.ad); if d.gizli { Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary).accessibilityLabel("Gizli") } }
                                    if let t = d.tarih { Text(t.formatted(.relative(presentation: .named))).font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                        }
                    } footer: { Text("Gizli depon burada yoksa GitHub'da Zipa anahtarını aç, **Edit** ile o depoyu da ekle.") }
                    Section { Link(destination: URL(string: "https://github.com/settings/personal-access-tokens")!) { Label("Anahtarı GitHub'da düzenle", systemImage: "arrow.up.right.square") } }
                } else if hata.isEmpty { HStack(spacing: 10) { ProgressView(); Text("Depolar alınıyor…").foregroundStyle(.secondary) } }
            }
            .searchable(text: $ara, placement: .navigationBarDrawer(displayMode: .always), prompt: "Depo ara")
            .navigationTitle("GitHub'dan al")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: GitHubDeposu.self) { d in DalEkrani(hesap: hesap, depo: d) { dal in kapat(); al(GitHubKaynagi(depo: d.id, dal: dal)) } }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Vazgeç") { kapat() } } }
            .task { do { depolar = try await MacBaglantisi(hesap).depolar() } catch { hata = error.localizedDescription } }
        }
    }
}

private struct DalEkrani: View {
    let hesap: MacHesabi, depo: GitHubDeposu
    let sec: (String) -> Void
    @State private var dallar: [GitHubDali]?
    @State private var surumler: [String: String] = [:]
    @State private var hata = ""
    var body: some View {
        List {
            if !hata.isEmpty { Text(hata).foregroundStyle(.red) }
            if let dallar {
                Section {
                    ForEach(dallar) { d in
                        Button { sec(d.id) } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack { Text(d.id).foregroundStyle(Color.primary); if d.id == dallar.first?.id && dallar.count > 1 { Text("En yeni").font(.caption.bold()).foregroundStyle(Color.zipaTuruncu) }; Spacer(minLength: 8); if let s = surumler[d.sha] { Text("sürüm \(s)").font(.subheadline.monospacedDigit()).foregroundStyle(Color.primary) } }
                                if let t = d.tarih { Text("\(t.formatted(.relative(presentation: .named))): \(d.not)").font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                            }
                        }
                    }
                } header: { Text("Hangi dal?") } footer: { Text("Son değişen en üstte. Sağdaki, dalın içindeki kodun sürümüdür; dalın adı farklı olabilir.") }
            } else if hata.isEmpty { HStack(spacing: 10) { ProgressView(); Text("Dallar alınıyor…").foregroundStyle(.secondary) } }
        }
        .navigationTitle(depo.ad)
        .task {
            let b = MacBaglantisi(hesap)
            do { dallar = try await b.dallar(depo) } catch { hata = error.localizedDescription; return }
            // Aynı işlemi gösteren dallar bir kez sorulur
            var gorulen = Set<String>()
            for s in (dallar ?? []).prefix(12).map(\.sha) where gorulen.insert(s).inserted { if Task.isCancelled { return }; if let v = await b.surum(depo.id, s) { surumler[s] = v } }
        }
    }
}

extension MacBaglantisi {
    private static func tarih(_ s: Any?) -> Date? { (s as? String).flatMap { ISO8601DateFormatter().date(from: $0) } }
    private func dizi(_ adres: String) async throws -> [[String: Any]] { (try JSONSerialization.jsonObject(with: await al(adres))) as? [[String: Any]] ?? [] }

    static func depoOku(_ r: [String: Any]) -> GitHubDeposu? {
        (r["full_name"] as? String).map { GitHubDeposu(id: $0, gizli: r["private"] as? Bool ?? false, tarih: tarih(r["pushed_at"]), varsayilan: r["default_branch"] as? String ?? "main", aciklama: r["description"] as? String ?? "") }
    }
    /// Anahtarın gördüğü depolar ile hesabın herkese açık depoları
    func depolar() async throws -> [GitHubDeposu] {
        let sahip = String(h.depo.split(separator: "/").first ?? "")
        var l = try await dizi("https://api.github.com/users/\(sahip)/repos?per_page=100&sort=pushed")
        l += (try? await dizi("https://api.github.com/user/repos?per_page=100&sort=pushed")) ?? []
        var g = Set<String>()
        return l.compactMap { r -> GitHubDeposu? in
            guard let d = Self.depoOku(r), d.id.lowercased() != h.depo.lowercased(), g.insert(d.id).inserted else { return nil }
            return d
        }.sorted { ($0.tarih ?? .distantPast) > ($1.tarih ?? .distantPast) }
    }
    /// Dallar, son değişiklik tarihine göre. Eski kodu yanlışlıkla almamak için tarih ve son not da gelir.
    func dallar(_ d: GitHubDeposu) async throws -> [GitHubDali] {
        let kok = "https://api.github.com/repos/\(d.id)"
        let adlar = try await dizi(kok + "/branches?per_page=100").compactMap { b -> (String, String)? in
            guard let a = b["name"] as? String, let s = (b["commit"] as? [String: Any])?["sha"] as? String, a != "gh-pages" else { return nil }; return (a, s)
        }
        return await withTaskGroup(of: GitHubDali.self) { g in
            for (a, s) in adlar.prefix(30) {
                g.addTask {
                    let j = (try? await al(kok + "/commits/\(s)")).flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }, c = j?["commit"] as? [String: Any]
                    return GitHubDali(id: a, sha: s, tarih: Self.tarih((c?["committer"] as? [String: Any])?["date"]), not: (c?["message"] as? String)?.split(separator: "\n").first.map(String.init) ?? "")
                }
            }
            var l: [GitHubDali] = []; for await x in g { l.append(x) }
            return l.sorted { ($0.tarih ?? .distantPast) > ($1.tarih ?? .distantPast) }
        }
    }
}
