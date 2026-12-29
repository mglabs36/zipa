// Bir klasördeki projeyi (XcodeGen, Xcode ya da düz kaynak, Android) tanıyıp Zipa'nın kendi tarifine (zipa.json) çevirir.
#pragma once
#include <algorithm>
#include <functional>
#include <map>
#include <set>
#include "Deger.hpp"
#include "Zip.hpp"

namespace zipa {
class ProjeCevirici {
    fs::path kok, dizin, sinir; Deger notlar = Deger::liste(); std::map<std::string, std::string> ayar;
    std::set<std::string> kaynak, varlik; std::map<std::string, std::string> dosya; // dosya: uygulamadaki yer → projedeki yol
    std::string hedefAdi; Deger ekBilgi = Deger::harita();
    std::string bilgiDosyasi, izinDosyasi, simge; std::set<std::string> baslik; long simgeBoy = 0;

    void not_(const std::string &tur, const std::string &metin) { for (auto &x : notlar.l) if (x["metin"].s == metin) return; Deger d; d.koy("tur", tur); d.koy("metin", metin); notlar.ekle(d); }
    static std::string metin(const fs::path &y) { std::vector<uint8_t> v; dosyaOku(y.string(), v); return std::string(v.begin(), v.end()); }
    static std::string uzanti(const fs::path &p) { std::string u = p.extension().string(); for (auto &c : u) c = tolower(c); return u; }
    std::string goreli(const fs::path &p) const { return p.lexically_normal().lexically_relative(kok.lexically_normal()).generic_string(); }
    /// Proje, zip'ten açılan klasörün dışındaki dosyalara (Zipa'daki başka projelere) uzanamaz.
    bool icinde(const fs::path &p) const { const fs::path r = p.lexically_normal().lexically_relative(sinir); return !r.empty() && *r.begin() != ".."; }
    void disarida(const fs::path &p) { not_("eksik", "Zip'in dışını gösteren yol atlandı: " + goreli(p)); }
    static bool kodMu(const std::string &u) { return u == ".swift" || u == ".m" || u == ".mm" || u == ".c" || u == ".cpp" || u == ".cc" || u == ".cxx"; }
    static bool paketMi(const std::string &u) { return u == ".xcassets" || u == ".xcdatamodeld" || u == ".xcdatamodel" || u == ".bundle" || u == ".framework" || u == ".xcframework" || u == ".icon" || u == ".xcodeproj" || u == ".xcworkspace" || u == ".playground" || u == ".docc" || u == ".scnassets"; }

    /// * ve ** içeren XcodeGen desenleri
    static bool uyar(const std::string &d, const std::string &y) {
        if (d.size() > 1000) return false; int adim = 0; // bozuk desen sonsuza dek denenmesin
        std::function<bool(size_t, size_t)> f = [&](size_t a, size_t b) -> bool {
            if (++adim > 100000) return false;
            if (a == d.size()) return b == y.size() || y[b] == '/';
            if (d.compare(a, 3, "**/") == 0) { if (f(a + 3, b)) return true; for (size_t k = b; k < y.size(); k++) if (y[k] == '/' && f(a + 3, k + 1)) return true; return false; }
            if (d.compare(a, 2, "**") == 0) return true;
            if (d[a] == '*') { for (size_t k = b;; k++) { if (f(a + 1, k)) return true; if (k >= y.size() || y[k] == '/') return false; } }
            return b < y.size() && (d[a] == '?' ? y[b] != '/' : d[a] == y[b]) && f(a + 1, b + 1);
        }; return f(0, 0);
    }

    /// Değişkenleri yerine koyar: $(AD), ${AD}, $(AD:rfc1034identifier)
    mutable int acilan = 0; // birbirini çoğaltan değişkenler belleği doldurmasın
    std::string ac(const std::string &s, int derin = 0) const {
        if (derin == 0) acilan = 0; if (derin > 12) return s; std::string o; if (++acilan > 1000) return o;
        for (size_t i = 0; i < s.size() && (derin == 0 || (o.size() < 65536 && acilan <= 1000)); i++) {
            if (s[i] != '$' || i + 1 >= s.size() || (s[i + 1] != '(' && s[i + 1] != '{')) { o += s[i]; continue; }
            size_t b = s.find(s[i + 1] == '(' ? ')' : '}', i); if (b == std::string::npos) { o += s.substr(i); break; }
            std::string a = s.substr(i + 2, b - i - 2), ek; size_t k = a.find(':'); if (k != std::string::npos) { ek = a.substr(k + 1); a = a.substr(0, k); }
            auto it = ayar.find(a); std::string v = a == "inherited" || it == ayar.end() ? "" : ac(it->second, derin + 1);
            if (ek.find("rfc1034identifier") != std::string::npos) for (auto &c : v) if (!isalnum((unsigned char)c) && c != '.' && c != '-') c = '-';
            if (ek.find("c99extidentifier") != std::string::npos) for (auto &c : v) if (!isalnum((unsigned char)c)) c = '_';
            o += v; i = b;
        } return o;
    }
    std::string a(const char *ad, const std::string &yoksa = "") const { auto it = ayar.find(ad); if (it == ayar.end()) return yoksa; std::string v = ac(it->second); return v.empty() ? yoksa : v; }
    void ayarKoy(const Deger &d) { for (auto &[k, v] : d.h) { if (k == "base" || k == "configs" || k == "groups" || k.find('[') != std::string::npos) continue; std::string s; for (auto &x : v.hepsi()) s += (s.empty() ? "" : " ") + (x.tur == Deger::Mantik ? std::string(x.s == "true" ? "YES" : "NO") : x.s); size_t m = s.find("$(inherited)"); if (m != std::string::npos) s.replace(m, 12, ayar.count(k) ? ayar[k] : ""); ayar[k] = s; } }

