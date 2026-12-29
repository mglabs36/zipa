// IPA dosyasını yazan küçük zip yazıcısı (sıkıştırmasız). Çalıştırma izinlerini korur.
#pragma once
#include <cstdint>
#include <cstdio>
#include <string>
#include <vector>

namespace zipa {
struct Girdi { std::string ad; std::vector<uint8_t> veri; bool calisir; };

inline uint32_t crc32(const std::vector<uint8_t> &v) {
    static uint32_t t[256]; static bool hazir = false;
    if (!hazir) { for (uint32_t i = 0; i < 256; i++) { uint32_t c = i; for (int k = 0; k < 8; k++) c = c & 1 ? 0xEDB88320u ^ (c >> 1) : c >> 1; t[i] = c; } hazir = true; }
    uint32_t c = ~0u; for (uint8_t b : v) c = t[(c ^ b) & 255] ^ (c >> 8); return ~c;
}

inline std::vector<std::string> satirlar(const char *m) { std::vector<std::string> v; std::string s; for (; m && *m; m++) if (*m == '\n') { if (!s.empty()) v.push_back(s); s.clear(); } else s += *m; if (!s.empty()) v.push_back(s); return v; }

inline bool dosyaOku(const std::string &yol, std::vector<uint8_t> &v) {
    FILE *k = fopen(yol.c_str(), "rb"); if (!k) return false;
    if (fseek(k, 0, SEEK_END) == 0) { const long boy = ftell(k); if (boy > 0) v.reserve(v.size() + size_t(boy)); rewind(k); }
    uint8_t b[65536]; size_t n; while ((n = fread(b, 1, sizeof b, k)) > 0) v.insert(v.end(), b, b + n);
    return fclose(k) == 0;
}

inline bool zipYaz(const std::string &hedef, const std::vector<Girdi> &girdiler) {
    FILE *f = fopen(hedef.c_str(), "wb"); if (!f) return false;
    std::vector<uint8_t> merkez; uint32_t konum = 0;
    auto s2 = [](std::vector<uint8_t> &o, uint32_t v) { o.push_back(v); o.push_back(v >> 8); };
    auto s4 = [&](std::vector<uint8_t> &o, uint32_t v) { s2(o, v & 0xffff); s2(o, v >> 16); };
    bool tamam = true;
    for (auto &g : girdiler) {
        const auto &veri = g.veri;
        // ortak alanlar: sürüm, UTF-8 bayrağı, yöntem, saat, tarih (2026-01-01), crc, boylar, ad boyu
        std::vector<uint8_t> ortak; s2(ortak, 20); s2(ortak, 0x0800); s2(ortak, 0); s2(ortak, 0); s2(ortak, (46 << 9) | (1 << 5) | 1);
        s4(ortak, crc32(veri)); s4(ortak, veri.size()); s4(ortak, veri.size()); s2(ortak, g.ad.size()); s2(ortak, 0);
        std::vector<uint8_t> yerel; s4(yerel, 0x04034b50); yerel.insert(yerel.end(), ortak.begin(), ortak.end()); yerel.insert(yerel.end(), g.ad.begin(), g.ad.end());
        tamam &= fwrite(yerel.data(), 1, yerel.size(), f) == yerel.size();
        tamam &= veri.empty() || fwrite(veri.data(), 1, veri.size(), f) == veri.size();
        s4(merkez, 0x02014b50); s2(merkez, (3 << 8) | 20); merkez.insert(merkez.end(), ortak.begin(), ortak.end());
        s2(merkez, 0); s2(merkez, 0); s2(merkez, 0); s4(merkez, (g.calisir ? 0100755u : 0100644u) << 16); s4(merkez, konum);
        merkez.insert(merkez.end(), g.ad.begin(), g.ad.end());
        konum += yerel.size() + veri.size();
    }
    std::vector<uint8_t> son; s4(son, 0x06054b50); s2(son, 0); s2(son, 0); s2(son, girdiler.size()); s2(son, girdiler.size()); s4(son, merkez.size()); s4(son, konum); s2(son, 0);
    tamam &= fwrite(merkez.data(), 1, merkez.size(), f) == merkez.size() && fwrite(son.data(), 1, son.size(), f) == son.size();
    return fclose(f) == 0 && tamam;
}
}
