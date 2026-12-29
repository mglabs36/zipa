import SwiftUI
import UniformTypeIdentifiers

/// Projenin klasörleri ve dosyaları. alt: proje köküne göre klasör yolu ("" kök).
struct DosyalarEkrani: View {
    @ObservedObject var depo: ProjeDeposu
    let id: String, alt: String
    @State private var liste: [Oge] = []
    @State private var sor: Soru?
    @State private var yazi = ""
    @State private var ekleniyor = false
    @State private var silinecek: Oge?
    @State private var hata = ""
    struct Oge: Identifiable, Hashable { let ad: String, klasor: Bool, boy: Int, bos: Bool; var id: String { ad } }
    private enum Soru: Equatable { case dosya, klasor, ad(String); var baslik: String { switch self { case .dosya: return "Yeni dosya"; case .klasor: return "Yeni klasör"; case .ad: return "Adını değiştir" } } }

    private var proje: Proje? { depo.projeler.first { $0.id == id } }
    private func yol(_ ad: String) -> String { alt.isEmpty ? ad : alt + "/" + ad }

    var body: some View {
        List {
            if !hata.isEmpty { Text(hata).foregroundStyle(.red) }
            ForEach(liste) { o in satir(o) }
            if liste.isEmpty { Text("Bu klasör boş.").foregroundStyle(.secondary) }
        }
        .navigationTitle(alt.isEmpty ? "Dosyalar" : (alt as NSString).lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .primaryAction) { ekleMenusu } }
        .alert(sor?.baslik ?? "", isPresented: soruluyor, presenting: sor) { s in
            TextField("Ad", text: $yazi).autocorrectionDisabled().textInputAutocapitalization(.never)
            Button("Tamam") { uygula(s) }
            Button("Vazgeç", role: .cancel) {}
        } message: { s in Text(s == .dosya ? "Uzantısıyla birlikte yaz, örneğin Ekran.swift" : "") }
        .confirmationDialog(silmeBasligi, isPresented: siliniyor, titleVisibility: .visible, presenting: silinecek) { o in
            Button("Sil", role: .destructive) { yap { try depo.dosyaSil(id, yol(o.ad)) } }
        } message: { o in Text(o.klasor ? "Klasör içindekilerle birlikte silinir." : "Bu geri alınamaz.") }
        .fileImporter(isPresented: $ekleniyor, allowedContentTypes: [.item], allowsMultipleSelection: true, onCompletion: eklendi)
        .onAppear(perform: yenile)
    }
    private var soruluyor: Binding<Bool> { Binding(get: { sor != nil }, set: { if !$0 { sor = nil } }) }
    private var siliniyor: Binding<Bool> { Binding(get: { silinecek != nil }, set: { if !$0 { silinecek = nil } }) }
    private var silmeBasligi: String { (silinecek?.ad ?? "") + " silinsin mi?" }
    private var ekleMenusu: some View {
        Menu {
            Button { yazi = ""; sor = .dosya } label: { Label("Yeni dosya", systemImage: "doc.badge.plus") }
            Button { yazi = ""; sor = .klasor } label: { Label("Yeni klasör", systemImage: "folder.badge.plus") }
            Button { ekleniyor = true } label: { Label("Telefondan dosya ekle", systemImage: "square.and.arrow.down") }
        } label: { Image(systemName: "plus") }.accessibilityLabel("Ekle")
    }
    private func satir(_ o: Oge) -> some View {
        let hedef: String = (o.klasor ? "dosyalar|" : "dosya|") + id + "|" + yol(o.ad)
        let boy: String = o.klasor ? "" : o.bos ? "GitHub'da" : ByteCountFormatter.string(fromByteCount: Int64(o.boy), countStyle: .file)
        let adDegisir: Bool = !o.klasor || proje?.hafif != true
        return NavigationLink(value: hedef) {
            HStack(spacing: 12) {
                Image(systemName: Self.simge(o)).foregroundStyle(o.klasor ? Color.zipaTuruncu : Color.secondary).frame(width: 24)
                Text(o.ad).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                Text(boy).font(.caption).foregroundStyle(.secondary)
            }
        }
        .swipeActions(edge: .trailing) {
            Button("Sil") { silinecek = o }.tint(.red)
            if adDegisir { Button("Ad") { yazi = o.ad; sor = .ad(o.ad) }.tint(.gray) }
        }
    }
    private func eklendi(_ s: Result<[URL], Error>) {
        switch s { case .success(let l): yap { try depo.dosyaEkle(id, alt, l) }; case .failure(let h): hata = h.localizedDescription }
    }
    private func uygula(_ s: Soru) {
        let ad = yazi.trimmingCharacters(in: .whitespacesAndNewlines)
        yap {
            guard ProjeDeposu.adGecerli(ad) else { throw Sorun("Bu ad kullanılamaz: \(ad)") }
            switch s {
            case .dosya: try depo.dosyaYaz(id, yol(ad), Data(), yeni: true)
            case .klasor: try depo.klasorAc(id, yol(ad))
            case .ad(let eski): if eski != ad { try depo.dosyaTasi(id, yol(eski), yol(ad)) }
            }
        }
    }
    private func yap(_ is_: () throws -> Void) { hata = ""; do { try is_() } catch { hata = error.localizedDescription }; yenile() }
    private func yenile() {
        guard let p = proje else { return }
        let k = p.depoKoku.appendingPathComponent(alt), a: DepoAgaci? = p.hafif ? p.agac : nil
        let bakilan: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey]
        let l: [URL] = (try? FileManager.default.contentsOfDirectory(at: k, includingPropertiesForKeys: Array(bakilan))) ?? []
        var yeni: [Oge] = []
        for u in l {
            let ad = u.lastPathComponent; if ad == ".DS_Store" || ad == ".git" { continue }
            let r = try? u.resourceValues(forKeys: bakilan), boy: Int = r?.fileSize ?? 0
            let bos: Bool = a?.eslesen(yol(ad))?.bos == true && boy == 0
            yeni.append(Oge(ad: ad, klasor: r?.isDirectory ?? false, boy: boy, bos: bos))
        }
        yeni.sort { x, y in x.klasor != y.klasor ? x.klasor : x.ad.localizedStandardCompare(y.ad) == .orderedAscending }
        liste = yeni
    }
    static func simge(_ o: Oge) -> String {
        if o.klasor { return "folder.fill" }
        switch (o.ad as NSString).pathExtension.lowercased() {
        case "swift": return "swift"
        case "png", "jpg", "jpeg", "webp", "svg", "heic": return "photo"
        case "mp3", "wav", "ogg", "m4a": return "waveform"
        case "html", "css": return "globe"
        case "yml", "yaml", "json", "plist", "cfg", "godot": return "gearshape"
        default: return "doc.text"
        }
    }
}