    /// Dosyayı türüne göre yerine koyar. yer: uygulama içindeki klasör öneki.
    void ekle(const fs::path &p, const std::string &evre = "") {
        const std::string u = uzanti(p), g = goreli(p), ad = p.filename().string(); std::error_code h;
        if (!icinde(p)) { disarida(p); return; }
        if (!fs::exists(p, h)) { not_("eksik", "Eksik dosya: " + g + ". Büyük ihtimalle derlemeden önce çalışan bir betik üretiyor."); return; }
        if (evre == "none" || evre == "headers") return;
        if (evre != "resources" && kodMu(u)) { kaynak.insert(g); return; }
        if (u == ".xcassets") { varlik.insert(g); varlikAc(p); return; }
        if (u == ".storyboard" || u == ".xib") { if (ad.find("LaunchScreen") == std::string::npos && ad.find("Launch Screen") == std::string::npos) not_("olmaz", "Arayüz dosyası henüz çevrilemiyor: " + ad); return; }
        if (u == ".xcdatamodeld" || u == ".xcdatamodel") { not_("olmaz", "Core Data modeli henüz çevrilemiyor: " + ad); return; }
        if (u == ".metal") { not_("olmaz", "Metal gölgelendiricisi derlenemiyor: " + ad); return; }
        if (u == ".xcstrings") { not_("uyari", "Çeviri kataloğu (" + ad + ") henüz kullanılmıyor, metinler ana dilde görünür."); return; }
        if (u == ".icon") { not_("uyari", "Icon Composer simgesi (" + ad + ") kullanılamıyor, varsa Assets içindeki simge kullanılır."); return; }
        if (u == ".intentdefinition") { not_("olmaz", "Siri niyet tanımı derlenemiyor: " + ad); return; }
        if (u == ".framework" || u == ".xcframework" || u == ".a") { not_("olmaz", "Hazır kütüphane bağlanamıyor: " + ad); return; }
        if (u == ".h" || u == ".hpp") { baslik.insert(goreli(p.parent_path())); return; }
        if (u == ".pch" || u == ".modulemap" || u == ".xcconfig" || u == ".entitlements" || u == ".gpx" || u == ".xctestplan" || u == ".docc" || u == ".playground" || u == ".xcodeproj" || u == ".xcworkspace") return;
        if (g == bilgiDosyasi || (evre.empty() && (ad == "Info.plist" || ad == ".gitignore" || u == ".md"))) return;
        if (fs::is_directory(p, h)) { for (const auto &x : fs::recursive_directory_iterator(p, h)) if (x.is_regular_file()) dosya[ad + "/" + x.path().lexically_relative(p).generic_string()] = goreli(x.path()); return; }
        std::string yer = ad; for (const auto &b : p.parent_path()) if (uzanti(b) == ".lproj") yer = b.string() + "/" + ad;
        dosya[yer] = g;
    }
    /// Xcode'un Assets.car dosyası yerine resimler tek tek uygulamaya konur; iOS bunları da adıyla bulur.
    void varlikAc(const fs::path &p) {
        std::error_code h; for (const auto &x : fs::recursive_directory_iterator(p, h)) {
            if (!x.is_directory()) continue; const std::string u = uzanti(x.path()), ad = x.path().stem().string(); const bool sim = u == ".appiconset", res = u == ".imageset";
            if (u == ".colorset") { not_("uyari", "Assets içindeki renkler henüz kullanılmıyor: " + ad); continue; }
            if (u == ".dataset" || u == ".symbolset") { not_("uyari", "Assets içindeki bu öğe henüz kullanılmıyor: " + ad); continue; }
            if (!sim && !res) continue;
            const std::string cj = metin(x.path() / "Contents.json"); if (cj.size() > 1 << 20) continue; const Deger j = Yaml::jsonOku(cj);
            for (auto &r : j["images"].l) { const std::string f = r["filename"].s; if (f.empty() || r["appearances"].var()) continue; const fs::path y = x.path() / f; const std::string e = uzanti(y); if (!icinde(y) || !fs::exists(y, h)) continue;
                if (sim) { const long b = long(fs::file_size(y, h)); if (ad == a("ASSETCATALOG_COMPILER_APPICON_NAME", "AppIcon") && e == ".png" && b > simgeBoy) { simge = goreli(y); simgeBoy = b; } continue; }
                if (e != ".png" && e != ".jpg" && e != ".jpeg") { not_("uyari", "Yalnızca PNG ve JPG resimler kullanılabiliyor: " + ad); continue; }
                const std::string o = r["scale"].s; dosya[ad + (o == "2x" ? "@2x" : o == "3x" ? "@3x" : "") + (r["idiom"].s == "ipad" ? "~ipad" : "") + e] = goreli(y); } }
    }
    void klasorEkle(const fs::path &p, const std::vector<std::string> &haric, const std::vector<std::string> &dahil = {}, const std::string &evre = "") {
        std::error_code h; if (!icinde(p) || !fs::is_directory(p, h) || paketMi(uzanti(p))) { ekle(p, evre); return; }
        std::vector<fs::path> ic; for (const auto &x : fs::directory_iterator(p, h)) ic.push_back(x.path()); std::sort(ic.begin(), ic.end());
        std::function<void(const fs::path &)> gez = [&](const fs::path &x) {
            const std::string r = x.lexically_relative(p).generic_string(), ad = x.filename().string(); if (ad[0] == '.') return; for (auto &d : haric) if (uyar(d, r)) return;
            if (fs::is_directory(x, h) && !paketMi(uzanti(x))) { std::vector<fs::path> v; for (const auto &y : fs::directory_iterator(x, h)) v.push_back(y.path()); std::sort(v.begin(), v.end()); for (auto &y : v) gez(y); return; }
            if (!dahil.empty()) { bool b = false; for (auto &d : dahil) b |= uyar(d, r); if (!b) return; } ekle(x, evre); };
        for (auto &x : ic) gez(x);
    }

    void varsayilanlar(const std::string &ad) { hedefAdi = ad; ayar["TARGET_NAME"] = ad; if (!ayar.count("PRODUCT_NAME")) ayar["PRODUCT_NAME"] = "$(TARGET_NAME)"; if (!ayar.count("PRODUCT_MODULE_NAME")) ayar["PRODUCT_MODULE_NAME"] = "$(PRODUCT_NAME:c99extidentifier)"; ayar["EXECUTABLE_NAME"] = "Uygulama"; ayar["SRCROOT"] = ayar["PROJECT_DIR"] = "."; if (!ayar.count("DEVELOPMENT_LANGUAGE")) ayar["DEVELOPMENT_LANGUAGE"] = "en"; ayar["PRODUCT_BUNDLE_PACKAGE_TYPE"] = "APPL"; }

    void izinNotu() { not_("uyari", "Özel izinler (App Groups gibi) imzaya henüz eklenmiyor."); }

