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
extern "C" char *zipa_proje_ac(const char *zip, const char *klasor) {
    std::string h = zipAc(zip, klasor); Deger d; if (h.empty()) d = ProjeCevirici::cevir(klasor); else d.koy("hata", h); return strdup(json(d).c_str());
}
extern "C" void zipa_anahtar_turet(const uint8_t *ozel, const uint8_t *acik, uint8_t *sonuc) { Rsa r = rsaTuret(ozel, acik); memcpy(sonuc, r.n.data(), 256); memcpy(sonuc + 256, r.d.data(), 256); }
extern "C" size_t zipa_sertifika_istegi(const uint8_t *anahtar, uint8_t *sonuc) { Veri v = sertifikaIstegi(anahtarOku(anahtar), "MGLabs"); if (v.size() > 2048) return 0; memcpy(sonuc, v.data(), v.size()); return v.size(); }
extern "C" size_t zipa_sunucu_sertifikasi(const uint8_t *kok, const uint8_t *acik, size_t boy, const uint8_t *ipler, size_t n, const uint8_t *seri, int64_t bas, int64_t bit, uint8_t *sonuc) {
    std::vector<Veri> ip; for (size_t i = 0; i < n; i++) ip.emplace_back(ipler + 4 * i, ipler + 4 * i + 4);
    Veri v = sunucuSertifikasi(anahtarOku(kok), acik ? Veri(acik, acik + boy) : Veri(), !acik, ip, Veri(seri, seri + 16), time_t(bas), time_t(bit));
    if (v.size() > 2048) return 0; memcpy(sonuc, v.data(), v.size()); return v.size();
}