/// Tek dosya: metinse düzenlenir, resimse gösterilir
struct DosyaEkrani: View {
    @ObservedObject var depo: ProjeDeposu
    let id: String, yol: String
    @State private var metin: String?
    @State private var ilk = ""
    @State private var resim: UIImage?
    @State private var not = ""
    @State private var hata = ""
    @Environment(\.scenePhase) private var evre

    var body: some View {
        VStack(spacing: 0) {
            if !hata.isEmpty { Text(hata).font(.footnote).foregroundStyle(.red).padding() }
            if metin != nil { KodAlani(metin: Binding(get: { metin ?? "" }, set: { metin = $0 })).ignoresSafeArea(.container, edges: .horizontal) }
            else if let resim { ScrollView { Image(uiImage: resim).resizable().scaledToFit().padding() } }
            else if !not.isEmpty { Text(not).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(32).frame(maxHeight: .infinity) }
            else if hata.isEmpty { ProgressView("Dosya alınıyor…").frame(maxHeight: .infinity) }
            else { Spacer() }
        }
        .navigationTitle((yol as NSString).lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .primaryAction) { if metin != nil { Button("Kaydet") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil); kaydet() }.disabled(metin == ilk) } } }
        .task { await oku() }
        .onChange(of: evre) { e in if e != .active { kaydet() } }
        .onDisappear(perform: kaydet)
    }
    private func oku() async {
        guard metin == nil, resim == nil else { return }
        do {
            let v = try await depo.dosyaOku(id, yol)
            if let r = UIImage(data: v) { resim = r }
            else if v.count > 2 << 20 { not = "Bu dosya burada açılamayacak kadar büyük." }
            else if !v.contains(0), let m = String(data: v, encoding: .utf8) { ilk = m; metin = m }
            else { not = "Bu dosya metin değil, burada düzenlenemez." }
        } catch { hata = error.localizedDescription }
    }
    private func kaydet() {
        guard let m = metin, m != ilk else { return }
        do { try depo.dosyaYaz(id, yol, Data(m.utf8), yeni: false); ilk = m; hata = "" } catch { hata = error.localizedDescription }
    }
}