    // ---- XcodeGen ----
    bool yamlProje(const fs::path &y) {
        Deger p = Yaml::oku(metin(y)); const Deger &hedefler = p["targets"]; const std::pair<std::string, Deger> *h = nullptr; int uyg = 0;
        for (auto &x : hedefler.h) if (x.second["type"].s == "application") { uyg++; if (!h || (h->second["platform"].s != "iOS" && x.second["platform"].s == "iOS")) h = &x; }
        if (!h) { not_("olmaz", "project.yml içinde iOS uygulaması bulunamadı."); return false; }
        if (uyg > 1) not_("uyari", "Projede birden fazla uygulama var, \"" + h->first + "\" seçildi.");
        const Deger &t = h->second; if (p["include"].var()) not_("uyari", "project.yml başka dosyalar içeriyor (include), onlar okunmadı.");
        auto ayarlar = [&](const Deger &s) { if (!s["base"].var() && !s["configs"].var()) ayarKoy(s); ayarKoy(s["base"]); for (auto &c : s["configs"].h) { std::string k = c.first; for (auto &x : k) x = tolower(x); if (k.find("release") != std::string::npos) ayarKoy(c.second); } };
        const Deger &o = p["options"]; if (o["developmentLanguage"].var()) ayar["DEVELOPMENT_LANGUAGE"] = o["developmentLanguage"].s;
        auto surum = [](const Deger &d) { return d.harita_mi() ? d["iOS"].s : d.s; }; if (surum(o["deploymentTarget"]).size()) ayar["IPHONEOS_DEPLOYMENT_TARGET"] = surum(o["deploymentTarget"]);
        ayarlar(p["settings"]); if (surum(t["deploymentTarget"]).size()) ayar["IPHONEOS_DEPLOYMENT_TARGET"] = surum(t["deploymentTarget"]); ayarlar(t["settings"]); varsayilanlar(h->first);
        if (!ayar.count("PRODUCT_BUNDLE_IDENTIFIER") && o["bundleIdPrefix"].var()) ayar["PRODUCT_BUNDLE_IDENTIFIER"] = o["bundleIdPrefix"].s + "." + h->first;
        const fs::path d = dizin = y.parent_path(); if (ayar.count("INFOPLIST_FILE")) bilgiDosyasi = goreli(d / a("INFOPLIST_FILE")); if (ayar.count("CODE_SIGN_ENTITLEMENTS")) izinDosyasi = goreli(d / a("CODE_SIGN_ENTITLEMENTS"));
        if (izinDosyasi.size() || t["entitlements"]["properties"].var()) izinNotu();
        if (t["info"]["properties"].var()) ekBilgi = t["info"]["properties"];
        auto liste = [](const Deger &x) { std::vector<std::string> v; for (auto &y : x.hepsi()) v.push_back(y.s); return v; };
        auto kaynaklar = [&](const Deger &l, const std::string &evre) { for (auto &x : l.hepsi()) { const std::string yol = x.harita_mi() ? x["path"].s : x.s; if (yol.empty()) continue; const fs::path tam = d / ac(yol); std::error_code e; if (!icinde(tam)) { disarida(tam); continue; } if (!fs::exists(tam, e) && x["optional"].s == "true") continue; const std::string b = x["buildPhase"].harita_mi() ? "resources" : x["buildPhase"].var() ? x["buildPhase"].s : evre; if (x["type"].s == "folder") { if (fs::is_directory(tam, e)) { for (const auto &f : fs::recursive_directory_iterator(tam, e)) if (f.is_regular_file()) dosya[tam.filename().string() + "/" + f.path().lexically_relative(tam).generic_string()] = goreli(f.path()); } else ekle(tam, "resources"); continue; } klasorEkle(tam, liste(x["excludes"]), liste(x["includes"]), b); } };
        kaynaklar(t["sources"], ""); kaynaklar(t["resources"], "resources");
        for (auto &x : t["dependencies"].hepsi()) {
            if (x["target"].var()) { const Deger &e = hedefler[x["target"].s]; const std::string tur = e["type"].s; if (tur.find("extension") != std::string::npos) not_("uyari", "Eklenti (widget gibi) şimdilik dahil edilmiyor: " + x["target"].s); else if (tur != "application") not_("olmaz", "Ayrı kütüphane hedefi henüz derlenemiyor: " + x["target"].s); }
            if (x["package"].var()) not_("olmaz", "Dış Swift paketi henüz desteklenmiyor: " + x["package"].s); if (x["framework"].var() || x["carthage"].var()) not_("olmaz", "Hazır kütüphane bağlanamıyor: " + x["framework"].s + x["carthage"].s); }
        for (const char *k : {"preBuildScripts", "prebuildScripts", "postCompileScripts", "postBuildScripts"}) if (t[k].var()) not_("uyari", "Derleme betikleri telefonda çalışmaz, atlandı.");
        return true;
    }

    // ---- Xcode ----
    bool xcodeProje(const fs::path &x) {
        const Deger p = EskiPlist::oku(metin(x / "project.pbxproj")); const Deger &n = p["objects"]; std::map<std::string, const Deger *> nesne; for (auto &k : n.h) nesne[k.first] = &k.second;
        static const Deger yok; auto bul = [&](const std::string &id) -> const Deger & { auto it = nesne.find(id); return it == nesne.end() ? yok : *it->second; };
        const Deger &proje = bul(p["rootObject"].s); const Deger *h = nullptr; int uyg = 0;
        for (auto &t : proje["targets"].l) { const Deger &d = bul(t.s); if (d["productType"].s == "com.apple.product-type.application") { uyg++; if (!h) h = &d; } }
        if (!h) { not_("olmaz", "Xcode projesinde uygulama hedefi bulunamadı."); return false; } if (uyg > 1) not_("uyari", "Projede birden fazla uygulama var, \"" + (*h)["name"].s + "\" seçildi.");
        fs::path d = x.parent_path(); if (proje["projectDirPath"].s.size()) d /= proje["projectDirPath"].s; if (proje["projectRoot"].s.size()) d /= proje["projectRoot"].s; dizin = d;
        // dosyaların yolu üst gruplarından gelir
        std::map<std::string, std::string> ust; for (auto &k : n.h) for (auto &c : k.second["children"].l) ust[c.s] = k.first;
        std::function<fs::path(const std::string &, int)> yol = [&](const std::string &id, int derin) -> fs::path { const Deger &o = bul(id); const std::string a = o["path"].s, s = o["sourceTree"].s; if (derin > 40 || s == "SOURCE_ROOT") return d / a; if (s == "<absolute>") return a; auto it = ust.find(id); const fs::path b = it == ust.end() ? d : yol(it->second, derin + 1); return a.empty() ? b : b / a; };
        auto ayarlar = [&](const Deger &hd) { const Deger &l = bul(hd["buildConfigurationList"].s); const Deger *s = nullptr; for (auto &c : l["buildConfigurations"].l) { const Deger &k = bul(c.s); if (!s || k["name"].s == "Release") s = &k; } if (!s) return; const std::string t = (*s)["baseConfigurationReference"].s; if (t.size() && icinde(yol(t, 0))) { const std::string m = metin(yol(t, 0)); size_t b = 0; while (b < m.size()) { size_t e = m.find('\n', b); if (e == std::string::npos) e = m.size(); std::string r = m.substr(b, e - b); b = e + 1; size_t c = r.find("//"); if (c != std::string::npos) r = r.substr(0, c); size_t q = r.find('='); if (q == std::string::npos || r[0] == '#' || r.find('[') < q) continue; auto kirp = [](std::string z) { size_t i = z.find_first_not_of(" \t\r"), j = z.find_last_not_of(" \t\r;"); return i == std::string::npos ? std::string() : z.substr(i, j - i + 1); }; ayar[kirp(r.substr(0, q))] = kirp(r.substr(q + 1)); } } ayarKoy((*s)["buildSettings"]); };
        if (proje["developmentRegion"].s.size()) ayar["DEVELOPMENT_LANGUAGE"] = proje["developmentRegion"].s; ayarlar(proje); ayarlar(*h); varsayilanlar((*h)["name"].s); ayar["PROJECT_NAME"] = x.stem().string();
        if (ayar.count("INFOPLIST_FILE")) bilgiDosyasi = goreli(d / a("INFOPLIST_FILE")); if (ayar.count("CODE_SIGN_ENTITLEMENTS")) izinDosyasi = goreli(d / a("CODE_SIGN_ENTITLEMENTS"));
        if (izinDosyasi.size()) izinNotu();
        for (auto &e : (*h)["buildPhases"].l) { const Deger &f = bul(e.s); const std::string tur = f["isa"].s;
            if (tur == "PBXShellScriptBuildPhase") { not_("uyari", "Derleme betikleri telefonda çalışmaz, atlandı."); continue; }
            const bool kod = tur == "PBXSourcesBuildPhase", kay = tur == "PBXResourcesBuildPhase", fw = tur == "PBXFrameworksBuildPhase"; if (!kod && !kay && !fw) continue;
            for (auto &b : f["files"].l) { const Deger &bf = bul(b.s); const std::string r = bf["fileRef"].s; if (fw) { if (bf["productRef"].s.size()) not_("olmaz", "Dış Swift paketi henüz desteklenmiyor: " + bul(bf["productRef"].s)["productName"].s); else if (r.size()) { const Deger &o = bul(r); if (o["sourceTree"].s != "SDKROOT" && o["sourceTree"].s != "DEVELOPER_DIR") not_("olmaz", "Hazır kütüphane bağlanamıyor: " + (o["name"].s.size() ? o["name"].s : o["path"].s)); } continue; }
                if (r.empty()) continue; const Deger &o = bul(r); if (o["isa"].s == "PBXVariantGroup" || o["isa"].s == "XCVersionGroup") { if (o["isa"].s == "XCVersionGroup") ekle(yol(r, 0)); else for (auto &c : o["children"].l) ekle(yol(c.s, 0), kay ? "resources" : ""); } else ekle(yol(r, 0), kay ? "resources" : ""); } }
        for (auto &g : (*h)["fileSystemSynchronizedGroups"].l) { const Deger &o = bul(g.s); std::vector<std::string> haric; for (auto &e : o["exceptions"].l) { const Deger &i = bul(e.s); if (&bul(i["target"].s) == h) for (auto &m : i["membershipExceptions"].l) haric.push_back(m.s); } klasorEkle(yol(g.s, 0), haric); }
        for (auto &b : (*h)["dependencies"].l) { const Deger &t = bul(bul(b.s)["target"].s); if (t["productType"].s.find("extension") != std::string::npos) not_("uyari", "Eklenti (widget gibi) şimdilik dahil edilmiyor: " + t["name"].s); }
        for (auto &b : (*h)["packageProductDependencies"].l) not_("olmaz", "Dış Swift paketi henüz desteklenmiyor: " + bul(b.s)["productName"].s);
        return true;
    }

