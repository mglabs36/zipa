// İmza ve paketleme işlevlerinin Swift'e açılan yüzü
#include "Motor.h"
#include "Imza.hpp"
#include "Paket.hpp"
#include "Proje.hpp"
using namespace zipa;

static Rsa anahtarOku(const uint8_t *a) { return {Veri(a, a + 256), Veri(a + 256, a + 512)}; }

extern "C" char *zipa_paketle(const char *program, const char *infoPlist, const char *dosyalar, const ZipaImza *imza, const char *ipa) {
    auto hata = [](const std::string &s) { return strdup(s.c_str()); };
    Veri p; Dosyalar d;
    if (!dosyaOku(program, p) || !dosyaOku(infoPlist, d["Info.plist"])) return hata("Derlenen dosyalar okunamadı.");
    for (auto &s : satirlar(dosyalar)) {
        const size_t t = s.find('\t'); if (t == std::string::npos) continue; const std::string yer = s.substr(0, t);
        if (yer == "Info.plist" || yer == "Uygulama" || yer == "embedded.mobileprovision" || yer.rfind("_CodeSignature", 0) == 0) continue;
        Veri v; if (!dosyaOku(s.substr(t + 1), v)) return hata("Kaynak dosyası okunamadı: " + yer); d[yer] = std::move(v);
    }
    std::string kaynaklar;
    if (imza) {
        ImzaBilgisi b{imza->kimlik, imza->takim, {}, {{}, {}}, anahtarOku(imza->anahtar), time(nullptr)};
        if (!dosyaOku(imza->profil, d["embedded.mobileprovision"]) || !dosyaOku(imza->sertifika, b.sertifika) ||
            !dosyaOku(imza->araSertifika, b.zincir[0]) || !dosyaOku(imza->kokSertifika, b.zincir[1])) return hata("İmza dosyaları okunamadı.");
        std::string h = imzala(p, d, b, kaynaklar); if (!h.empty()) return hata(h);
    }
    const std::string k = "Payload/Uygulama.app/"; std::vector<Girdi> g;
    for (auto &[ad, v] : d) g.push_back({k + ad, v, false});
    if (imza) g.push_back({k + "_CodeSignature/CodeResources", veri(kaynaklar), false});
    g.push_back({k + "Uygulama", p, true});
    return zipYaz(ipa, g) ? nullptr : hata("IPA dosyası yazılamadı.");
}
/// Mac'ten gelen hazır uygulama klasörünü imzalayıp IPA yapar. tarif: içten dışa imzalanacak parçaların JSON listesi.
extern "C" char *zipa_hazir_paketle(const char *uygulama, const char *tarif, const ZipaImza *imza, const char *ipa) {
    auto hata = [](const std::string &s) { return strdup(s.c_str()); };
    const fs::path kok = uygulama; Dosyalar d; std::error_code e;
    for (auto it = fs::recursive_directory_iterator(kok, e); !e && it != fs::recursive_directory_iterator(); it.increment(e)) if (it->is_regular_file()) {
        const std::string yer = it->path().lexically_relative(kok).generic_string(); if (!dosyaOku(it->path().string(), d[yer])) return hata("Dosya okunamadı: " + yer);
    }
    if (e || !d.count("Info.plist")) return hata("Mac'ten gelen uygulama eksik.");
    if (imza) {
        ImzaBilgisi b{"", imza->takim, {}, {{}, {}}, anahtarOku(imza->anahtar), time(nullptr)};
        if (!dosyaOku(imza->sertifika, b.sertifika) || !dosyaOku(imza->araSertifika, b.zincir[0]) || !dosyaOku(imza->kokSertifika, b.zincir[1])) return hata("İmza dosyaları okunamadı.");
        for (auto &p : Yaml::jsonOku(tarif).l) {
            const std::string yer = p["yer"].s, on = yer.empty() ? "" : yer + "/", prog = p["program"].s; b.kimlik = p["kimlik"].s; b.ana = p["ana"].s == "true"; b.ek = p["yetkiler"]; Dosyalar ic; std::string kaynaklar;
            const std::string py = prog.empty() ? yer : on + prog; auto pr = d.find(py); if (pr == d.end()) return hata("Program bulunamadı: " + py);
            if (!prog.empty()) {
                for (auto it = d.lower_bound(on); it != d.end() && it->first.compare(0, on.size(), on) == 0;) it->first.compare(on.size(), 15, "_CodeSignature/") == 0 ? it = d.erase(it) : ++it;
                if (b.ana && !dosyaOku(p["profil"].s, d[on + "embedded.mobileprovision"] = {})) return hata("Profil okunamadı: " + b.kimlik);
                for (auto it = d.lower_bound(on); it != d.end() && it->first.compare(0, on.size(), on) == 0; ++it) if (it->first != py) ic[it->first.substr(on.size())] = std::move(it->second); // büyük uygulamada ikinci kopya olmasın diye ödünç alınır
            }
            const std::string h = imzala(pr->second, ic, b, kaynaklar); for (auto &[a, v] : ic) d[on + a] = std::move(v); if (!h.empty()) return hata((yer.empty() ? "" : yer + ": ") + h);
            if (!prog.empty()) d[on + "_CodeSignature/CodeResources"] = veri(kaynaklar);
        }
    }
    const std::string on = "Payload/" + kok.filename().string() + "/"; std::vector<Girdi> g;
    for (auto &[ad, v] : d) { const uint32_t m = v.size() < 4 ? 0 : v[0] | v[1] << 8 | v[2] << 16 | uint32_t(v[3]) << 24; g.push_back({on + ad, std::move(v), m == 0xfeedfacf || m == 0xbebafeca}); }
    return zipYaz(ipa, g) ? nullptr : hata("IPA dosyası yazılamadı.");
}
/// Zip'i klasöre açar. Sorun yoksa NULL döner.
extern "C" char *zipa_ac(const char *zip, const char *klasor) {
    try { const std::string h = zipAc(zip, klasor); return h.empty() ? nullptr : strdup(h.c_str()); } catch (...) { return strdup("Zip açılırken beklenmeyen bir sorun çıktı."); }
}
extern "C" char *zipa_proje_oku(const char *klasor) { return strdup(klasorProje(klasor).c_str()); }
extern "C" char *zipa_proje_ac(const char *zip, const char *klasor) { return strdup(zipProje(zip, klasor).c_str()); }
extern "C" void zipa_anahtar_turet(const uint8_t *ozel, const uint8_t *acik, uint8_t *sonuc) { Rsa r = rsaTuret(ozel, acik); memcpy(sonuc, r.n.data(), 256); memcpy(sonuc + 256, r.d.data(), 256); }
extern "C" size_t zipa_sertifika_istegi(const uint8_t *anahtar, uint8_t *sonuc) { Veri v = sertifikaIstegi(anahtarOku(anahtar), "MGLabs"); if (v.size() > 2048) return 0; memcpy(sonuc, v.data(), v.size()); return v.size(); }
extern "C" size_t zipa_sunucu_sertifikasi(const uint8_t *kok, const uint8_t *acik, size_t boy, const uint8_t *ipler, size_t n, const uint8_t *seri, int64_t bas, int64_t bit, uint8_t *sonuc) {
    std::vector<Veri> ip; for (size_t i = 0; i < n; i++) ip.emplace_back(ipler + 4 * i, ipler + 4 * i + 4);
    Veri v = sunucuSertifikasi(anahtarOku(kok), acik ? Veri(acik, acik + boy) : Veri(), !acik, ip, Veri(seri, seri + 16), time_t(bas), time_t(bit));
    if (v.size() > 2048) return 0; memcpy(sonuc, v.data(), v.size()); return v.size();
}