extension ProjeDeposu {
    static func adGecerli(_ a: String) -> Bool { !a.isEmpty && a.count < 200 && a != "." && a != ".." && !a.contains("/") && !a.contains("\0") && a != ".git" }
    private func bul(_ id: String, _ yol: String) throws -> (Proje, URL) {
        guard let p = projeler.first(where: { $0.id == id }) else { throw Sorun("Proje bulunamadı.") }
        guard ProjeBilgi.icinde("", yol) else { throw Sorun("Dosya projenin dışında.") }
        // Yol önce sabitlenir: köke ikinci bir dosya eklenince kök değişmesin
        return (p, p.depoKoku.appendingPathComponent(yol))
    }
    /// Değişikliği kaydedip projeyi yeniden okur
    private func degisti(_ p: Proje, _ is_: (inout Proje) -> Void = { _ in }) { var p = projeler.first { $0.id == p.id } ?? p; p.yerelDegisti = true; p.bilgi["depoKoku"] = p.depoKokuAdi; is_(&p); kaydet(p); okunacak.insert(p.id) }

    func dosyaOku(_ id: String, _ yol: String) async throws -> Data {
        let (p, u) = try bul(id, yol)
        guard var a = p.agac, let d = a.eslesen(yol), d.bos == true, ((try? FileManager.default.attributesOfItem(atPath: u.path)[.size]) as? Int) == 0 else { return try Data(contentsOf: u) }
        guard let k = p.depo, let m = MacDeposu.ortak.hesap else { throw Sorun("Bu dosya GitHub'da, telefonda yok. Ayarlar'dan GitHub'da derlemeyi ayarla.") }
        guard d.boy < 10 << 20 else { throw Sorun("Bu dosya telefonda açılamayacak kadar büyük.") }
        let v = try await MacBaglantisi(m).dosya(k.depo, d.sha); try v.write(to: u, options: .atomic)
        a = p.agac ?? a; for y in [yol, yol.precomposedStringWithCanonicalMapping, yol.decomposedStringWithCanonicalMapping] { a.dosyalar[y]?.bos = nil }; try a.kaydet(p.klasor)
        return v
    }
    func dosyaYaz(_ id: String, _ yol: String, _ v: Data, yeni: Bool) throws {
        let (p, u) = try bul(id, yol)
        if yeni, FileManager.default.fileExists(atPath: u.path) { throw Sorun("Bu adda bir dosya zaten var.") }
        try v.write(to: u, options: .atomic); degisti(p) { $0.silinenler.removeAll { $0 == yol } }
    }
    func klasorAc(_ id: String, _ yol: String) throws {
        let (_, u) = try bul(id, yol)
        if FileManager.default.fileExists(atPath: u.path) { throw Sorun("Bu adda bir klasör zaten var.") }
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    }
    func dosyaEkle(_ id: String, _ alt: String, _ l: [URL]) throws {
        for k in l {
            let izin = k.startAccessingSecurityScopedResource(); defer { if izin { k.stopAccessingSecurityScopedResource() } }
            let yol = alt.isEmpty ? k.lastPathComponent : alt + "/" + k.lastPathComponent, (p, u) = try bul(id, yol)
            if FileManager.default.fileExists(atPath: u.path) { try FileManager.default.removeItem(at: u) }
            try FileManager.default.copyItem(at: k, to: u); degisti(p) { $0.silinenler.removeAll { $0 == yol } }
        }
    }
    /// Depoda olan dosyaların silindiği ayrıca not edilir; yüklemede ve derlemede oradan da kalkarlar
    private func depodakiler(_ p: Proje, _ yol: String) -> [String] { (p.agac?.dosyalar.keys.filter { let y = $0.precomposedStringWithCanonicalMapping, a = yol.precomposedStringWithCanonicalMapping; return y == a || y.hasPrefix(a + "/") }).map(Array.init) ?? [] }
    func dosyaSil(_ id: String, _ yol: String) throws {
        let (p, u) = try bul(id, yol), d = depodakiler(p, yol)
        try FileManager.default.removeItem(at: u); degisti(p) { $0.silinenler = Array(Set($0.silinenler + d)).sorted() }
    }
    func dosyaTasi(_ id: String, _ eski: String, _ yeni: String) throws {
        let (p, u) = try bul(id, eski), (_, y) = try bul(id, yeni), d = depodakiler(p, eski)
        if p.agac?.eslesen(eski)?.bos == true, ((try? FileManager.default.attributesOfItem(atPath: u.path)[.size]) as? Int) == 0 { throw Sorun("Bu dosya telefonda yok. Önce açıp indir, sonra adını değiştir.") }
        // Yalnızca büyük küçük harf değişiyorsa aynı dosyadır
        if FileManager.default.fileExists(atPath: y.path), eski.lowercased() != yeni.lowercased() { throw Sorun("Bu ad zaten kullanılıyor.") }
        try FileManager.default.moveItem(at: u, to: y); degisti(p) { $0.silinenler = Array(Set($0.silinenler + d)).filter { $0 != yeni }.sorted() }
    }