    /// Kodun kullandığı modüller. Yorumlar ve metinler atlanır.
    std::set<std::string> moduller() const {
        std::set<std::string> r; for (auto &k : kaynak) { const std::string m = metin(kok / k); const bool sw = uzanti(k) == ".swift"; bool yorum = false; size_t b = 0;
            while (b < m.size()) { size_t e = m.find('\n', b); if (e == std::string::npos) e = m.size(); std::string s = m.substr(b, e - b); b = e + 1; if (yorum) { size_t y = s.find("*/"); if (y == std::string::npos) continue; s = s.substr(y + 2); yorum = false; } size_t i = s.find_first_not_of(" \t"); if (i == std::string::npos) continue; s = s.substr(i); if (s.rfind("/*", 0) == 0 && s.find("*/") == std::string::npos) { yorum = true; continue; }
                auto ad = [&](size_t j) { std::string o; while (j < s.size() && (isalnum((unsigned char)s[j]) || s[j] == '_')) o += s[j++]; return o; };
                if (sw) { while (!s.empty() && s[0] == '@') { size_t j = s.find(' '); if (j == std::string::npos) break; s = s.substr(s.find_first_not_of(' ', j) == std::string::npos ? s.size() : s.find_first_not_of(' ', j)); } for (const char *o : {"public ", "internal ", "private ", "fileprivate ", "package "}) if (s.rfind(o, 0) == 0) s = s.substr(strlen(o)); if (s.rfind("import ", 0) != 0) continue; size_t j = 7; for (const char *t : {"struct ", "class ", "enum ", "func ", "protocol ", "typealias ", "var ", "let "}) if (s.compare(j, strlen(t), t) == 0) j += strlen(t); r.insert(ad(j)); }
                else if (s.rfind("@import ", 0) == 0) r.insert(ad(8)); else if (s.rfind("#import <", 0) == 0 || s.rfind("#include <", 0) == 0) { size_t j = s.find('<') + 1, y = s.find('/', j), k2 = s.find('>', j); if (y != std::string::npos && y < k2 && isupper((unsigned char)s[j])) r.insert(ad(j)); } } }
        r.erase(""); r.erase("Swift"); r.erase(a("PRODUCT_MODULE_NAME")); return r;
    }
    // ---- Flutter, React Native, Expo, Capacitor ve düz web projeleri ----
    static std::string arada(const std::string &m, const std::string &a, const std::string &b, size_t yer = 0) { const size_t i = m.find(a, yer); if (i == std::string::npos) return ""; const size_t k = i + a.size(), j = m.find(b, k); return j == std::string::npos || j - k > 200 ? "" : m.substr(k, j - k); }
    static std::string kirpik(std::string s) { const size_t a = s.find_first_not_of(" \t\r\n\"'"), b = s.find_last_not_of(" \t\r\n\"',"); return a == std::string::npos ? "" : s.substr(a, b - a + 1); }
    static Deger jsonDosya(const fs::path &p) { std::error_code h; if (!fs::is_regular_file(p, h) || fs::file_size(p, h) > 1 << 20) return {}; return Yaml::jsonOku(metin(p)); }
    static std::string kucukMetin(const fs::path &p) { std::error_code h; if (!fs::is_regular_file(p, h) || fs::file_size(p, h) > 1 << 20) return ""; return metin(p); }
    /// capacitor.config.ts ve benzerlerinde  ad: 'değer'
    static std::string tsDeger(const std::string &m, const std::string &ad) { const size_t i = m.find(ad); if (i == std::string::npos) return ""; const size_t q = m.find_first_of("'\"`", m.find(':', i)); if (q == std::string::npos) return ""; const size_t s = m.find(m[q], q + 1); return s == std::string::npos || s - q > 200 ? "" : m.substr(q + 1, s - q - 1); }
    static bool kimlikMi(const std::string &k) { if (k.empty() || k.find('.') == std::string::npos || k.front() == '.' || k.back() == '.') return false; for (char c : k) if (!isalnum((unsigned char)c) && c != '.' && c != '-') return false; return true; }
    static bool ornekKimlik(const std::string &k) { return !kimlikMi(k) || k.rfind("com.example.", 0) == 0 || k.rfind("org.reactjs.native.example.", 0) == 0 || k.rfind("com.anonymous.", 0) == 0 || k == "io.ionic.starter"; }
    static std::string surumMu(const std::string &s) { const std::string v = s.substr(0, s.find_first_of("+-")); int nokta = 0; if (v.empty() || !isdigit((unsigned char)v[0]) || v.back() == '.') return ""; for (char c : v) { if (c == '.') nokta++; else if (!isdigit((unsigned char)c)) return ""; } return nokta < 3 ? v : ""; }
    /// Kare PNG'nin kenarı, değilse 0
    static long pngBoyu(const fs::path &p) { FILE *f = fopen(p.string().c_str(), "rb"); if (!f) return 0; unsigned char b[24]; const bool t = fread(b, 1, 24, f) == 24 && memcmp(b, "\x89PNG", 4) == 0; fclose(f); if (!t) return 0; auto n = [&](int i) { return long(b[i]) << 24 | b[i + 1] << 16 | b[i + 2] << 8 | b[i + 3]; }; return n(16) == n(20) ? n(16) : 0; }

