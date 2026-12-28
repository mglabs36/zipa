// Zip açıcı: kendi inflate'i vardır, klasör dışına yazmaya çalışan girdileri reddeder.
#pragma once
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <string>
#include <vector>
#include "Paket.hpp"

namespace zipa {
namespace fs = std::filesystem;

/// Ham deflate verisini açar. boy: beklenen uzunluk.
inline bool inflate(const uint8_t *g, size_t n, size_t boy, std::vector<uint8_t> &c) {
    struct Agac { uint16_t say[16]{}, sembol[288]{}; void kur(const uint8_t *u, int k) { memset(say, 0, sizeof say); for (int i = 0; i < k; i++) say[u[i]]++; say[0] = 0; uint16_t b[16]{}; for (int i = 1; i < 15; i++) b[i + 1] = b[i] + say[i]; for (int i = 0; i < k; i++) if (u[i]) sembol[b[u[i]]++] = i; } };
    size_t p = 0; uint32_t kova = 0; int dolu = 0; bool hata = false;
    auto bit = [&](int k) -> uint32_t { while (dolu < k) { if (p >= n) { hata = true; return 0; } kova |= uint32_t(g[p++]) << dolu; dolu += 8; } uint32_t v = kova & ((1u << k) - 1); kova >>= k; dolu -= k; return v; };
    auto coz = [&](const Agac &a) -> int { int kod = 0, ilk = 0, sira = 0; for (int u = 1; u <= 15; u++) { kod |= bit(1); if (hata) return -1; int s = a.say[u]; if (kod - s < ilk) return a.sembol[sira + (kod - ilk)]; sira += s; ilk += s; ilk <<= 1; kod <<= 1; } return -1; };
    static const uint16_t UB[] = {3,4,5,6,7,8,9,10,11,13,15,17,19,23,27,31,35,43,51,59,67,83,99,115,131,163,195,227,258}, UE[] = {0,0,0,0,0,0,0,0,1,1,1,1,2,2,2,2,3,3,3,3,4,4,4,4,5,5,5,5,0};
    static const uint16_t MB[] = {1,2,3,4,5,7,9,13,17,25,33,49,65,97,129,193,257,385,513,769,1025,1537,2049,3073,4097,6145,8193,12289,16385,24577}, ME[] = {0,0,0,0,1,1,2,2,3,3,4,4,5,5,6,6,7,7,8,8,9,9,10,10,11,11,12,12,13,13};
    c.clear(); c.reserve(boy);
    for (bool son = false; !son;) {
        son = bit(1); uint32_t tur = bit(2); if (hata || tur == 3) return false;
        if (tur == 0) {
            kova = 0; dolu = 0; if (p + 4 > n) return false; size_t u = g[p] | g[p + 1] << 8; p += 4; if (p + u > n || c.size() + u > boy) return false; c.insert(c.end(), g + p, g + p + u); p += u; continue;
        }
        Agac h, m; uint8_t u[320]{};
        if (tur == 1) { for (int i = 0; i < 288; i++) u[i] = i < 144 ? 8 : i < 256 ? 9 : i < 280 ? 7 : 8; h.kur(u, 288); for (int i = 0; i < 30; i++) u[i] = 5; m.kur(u, 30); }
        else {
            int hl = bit(5) + 257, hd = bit(5) + 1, hc = bit(4) + 4; if (hata || hl > 286 || hd > 30) return false;
            static const uint8_t S[] = {16,17,18,0,8,7,9,6,10,5,11,4,12,3,13,2,14,1,15}; for (int i = 0; i < hc; i++) u[S[i]] = bit(3); Agac k; k.kur(u, 19); memset(u, 0, sizeof u);
            for (int i = 0; i < hl + hd;) { int s = coz(k); if (s < 0) return false; if (s < 16) { u[i++] = s; continue; } int t = 0, kac; if (s == 16) { if (!i) return false; t = u[i - 1]; kac = 3 + bit(2); } else if (s == 17) kac = 3 + bit(3); else kac = 11 + bit(7); if (hata || i + kac > hl + hd) return false; while (kac--) u[i++] = t; }
            h.kur(u, hl); m.kur(u + hl, hd);
        }
        for (;;) {
            int s = coz(h); if (s < 0) return false; if (s < 256) { if (c.size() >= boy) return false; c.push_back(s); continue; } if (s == 256) break;
            s -= 257; if (s >= 29) return false; size_t uz = UB[s] + bit(UE[s]); int d = coz(m); if (d < 0 || d >= 30) return false; size_t ge = MB[d] + bit(ME[d]); if (hata || ge > c.size() || c.size() + uz > boy) return false;
            size_t b = c.size() - ge; for (size_t i = 0; i < uz; i++) c.push_back(c[b + i]);
        }
    }
    return !hata && c.size() == boy;
}

/// Zip'i hedef klasöre açar. Sorun yoksa boş metin döner.
inline std::string zipAc(const std::string &yol, const std::string &hedef) {
    std::vector<uint8_t> z; if (!dosyaOku(yol, z)) return "Zip dosyası okunamadı.";
    auto i2 = [&](size_t i) -> uint32_t { return i + 2 <= z.size() ? z[i] | z[i + 1] << 8 : 0; }; auto i4 = [&](size_t i) -> uint32_t { return i2(i) | i2(i + 2) << 16; };
    if (z.size() < 22) return "Bu dosya bir zip değil.";
    size_t e = z.size() - 22; const size_t alt = z.size() > 65557 ? z.size() - 65557 : 0; while (i4(e) != 0x06054b50) { if (e == alt) return "Bu dosya bir zip değil."; e--; }
    const size_t adet = i2(e + 10); size_t m = i4(e + 16); if (adet == 0xffff || m == 0xffffffffu) return "Çok büyük zip dosyaları (zip64) desteklenmiyor.";
    uint64_t toplam = 0; size_t yazilan = 0; std::error_code h;
    for (size_t i = 0; i < adet; i++) {
        if (m + 46 > z.size() || i4(m) != 0x02014b50) return "Zip dosyası bozuk.";
        const uint32_t bayrak = i2(m + 8), yontem = i2(m + 10), crc = i4(m + 16), sik = i4(m + 20), boy = i4(m + 24), au = i2(m + 28), eu = i2(m + 30), yu = i2(m + 32), yer = i4(m + 42), nitelik = i4(m + 38);
        if (m + 46 + au > z.size()) return "Zip dosyası bozuk.";
        std::string ad(z.begin() + m + 46, z.begin() + m + 46 + au); m += 46 + au + eu + yu;
        for (auto &c : ad) if (c == '\\') c = '/';
        if (ad.empty() || ad.rfind("__MACOSX/", 0) == 0 || ad.find(".DS_Store") != std::string::npos) continue;
        if (ad.find("/.git/") != std::string::npos || ad.rfind(".git/", 0) == 0) continue;
        if (ad.find('\0') != std::string::npos) return "Zip dosyası bozuk.";
        bool guvenli = ad[0] != '/'; for (const auto &p : fs::path(ad)) if (p == "..") guvenli = false; if (!guvenli) return "Zip dosyası klasör dışına yazmaya çalışıyor, açılmadı: " + ad;
        if ((nitelik >> 16 & 0170000) == 0120000) continue; // sembolik bağlar
        const fs::path y = fs::path(hedef) / ad; if (ad.back() == '/') { fs::create_directories(y, h); continue; }
        if (bayrak & 1) return "Zip dosyası şifreli. Şifresiz olarak yeniden sıkıştır.";
        if (yontem == 0 && sik != boy) return "Zip dosyası bozuk."; // sıkıştırılmamış dosyanın iki boyu aynıdır; sınır gerçek boyla işler
        if ((toplam += boy) > (1ull << 30)) return "Proje çok büyük (1 GB'den fazla).";
        if (size_t(yer) + 30 > z.size() || i4(yer) != 0x04034b50) return "Zip dosyası bozuk."; const size_t bas = size_t(yer) + 30 + i2(yer + 26) + i2(yer + 28); if (bas + sik > z.size()) return "Zip dosyası yarım kalmış.";
        std::vector<uint8_t> v; if (yontem == 0) v.assign(z.begin() + bas, z.begin() + bas + sik); else if (yontem != 8 || !inflate(&z[bas], sik, boy, v)) return "Zip içindeki dosya açılamadı: " + ad;
        if (crc32(v) != crc) return "Zip içindeki dosya bozuk: " + ad;
        fs::create_directories(y.parent_path(), h); FILE *f = fopen(y.string().c_str(), "wb"); if (!f) return "Dosya yazılamadı: " + ad;
        const bool ok = v.empty() || fwrite(v.data(), 1, v.size(), f) == v.size(); if (fclose(f) != 0 || !ok) return "Yer kalmadı ya da dosya yazılamadı."; yazilan++;
    }
    return yazilan ? "" : "Zip dosyası boş.";
}
}