    /// Düzenlenen projenin tarifini tazeler: yeni dosyalar derlemeye girer, silinenler çıkar
    func yenidenOku(_ id: String) async {
        guard okunacak.remove(id) != nil, let p = projeler.first(where: { $0.id == id }) else { return }
        let kaynak = p.klasor.appendingPathComponent("kaynak").path
        if p.hafif, p.bilgi["hedefler"] == nil, let m = MacDeposu.ortak.hesap { try? await MacBaglantisi(m).eksikleriIndir(p) }
        guard let b = try? await Task.detached(operation: { try ProjeDeposu.coz(zipa_proje_oku(kaynak)) }).value, var y = projeler.first(where: { $0.id == id }) else { return }
        var yeni = b
        for k in ["secilenAd", "secilenKimlik", "secilenSurum", "secilenApkKimlik", "secilenApkSurum", "seciliHedef", "apk", "guncelleme", "kaynakDepo", "hafif", "yerelDegisti", "silinen", "depoKoku"] { yeni[k] = y.bilgi[k] }
        // Tahmin edilen ad ve kimlik düzenlemeyle değişmesin
        for k in b["tahmin"] as? [String] ?? [] { yeni[k] = y.bilgi[k] ?? yeni[k] }
        if b["tur"] as? String == "Kaynak klasörü" { yeni["ad"] = y.bilgi["ad"] }
        y.bilgi = yeni; kaydet(y)
    }
    func olustur(_ s: Sablon, ad: String, kimlik: String) async throws {
        let klasor = ad.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>.")).joined().trimmingCharacters(in: .whitespaces)
        let id = try await yeniKlasor(ad: ad, kimlik: kimlik) { u in
            let k = u.appendingPathComponent(klasor.isEmpty ? "Uygulama" : klasor, isDirectory: true)
            for (y, m) in s.dosyalar(ad: ad, kimlik: kimlik) {
                let d = k.appendingPathComponent(y); try FileManager.default.createDirectory(at: d.deletingLastPathComponent(), withIntermediateDirectories: true); try Data(m.utf8).write(to: d)
            }
            return try ProjeDeposu.coz(zipa_proje_oku(u.path))
        }
        acilacak = id
    }
}