    /// project.godot ve export_presets.cfg: bölümdeki  ad="değer"
    static std::string cfgDeger(const std::string &m, const std::string &ad, size_t yer = 0) { const std::string a = "\n" + ad + "="; const size_t i = m.find(a, yer); if (i == std::string::npos) return ""; const size_t b = i + a.size(), s = m.find('\n', b); return kirpik(m.substr(b, s == std::string::npos ? s : s - b)); }

    struct Cerceve { std::string no, tur; fs::path kok; };
    using Liste = std::vector<std::pair<int, fs::path>>;
    static bool altinda(const fs::path &p, const fs::path &k) { const fs::path r = p.lexically_relative(k); return !r.empty() && *r.begin() != ".."; }
    static Cerceve cerceveBul(const Liste &d, const fs::path &yml, const fs::path &xc, const fs::path &ilkKod, const fs::path &klasor) {
        std::error_code h; bool hazirlik = false; int derinlik = 99; fs::path yapi, sayfa; Cerceve c; const fs::path yerli = !yml.empty() ? yml : xc;
        for (auto &[derin, p] : d) {
            const std::string ad = p.filename().string(); hazirlik |= ad == "zipa-once.sh"; Cerceve b;
            if (ad == "pubspec.yaml") { const std::string m = kucukMetin(p); if (m.find("sdk: flutter") != std::string::npos) b = {"flutter", "Flutter", p.parent_path()}; }
            else if (ad == "capacitor.config.json" || ad == "capacitor.config.ts" || ad == "capacitor.config.js") { bool ic = false; for (const auto &x : p.lexically_relative(klasor)) ic |= x == "ios" || x == "android"; if (!ic) b = {"capacitor", "Capacitor", p.parent_path()}; }
            else if (ad == "project.godot") b = {"godot", "Godot", p.parent_path()};
            else if (ad == "package.json") { const Deger j = jsonDosya(p); const Deger &g = j["dependencies"]; if (g["expo"].var()) b = {"expo", "Expo (React Native)", p.parent_path()}; else if (g["react-native"].var()) b = {"react-native", "React Native", p.parent_path()};
                if (yapi.empty() && j["scripts"]["build"].var()) { bool web = fs::exists(p.parent_path() / "index.html", h) || fs::exists(p.parent_path() / "public" / "index.html", h) || fs::exists(p.parent_path() / "src" / "index.html", h); for (const char *x : {"next", "nuxt", "astro", "@sveltejs/kit", "gatsby", "vite", "@11ty/eleventy"}) web |= g[x].var() || j["devDependencies"][x].var(); if (web) yapi = p.parent_path(); } }
            else if (ad == "index.html" && sayfa.empty() && p.generic_string().find("/src/main/") == std::string::npos) sayfa = p.parent_path();
            if (!b.no.empty() && derin < derinlik) { c = b; derinlik = derin; }
        }
        if (!c.no.empty()) { // yanındaki başka bir yerli uygulama daha üstteyse asıl proje odur
            if (!yerli.empty() && !altinda(yerli, c.kok)) c = {}; else if (!yerli.empty() && hazirlik) c = {}; else return c; }
        if (!yerli.empty() || !ilkKod.empty()) return {};
        if (!yapi.empty() && (sayfa.empty() || altinda(sayfa, yapi) || std::distance(yapi.begin(), yapi.end()) <= std::distance(sayfa.begin(), sayfa.end()))) return {"web", "Web uygulaması", yapi};
        if (!sayfa.empty()) return {"web", "Web uygulaması", sayfa}; return {};
    }
    /// Bu projeler telefonda derlenmez; ad, kimlik, sürüm ve simge ayar dosyalarından okunur, kalanını Mac'teki turler.sh yapar.
    static Deger cerceveCevir(const Cerceve &c, const Liste &d, const fs::path &klasor) {
        std::error_code h; std::string ad, kimlik, surum, hedef, simge, enDusuk; Deger notlar = Deger::liste(), tahmin = Deger::liste();
        auto not_ = [&](const char *t, const std::string &m) { Deger n; n.koy("tur", t); n.koy("metin", m); notlar.ekle(n); }; not_("olmaz", c.tur + " projesi Mac'te derlenir.");
        auto bos = [](std::string &x, const std::string &y) { if (x.empty()) x = kirpik(y); };
        const Deger pj = jsonDosya(c.kok / "package.json"), aj = jsonDosya(c.kok / "app.json");
        if (c.no != "web") for (auto &[derin, p] : d) { // hazır ios klasörü varsa asıl bilgi oradadır
            if (uzanti(p) != ".xcodeproj" || p.filename() == "Pods.xcodeproj" || !altinda(p, c.kok / "ios") || !fs::exists(p / "project.pbxproj", h)) continue;
            ProjeCevirici i; i.sinir = klasor.lexically_normal(); i.kok = p.parent_path(); if (!i.xcodeProje(p)) continue;
            hedef = i.hedefAdi; const std::string k = i.a("PRODUCT_BUNDLE_IDENTIFIER"); if (kimlikMi(k)) kimlik = k; surum = surumMu(i.a("MARKETING_VERSION")); enDusuk = i.a("IPHONEOS_DEPLOYMENT_TARGET"); if (i.simge.size()) simge = (i.kok / i.simge).lexically_normal().lexically_relative(c.kok.lexically_normal()).generic_string();
            ad = i.a("INFOPLIST_KEY_CFBundleDisplayName"); if (i.bilgiDosyasi.size() && i.icinde(i.kok / i.bilgiDosyasi)) { const std::string m = kucukMetin(i.kok / i.bilgiDosyasi); const size_t y = m.find("<key>CFBundleDisplayName</key>"); if (y != std::string::npos) bos(ad, arada(m, "<string>", "</string>", y)); } if (ad.find("$(") != std::string::npos) ad = i.ac(ad); break; }
        if (c.no == "flutter") { const Deger y = Yaml::oku(kucukMetin(c.kok / "pubspec.yaml")); bos(ad, y["name"].s); surum = surumMu(y["version"].s); }
        else if (c.no == "capacitor") { const Deger j = jsonDosya(c.kok / "capacitor.config.json"); std::string m = kucukMetin(c.kok / "capacitor.config.ts"); if (m.empty()) m = kucukMetin(c.kok / "capacitor.config.js"); bos(ad, j["appName"].s); bos(ad, tsDeger(m, "appName")); std::string k = j["appId"].s; if (k.empty()) k = tsDeger(m, "appId"); if (kimlik.empty() && kimlikMi(k)) kimlik = k; }
        else if (c.no == "expo") { const Deger &e = aj["expo"]; bos(ad, e["name"].s); const std::string k = e["ios"]["bundleIdentifier"].s; if (kimlik.empty() && kimlikMi(k)) kimlik = k; if (surum.empty()) surum = surumMu(e["version"].s); const std::string s = e["icon"].s; if (simge.empty() && s.size() && altinda(c.kok / s, klasor) && pngBoyu(c.kok / s)) simge = fs::path(s).lexically_normal().generic_string(); }
        else if (c.no == "godot") {
            const std::string m = "\n" + kucukMetin(c.kok / "project.godot"), x = "\n" + kucukMetin(c.kok / "export_presets.cfg"); auto hata = [](const char *y) { Deger s = Deger::harita(); s.koy("hata", y); return s; };
            if (atoi(cfgDeger(m, "config_version").c_str()) < 5) return hata("Bu proje Godot 3 ile yapılmış. Godot 4'te açıp kaydet, sonra yeniden ekle.");
            const std::string oz = cfgDeger(m, "config/features"); if (oz.find("C#") != std::string::npos) return hata("C# kullanan Godot projeleri henüz derlenemiyor. GDScript projeleri derlenir.");
            bos(ad, cfgDeger(m, "config/name")); size_t y = x.find("\nplatform=\"iOS\""); if (y != std::string::npos) { const std::string k = cfgDeger(x, "application/bundle_identifier", y); if (kimlikMi(k)) kimlik = k; surum = surumMu(cfgDeger(x, "application/short_version", y)); }
            if (const std::string v = surumMu(cfgDeger(m, "config/version")); surum.empty()) surum = v;
            std::string s = cfgDeger(m, "config/icon"); if (s.rfind("res://", 0) == 0) { s = s.substr(6); if (altinda(c.kok / s, klasor) && pngBoyu(c.kok / s)) simge = fs::path(s).lexically_normal().generic_string(); } }
        else if (c.no == "react-native") { bos(ad, aj["displayName"].s); bos(ad, aj["name"].s); if (hedef.empty() && !fs::is_directory(c.kok / "android", h)) { Deger s = Deger::harita(); s.koy("hata", "React Native projesinde ios ve android klasörü yok. Zip'e onları da ekle."); return s; } }
        else { std::string m; for (auto &[derin, p] : d) if (altinda(p, c.kok) && p.filename() == "index.html") { m = kucukMetin(p); break; } bos(ad, arada(m, "<title>", "</title>"));
            for (auto &[derin, p] : d) if (altinda(p, c.kok) && (uzanti(p) == ".webmanifest" || p.filename() == "manifest.json")) { const Deger j = jsonDosya(p); if (j["short_name"].s.size()) ad = j["short_name"].s; break; }
            if (kucukMetin(c.kok / "config.xml").find("cordova") != std::string::npos || kucukMetin(c.kok.parent_path() / "config.xml").find("cordova") != std::string::npos) not_("eksik", "Cordova projesi: sayfalar çalışır, Cordova eklentileri çalışmaz."); }
        if (surum.empty()) surum = surumMu(pj["version"].s); if (surum.find_first_of("123456789") == std::string::npos) surum = "1.0"; /* şablonlar 0.0.0 yazar */
        if (ad.size() > 60) ad.clear(); if (ad.empty()) { ad = c.kok.filename().string(); tahmin.ekle("ad"); }
        if (ornekKimlik(kimlik)) { std::string t; for (unsigned char x : ad) if (x < 128 && isalnum(x)) t += char(tolower(x)); kimlik = "com.mglabs." + (t.empty() ? std::string("uygulama") : t); tahmin.ekle("kimlik"); }
        if (simge.empty()) { long en = 119; for (auto &[derin, p] : d) { if (uzanti(p) != ".png" || !altinda(p, c.kok)) continue; std::string a = p.filename().string(); for (auto &x : a) x = tolower(x); if ((a.find("icon") == std::string::npos && a.rfind("logo", 0) != 0) || a.find("splash") != std::string::npos || a.find("favicon") != std::string::npos || a.find("foreground") != std::string::npos || a.find("background") != std::string::npos || a.find("monochrome") != std::string::npos) continue; const long b = pngBoyu(p); if (b > en) { en = b; simge = p.lexically_normal().lexically_relative(c.kok.lexically_normal()).generic_string(); } } }
        Deger hedefler = Deger::liste(); if (c.no != "react-native" || !hedef.empty()) hedefler.ekle("ios"); if (c.no != "react-native" || fs::is_directory(c.kok / "android", h)) hedefler.ekle("apk");
        std::string apkKimlik = c.no == "expo" ? aj["expo"]["android"]["package"].s : ""; if (c.no == "godot") { const std::string x = "\n" + kucukMetin(c.kok / "export_presets.cfg"); if (size_t y = x.find("\nplatform=\"Android\""); y != std::string::npos) apkKimlik = cfgDeger(x, "package/unique_name", y); }
        std::string giris = c.no == "flutter" ? "pubspec.yaml" : c.no == "godot" ? "project.godot" : fs::exists(c.kok / "package.json", h) ? "package.json" : "index.html"; Deger k = Deger::liste(); k.ekle(giris);
        Deger s = Deger::harita(); s.koy("bicim", "1"); s.koy("tur", c.tur); s.koy("cerceve", c.no); s.koy("kok", c.kok.lexically_normal().lexically_relative(klasor.lexically_normal()).generic_string()); s.koy("hedef", hedef.empty() ? c.no : hedef); s.koy("ad", ad); s.koy("kimlik", kimlik); s.koy("tahmin", tahmin);
        s.koy("modul", "Uygulama"); s.koy("surum", surum); s.koy("derlemeNo", "1"); s.koy("enDusuk", enDusuk.empty() || enDusuk.find('$') != std::string::npos ? "16.0" : enDusuk); s.koy("cihaz", "1"); s.koy("swift", "5.0"); s.koy("kaynaklar", k); s.koy("varliklar", Deger::liste()); s.koy("moduller", Deger::liste()); s.koy("dosyalar", Deger::harita()); s.koy("basliklar", Deger::liste()); s.koy("ekBilgi", Deger::harita()); s.koy("ayarlar", Deger::harita()); if (simge.size()) s.koy("simgeDosyasi", simge); s.koy("notlar", notlar); s.koy("hedefler", hedefler); if (!ornekKimlik(apkKimlik)) s.koy("apkKimlik", apkKimlik); return s;
    }

    // ---- Android ----
    /// Gradle dosyasındaki  ad "değer"  ya da  ad = "değer". Değer düz metin değilse boş.
    static std::string gradleDeger(const std::string &m, const std::string &ad) {
        for (size_t i = 0; (i = m.find(ad, i)) != std::string::npos; i += ad.size()) {
            const size_t b = m.rfind('\n', i) == std::string::npos ? 0 : m.rfind('\n', i); if (m.substr(b, i - b).find("//") != std::string::npos) continue;
            if (i && (isalnum((unsigned char)m[i - 1]) || m[i - 1] == '_')) continue; size_t k = i + ad.size(); if (k < m.size() && isalnum((unsigned char)m[k])) continue;
            while (k < m.size() && (m[k] == ' ' || m[k] == '=' || m[k] == '(' || m[k] == '\t')) k++; if (k >= m.size() || (m[k] != '"' && m[k] != '\'')) continue;
            const size_t e = m.find(m[k], k + 1); if (e == std::string::npos || e - k > 200) continue; const std::string v = m.substr(k + 1, e - k - 1); if (v.find('$') == std::string::npos) return v; }
        return ""; }
    struct Android { fs::path kok, modul; std::string kimlik, surum, ad, simge; };
    /// settings.gradle'ın altındaki uygulama modülü; birden çoksa "app" adlı olan, yoksa en üstteki
    static Android androidBul(const Liste &d, const fs::path &klasor) {
        std::vector<fs::path> kokler; Android a; std::error_code h;
        for (auto &[derin, p] : d) { const std::string ad = p.filename().string(); if (ad == "settings.gradle" || ad == "settings.gradle.kts") kokler.push_back(p.parent_path()); }
        for (auto &[derin, p] : d) { const std::string ad = p.filename().string(); if (ad != "build.gradle" && ad != "build.gradle.kts") continue;
            const std::string m = kucukMetin(p); bool uyg = false; for (size_t i = 0; (i = m.find("android.application", i)) != std::string::npos; i++) { const size_t e = m.find('\n', i); uyg |= m.substr(i, e == std::string::npos ? e : e - i).find("apply false") == std::string::npos; } if (!uyg) continue;
            fs::path kok; for (auto &k : kokler) if ((k == p.parent_path() || altinda(p, k)) && k.string().size() >= kok.string().size()) kok = k; if (kok.empty()) continue;
            if (!a.kok.empty() && p.parent_path().filename() != "app") continue; const bool app = p.parent_path().filename() == "app";
            a = {}; a.kok = kok; a.modul = p.parent_path(); a.kimlik = gradleDeger(m, "applicationId"); if (!kimlikMi(a.kimlik)) a.kimlik = gradleDeger(m, "namespace"); a.surum = surumMu(gradleDeger(m, "versionName")); if (app) break; }
        if (a.kok.empty()) return a;
        const std::string mf = kucukMetin(a.modul / "src/main/AndroidManifest.xml"); const size_t u = mf.find("<application"); std::string et = u == std::string::npos ? "" : arada(mf.substr(0, mf.find('>', u)), "android:label=\"", "\"", u);
        if (et.rfind("@string/", 0) == 0) { const std::string x = kucukMetin(a.modul / "src/main/res/values/strings.xml"); const size_t i = x.find("name=\"" + et.substr(8) + "\""); const size_t g = i == std::string::npos ? i : x.find('>', i); et = g == std::string::npos ? "" : arada(x, ">", "<", g); }
        if (et.find_first_of("@$&\\") == std::string::npos) a.ad = kirpik(et);
        uintmax_t en = 0; for (auto &[derin, p] : d) { const std::string ad = p.filename().string(), e = uzanti(p); if (!altinda(p, a.modul / "src/main") || (ad.rfind("ic_launcher.", 0) != 0 && ad.rfind("ic_launcher_round.", 0) != 0) || (e != ".png" && e != ".webp")) continue; const uintmax_t b = fs::file_size(p, h) + (ad[11] == '.'); if (!h && b > en) { en = b; a.simge = p.lexically_normal().lexically_relative(a.kok.lexically_normal()).generic_string(); } }
        return a; }
    /// Tarife Android bilgisini ekler: hangi uygulamalar derlenebilir (hedefler), Gradle projesinin yeri ve Android kimliği
    static Deger androidEkle(Deger s, const Liste &d, const fs::path &klasor) {
        const Android a = androidBul(d, klasor); const bool hata = s["hata"].var() || (s["tur"].s == "Kaynak klasörü" && !a.kok.empty()); const std::string cer = s["cerceve"].s;
        if (!hata && !s["hedefler"].var()) { Deger l = Deger::liste(); l.ekle("ios"); s.koy("hedefler", l); }
        if (a.kok.empty()) return s; const std::string kok = a.kok.lexically_normal().lexically_relative(klasor.lexically_normal()).generic_string(), modul = a.modul.lexically_normal().lexically_relative(a.kok.lexically_normal()).generic_string();
        if (!hata && !cer.empty() && cer != "web") { if (!ornekKimlik(a.kimlik)) s.koy("apkKimlik", a.kimlik); return s; }
        Deger l = Deger::liste();
        if (hata) { // yalnızca Android uygulaması
            s = Deger::harita(); Deger n = Deger::liste(), nt, t = Deger::liste(), k = Deger::liste(), bos = Deger::liste(); nt.koy("tur", "olmaz"); nt.koy("metin", "Android projesi GitHub'da derlenir."); n.ekle(nt); k.ekle("settings.gradle");
            const std::string ad = a.ad.empty() ? a.kok.filename().string() : a.ad; if (a.ad.empty()) t.ekle("ad"); if (!kimlikMi(a.kimlik)) t.ekle("kimlik");
            for (auto &[x, y] : std::initializer_list<std::pair<const char *, std::string>>{{"bicim", "1"}, {"tur", "Android"}, {"cerceve", "android"}, {"kok", kok}, {"hedef", "android"}, {"ad", ad}, {"kimlik", kimlikMi(a.kimlik) ? a.kimlik : "com.mglabs.uygulama"}, {"modul", "Uygulama"}, {"surum", a.surum.empty() ? "1.0" : a.surum}, {"derlemeNo", "1"}, {"enDusuk", "16.0"}, {"cihaz", "1"}, {"swift", "5.0"}}) s.koy(x, y);
            s.koy("tahmin", t); s.koy("kaynaklar", k); for (const char *x : {"varliklar", "moduller", "basliklar"}) s.koy(x, bos); for (const char *x : {"dosyalar", "ekBilgi", "ayarlar"}) s.koy(x, Deger::harita()); if (a.simge.size()) s.koy("simgeDosyasi", a.simge); s.koy("notlar", n);
        } else l.ekle("ios");
        l.ekle("apk"); s.koy("hedefler", l); s.koy("apkKok", kok); s.koy("apkModul", modul); if (kimlikMi(a.kimlik)) s.koy("apkKimlik", a.kimlik); if (a.surum.size()) s.koy("apkSurum", a.surum); return s; }
public:
    /// klasor: açılmış proje. Sonuç zipa.json içeriğidir; "hata" alanı varsa proje tanınamamıştır.
    static Deger cevir(const std::string &klasor) { Liste d; bool unity = false; Deger s = iosCevir(klasor, d, unity); return unity ? s : androidEkle(s, d, klasor); }
private:
    static Deger iosCevir(const std::string &klasor, Liste &d, bool &unity) {
        ProjeCevirici c; c.sinir = fs::path(klasor).lexically_normal(); std::error_code h; fs::path yml, xc, ilkKod; Deger s = Deger::harita();
        for (auto it = fs::recursive_directory_iterator(klasor, h); !h && it != fs::recursive_directory_iterator(); it.increment(h)) { const std::string ad = it->path().filename().string(), u = uzanti(it->path()); if (it->is_directory() && (ad[0] == '.' || ad == "Pods" || ad == "Carthage" || ad == "node_modules" || ad == "DerivedData" || it.depth() > 8)) { it.disable_recursion_pending(); continue; } d.emplace_back(it.depth(), it->path()); if (it->is_directory() && paketMi(u)) it.disable_recursion_pending(); }
        std::sort(d.begin(), d.end()); bool android = false;
        for (auto &[derin, p] : d) { const std::string ad = p.filename().string(); if (yml.empty() && (ad == "project.yml" || ad == "project.yaml")) yml = p; if (xc.empty() && uzanti(p) == ".xcodeproj" && ad != "Pods.xcodeproj" && fs::exists(p / "project.pbxproj", h)) xc = p; if (ilkKod.empty() && kodMu(uzanti(p))) ilkKod = p; android |= ad == "AndroidManifest.xml"; unity |= ad == "ProjectVersion.txt"; }
        auto hata = [&](const std::string &m) { s.koy("hata", m); return s; };
        if (unity) return hata("Bu bir Unity projesi. Unity'de iOS için Build yapıp çıkan Xcode klasörünü zip'le, Zipa onu derler.");
        if (const Cerceve b = cerceveBul(d, yml, xc, ilkKod, klasor); !b.no.empty()) return cerceveCevir(b, d, klasor);
        bool oldu; std::string tur; // project.yml varsa Xcode dosyası ondan üretilmiştir
        if (!yml.empty()) { c.kok = yml.parent_path(); tur = "XcodeGen"; oldu = c.yamlProje(yml); } else if (!xc.empty()) { c.kok = xc.parent_path(); tur = "Xcode"; oldu = c.xcodeProje(xc); }
        else if (!ilkKod.empty()) { c.kok = ilkKod.parent_path(); fs::path tek = klasor; std::vector<fs::path> v; for (;;) { v.clear(); for (const auto &x : fs::directory_iterator(tek, h)) if (x.path().filename().string()[0] != '.') v.push_back(x.path()); if (v.size() == 1 && fs::is_directory(v[0], h)) tek = v[0]; else break; } c.kok = c.dizin = tek; tur = "Kaynak klasörü"; c.varsayilanlar(tek.filename().string()); c.klasorEkle(tek, {}); oldu = true; }
        else if (android) return hata("Bu bir Android projesi ama settings.gradle dosyası eksik. Projenin tamamını zip'leyip yeniden ekle."); else return hata("Zip içinde derlenecek Swift, Objective-C ya da C dosyası bulunamadı.");
        if (oldu && c.kaynak.empty()) { c.not_("olmaz", "Derlenecek kod dosyası bulunamadı."); }
        // Eksik dosyaları projenin hazırlık adımı üretecekse uyarmaya gerek yok
        for (auto &[derin, p] : d) if (p.filename() == "zipa-once.sh") { std::vector<Deger> l; for (auto &x : c.notlar.l) if (x["tur"].s != "eksik") l.push_back(x); c.notlar.l = l; break; }
        auto liste = [](const std::set<std::string> &k) { Deger l = Deger::liste(); for (auto &x : k) l.ekle(x); return l; };
        s.koy("bicim", "1"); s.koy("tur", tur); s.koy("kok", c.kok.lexically_normal().lexically_relative(fs::path(klasor).lexically_normal()).generic_string()); s.koy("hedef", c.hedefAdi);
        std::string gorunen = c.a("INFOPLIST_KEY_CFBundleDisplayName"); if (c.ekBilgi["CFBundleDisplayName"].s.size()) gorunen = c.ac(c.ekBilgi["CFBundleDisplayName"].s); s.koy("ad", gorunen.empty() ? c.a("PRODUCT_NAME", c.hedefAdi) : gorunen); s.koy("kimlik", c.a("PRODUCT_BUNDLE_IDENTIFIER")); std::string mo = c.a("PRODUCT_MODULE_NAME", "Uygulama"); if (isdigit((unsigned char)mo[0])) mo = "_" + mo; s.koy("modul", mo); s.koy("surum", c.a("MARKETING_VERSION", "1.0")); s.koy("derlemeNo", c.a("CURRENT_PROJECT_VERSION", "1")); s.koy("enDusuk", c.a("IPHONEOS_DEPLOYMENT_TARGET", "16.0")); s.koy("cihaz", c.a("TARGETED_DEVICE_FAMILY", "1")); s.koy("swift", c.a("SWIFT_VERSION", "5.0"));
        s.koy("simge", c.a("ASSETCATALOG_COMPILER_APPICON_NAME", "AppIcon")); s.koy("kaynaklar", liste(c.kaynak)); s.koy("varliklar", liste(c.varlik)); s.koy("moduller", liste(c.moduller())); Deger ds = Deger::harita(); for (auto &[k, v] : c.dosya) if (const fs::path y = k; std::find(y.begin(), y.end(), "..") == y.end()) ds.koy(k, v); s.koy("dosyalar", ds);
        if (c.simge.size()) s.koy("simgeDosyasi", c.simge); s.koy("basliklar", liste(c.baslik));
        if (c.ayar.count("SWIFT_OBJC_BRIDGING_HEADER")) { const std::string k = c.goreli(c.dizin / c.a("SWIFT_OBJC_BRIDGING_HEADER")); if (!c.icinde(c.kok / k)) c.disarida(c.kok / k); else if (fs::exists(c.kok / k, h)) s.koy("kopru", k); else c.not_("eksik", "Eksik dosya: " + k); }
        if (c.bilgiDosyasi.size() && c.icinde(c.kok / c.bilgiDosyasi) && fs::exists(c.kok / c.bilgiDosyasi, h)) s.koy("bilgiDosyasi", c.bilgiDosyasi); if (c.izinDosyasi.size() && c.icinde(c.kok / c.izinDosyasi) && fs::exists(c.kok / c.izinDosyasi, h)) s.koy("izinDosyasi", c.izinDosyasi); s.koy("ekBilgi", c.ekBilgi); Deger ay = Deger::harita(); for (auto &[k, v] : c.ayar) ay.koy(k, c.ac(v)); s.koy("ayarlar", ay); s.koy("notlar", c.notlar);
        return s;
    }
};

/// Zip'i açıp projeyi çevirir. Beklenmeyen bir dosya Zipa'yı kapatmaz, "hata" olarak döner.
inline std::string zipProje(const std::string &zip, const std::string &klasor) {
    Deger d;
    try { const std::string h = zipAc(zip, klasor); if (h.empty()) return json(ProjeCevirici::cevir(klasor)); d.koy("hata", h); }
    catch (...) { d = Deger(); d.koy("hata", "Proje okunurken beklenmeyen bir sorun çıktı. Zip bozuk olabilir."); }
    return json(d);
}
/// Açılmış klasörü yeniden okur (Zipa'da düzenlenen ya da oluşturulan proje)
inline std::string klasorProje(const std::string &klasor) {
    try { return json(ProjeCevirici::cevir(klasor)); } catch (...) { Deger d; d.koy("hata", "Proje okunurken beklenmeyen bir sorun çıktı."); return json(d); }
}
}
