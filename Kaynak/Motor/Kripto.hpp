// İmza için gereken küçük kripto araçları: SHA, HMAC, büyük sayı ve RSA-2048.
#pragma once
#include <array>
#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

namespace zipa {
using Veri = std::vector<uint8_t>;
inline Veri veri(const std::string &s) { return Veri(s.begin(), s.end()); }
inline void ekle(Veri &a, const Veri &b) { a.insert(a.end(), b.begin(), b.end()); }

inline Veri sha1(const uint8_t *p, size_t n) {
    uint32_t h[5] = {0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0};
    auto blok = [&](const uint8_t *b) {
        uint32_t w[80]; for (int i = 0; i < 16; i++) w[i] = b[4*i] << 24 | b[4*i+1] << 16 | b[4*i+2] << 8 | b[4*i+3];
        auto r = [](uint32_t x, int k) { return x << k | x >> (32 - k); };
        for (int i = 16; i < 80; i++) w[i] = r(w[i-3] ^ w[i-8] ^ w[i-14] ^ w[i-16], 1);
        uint32_t a = h[0], c1 = h[1], c = h[2], d = h[3], e = h[4];
        for (int i = 0; i < 80; i++) {
            uint32_t f, k;
            if (i < 20) f = (c1 & c) | (~c1 & d), k = 0x5A827999; else if (i < 40) f = c1 ^ c ^ d, k = 0x6ED9EBA1;
            else if (i < 60) f = (c1 & c) | (c1 & d) | (c & d), k = 0x8F1BBCDC; else f = c1 ^ c ^ d, k = 0xCA62C1D6;
            uint32_t t = r(a, 5) + f + e + k + w[i]; e = d; d = c; c = r(c1, 30); c1 = a; a = t;
        }
        h[0] += a; h[1] += c1; h[2] += c; h[3] += d; h[4] += e;
    };
    size_t i = 0; for (; i + 64 <= n; i += 64) blok(p + i);
    uint8_t s[128] = {0}; size_t k = n - i; if (k) memcpy(s, p + i, k); s[k] = 0x80; size_t u = k + 9 > 64 ? 128 : 64;
    for (int j = 0; j < 8; j++) s[u - 1 - j] = uint64_t(n) * 8 >> (8 * j);
    blok(s); if (u == 128) blok(s + 64);
    Veri o; for (uint32_t x : h) for (int j = 24; j >= 0; j -= 8) o.push_back(x >> j); return o;
}

// SHA-2 sabitleri asal sayıların kök kesirleridir; tablo yerine tam sayı kökle üretilir.
struct Sha2Sabit {
    uint64_t k[80], h[8];
    Sha2Sabit() {
        auto kok = [](uint64_t p, int d) { // floor(p^(1/d) * 2^64) mod 2^64
            uint64_t tam = 1; while ((d == 2 ? (tam + 1) * (tam + 1) : (tam + 1) * (tam + 1) * (tam + 1)) <= p) tam++;
            typedef unsigned __int128 u128; std::array<uint32_t, 3> x{0, 0, uint32_t(tam)};
            auto kucuk = [&](const std::array<uint32_t, 3> &a) { // a^d <= p * 2^(64d) mi
                std::vector<uint32_t> r{a[0], a[1], a[2]};
                for (int t = 1; t < d; t++) { std::vector<uint32_t> q(r.size() + 3); for (size_t i = 0; i < r.size(); i++) { u128 c = 0; for (int j = 0; j < 3; j++) { c += u128(r[i]) * a[j] + q[i+j]; q[i+j] = uint32_t(c); c >>= 32; } q[i+3] = uint32_t(c); } r = q; }
                uint64_t ust = r[2*d] | uint64_t(size_t(2*d+1) < r.size() ? r[2*d+1] : 0) << 32; return ust < p;
            };
            for (int b = 63; b >= 0; b--) { auto y = x; y[b / 32] |= 1u << (b % 32); if (kucuk(y)) x = y; }
            return uint64_t(x[1]) << 32 | x[0];
        };
        int n = 0; for (int p = 2; n < 80; p++) { bool a = true; for (int q = 2; q * q <= p; q++) if (p % q == 0) a = false; if (a) { k[n] = kok(p, 3); if (n < 8) h[n] = kok(p, 2); n++; } }
    }
};
inline const Sha2Sabit &sabit() { static const Sha2Sabit s; return s; }

template <class T, int TUR, int R0, int R1, int R2, int R3, int R4, int R5, int S0, int S1, int S2, int S3, int S4, int S5>
inline Veri sha2(const uint8_t *p, size_t n) {
    constexpr int B = sizeof(T), BL = B * 16, KAY = 64 - B * 8;
    static const auto K = [] { std::array<T, TUR> a; for (int i = 0; i < TUR; i++) a[i] = T(sabit().k[i] >> KAY); return a; }();
    T h[8]; for (int i = 0; i < 8; i++) h[i] = T(sabit().h[i] >> KAY);
    auto r = [](T x, int k) { return T(x >> k | x << (B * 8 - k)); };
    auto blok = [&](const uint8_t *b) {
        T w[TUR]; for (int i = 0; i < 16; i++) { w[i] = 0; for (int j = 0; j < B; j++) w[i] = T(w[i] << 8 | b[i * B + j]); }
        for (int i = 16; i < TUR; i++) w[i] = w[i-16] + (r(w[i-15], S0) ^ r(w[i-15], S1) ^ w[i-15] >> S2) + w[i-7] + (r(w[i-2], S3) ^ r(w[i-2], S4) ^ w[i-2] >> S5);
        T v[8]; memcpy(v, h, sizeof v);
        for (int i = 0; i < TUR; i++) {
            T t1 = v[7] + (r(v[4], R3) ^ r(v[4], R4) ^ r(v[4], R5)) + ((v[4] & v[5]) ^ (~v[4] & v[6])) + K[i] + w[i];
            T t2 = (r(v[0], R0) ^ r(v[0], R1) ^ r(v[0], R2)) + ((v[0] & v[1]) ^ (v[0] & v[2]) ^ (v[1] & v[2]));
            memmove(v + 1, v, 7 * sizeof(T)); v[4] += t1; v[0] = t1 + t2;
        }
        for (int i = 0; i < 8; i++) h[i] += v[i];
    };
    size_t i = 0; for (; i + BL <= n; i += BL) blok(p + i);
    uint8_t s[2 * BL] = {0}; size_t k = n - i; if (k) memcpy(s, p + i, k); s[k] = 0x80; size_t u = k + 1 + 2 * B > size_t(BL) ? 2 * BL : BL;
    for (int j = 0; j < 8; j++) s[u - 1 - j] = uint64_t(n) * 8 >> (8 * j);
    blok(s); if (u == size_t(2 * BL)) blok(s + BL);
    Veri o; for (T x : h) for (int j = B * 8 - 8; j >= 0; j -= 8) o.push_back(uint8_t(x >> j)); return o;
}
inline Veri sha256(const uint8_t *p, size_t n) { return sha2<uint32_t, 64, 2, 13, 22, 6, 11, 25, 7, 18, 3, 17, 19, 10>(p, n); }
inline Veri sha512(const uint8_t *p, size_t n) { return sha2<uint64_t, 80, 28, 34, 39, 14, 18, 41, 1, 8, 7, 19, 61, 6>(p, n); }
inline Veri sha256(const Veri &v) { return sha256(v.data(), v.size()); }
inline Veri sha1(const Veri &v) { return sha1(v.data(), v.size()); }
inline Veri hmac512(Veri k, const Veri &m) {
    if (k.size() > 128) k = sha512(k.data(), k.size()); k.resize(128);
    Veri a(k), b(k); for (auto &x : a) x ^= 0x36; for (auto &x : b) x ^= 0x5c;
    ekle(a, m); ekle(b, sha512(a.data(), a.size())); return sha512(b.data(), b.size());
}

// Büyük sayı: 32 bitlik parçalar, küçükten büyüğe
using Sayi = std::vector<uint32_t>;
inline Sayi oku(const uint8_t *p, size_t n) { Sayi s((n + 3) / 4); for (size_t i = 0; i < n; i++) s[i / 4] |= uint32_t(p[n - 1 - i]) << (8 * (i % 4)); return s; }
inline Veri yaz(const Sayi &s, size_t n) { Veri v(n); for (size_t i = 0; i < n && i / 4 < s.size(); i++) v[n - 1 - i] = s[i / 4] >> (8 * (i % 4)); return v; }
inline uint32_t kalan(const Sayi &a, uint32_t m) { uint64_t r = 0; for (size_t i = a.size(); i--;) r = (r << 32 | a[i]) % m; return uint32_t(r); }
inline int kiyas(const Sayi &a, const Sayi &b) { for (size_t i = a.size(); i--;) if (a[i] != b[i]) return a[i] < b[i] ? -1 : 1; return 0; }
inline void cikar(Sayi &a, const Sayi &b) { int64_t c = 0; for (size_t i = 0; i < a.size(); i++) { c += int64_t(a[i]) - (i < b.size() ? b[i] : 0); a[i] = uint32_t(c); c >>= 32; } }
inline Sayi carp(const Sayi &a, const Sayi &b) { Sayi r(a.size() + b.size()); for (size_t i = 0; i < a.size(); i++) { uint64_t c = 0; for (size_t j = 0; j < b.size(); j++) { c += uint64_t(a[i]) * b[j] + r[i+j]; r[i+j] = uint32_t(c); c >>= 32; } r[i + b.size()] = uint32_t(c); } return r; }

struct Montgomery { // tek modül için hızlı üs alma
    Sayi m, r2, bir; uint32_t t;
    explicit Montgomery(const Sayi &mod) : m(mod) {
        uint32_t x = 1; for (int i = 0; i < 5; i++) x *= 2 - m[0] * x; t = ~x + 1;
        size_t n = m.size(); Sayi a(n); a[0] = 1;
        for (size_t i = 0; i < 64 * n; i++) { if (i == 32 * n) bir = a; uint32_t e = a[n-1] >> 31; for (size_t j = n; j--;) a[j] = a[j] << 1 | (j ? a[j-1] >> 31 : 0); if (e || kiyas(a, m) >= 0) cikar(a, m); }
        r2 = a;
    }
    Sayi carp(const Sayi &a, const Sayi &b) const {
        size_t n = m.size(); Sayi s(n + 2);
        for (size_t i = 0; i < n; i++) {
            uint64_t c = 0; for (size_t j = 0; j < n; j++) { c += uint64_t(a[j]) * b[i] + s[j]; s[j] = uint32_t(c); c >>= 32; } c += s[n]; s[n] = uint32_t(c); s[n+1] = c >> 32;
            uint32_t q = s[0] * t; c = (uint64_t(q) * m[0] + s[0]) >> 32; for (size_t j = 1; j < n; j++) { c += uint64_t(q) * m[j] + s[j]; s[j-1] = uint32_t(c); c >>= 32; } c += s[n]; s[n-1] = uint32_t(c); s[n] = s[n+1] + uint32_t(c >> 32);
        }
        bool tasma = s[n]; s.resize(n); if (tasma || kiyas(s, m) >= 0) cikar(s, m); return s;
    }
    Sayi us(const Sayi &a, const Sayi &e) const { Sayi x = carp(a, r2), y = bir; for (size_t i = e.size() * 32; i--;) { y = carp(y, y); if (e[i / 32] >> (i % 32) & 1) y = carp(y, x); } Sayi b(m.size()); b[0] = 1; return carp(y, b); }
};
inline bool asalMi(const Sayi &p) {
    static const std::vector<uint32_t> kucuk = [] { std::vector<uint32_t> v; for (uint32_t i = 3; i < 8000; i += 2) { bool a = true; for (uint32_t q : v) { if (q * q > i) break; if (i % q == 0) { a = false; break; } } if (a) v.push_back(i); } return v; }();
    if (!(p[0] & 1)) return false; for (uint32_t q : kucuk) if (!kalan(p, q)) return false;
    Sayi eksi = p; eksi[0] -= 1; Sayi d = eksi; int s = 0; while (!(d[0] & 1)) { for (size_t i = 0; i < d.size(); i++) d[i] = d[i] >> 1 | (i + 1 < d.size() ? d[i+1] << 31 : 0); s++; }
    Montgomery M(p); Sayi bir(p.size()); bir[0] = 1;
    for (int i = 0; i < 40; i++) { Sayi a(p.size()); a[0] = i ? kucuk[i - 1] : 2; Sayi x = M.us(a, d); if (x == bir || x == eksi) continue; bool ok = false; for (int j = 1; j < s && !ok; j++) { x = M.carp(M.carp(x, x), M.r2); ok = x == eksi; } if (!ok) return false; }
    return true;
}

struct Rsa { Veri n, d; }; // 256'şar bayt; açık üs 65537

/// App Store Connect anahtarından imza anahtarı türetir. GitHub'daki ios-hazirla.js ile aynı sonucu verir; böylece aynı sertifika kullanılır.
inline Rsa rsaTuret(const uint8_t ozel[32], const uint8_t acik[65]) {
    static const uint8_t bas[] = {0x30,0x81,0x87,2,1,0,0x30,0x13,6,7,0x2a,0x86,0x48,0xce,0x3d,2,1,6,8,0x2a,0x86,0x48,0xce,0x3d,3,1,7,4,0x6d,0x30,0x6b,2,1,1,4,0x20}, orta[] = {0xa1,0x44,3,0x42,0};
    Veri tohum(bas, bas + sizeof bas); tohum.insert(tohum.end(), ozel, ozel + 32); tohum.insert(tohum.end(), orta, orta + 5); tohum.insert(tohum.end(), acik, acik + 65);
    Veri k = hmac512(veri("mg-adhoc-imza-v1"), tohum); int sira = 0; const uint32_t e = 65537;
    auto asal = [&] { for (;;) {
        Veri b; while (b.size() < 128) ekle(b, hmac512(k, veri(std::to_string(sira++)))); b[0] |= 0xc0; b[127] |= 1;
        Sayi p = oku(b.data(), 128); if (kalan(p, e) != 1 && asalMi(p)) return p; } };
    Sayi p = asal(), q = asal(), n = carp(p, q); p[0] -= 1; q[0] -= 1; Sayi f = carp(p, q);
    uint64_t a = kalan(f, e), t = 1; for (uint32_t u = e - 2; u; u >>= 1) { if (u & 1) t = t * a % e; a = a * a % e; } // d = (1 + f·(-f⁻¹ mod e)) / e
    uint32_t c = uint32_t(e - t); Sayi d(f.size() + 1); uint64_t el = 1; for (size_t i = 0; i < f.size(); i++) { el += uint64_t(f[i]) * c; d[i] = uint32_t(el); el >>= 32; } d[f.size()] = uint32_t(el);
    uint64_t r = 0; for (size_t i = d.size(); i--;) { r = r << 32 | d[i]; d[i] = uint32_t(r / e); r %= e; }
    return {yaz(n, 256), yaz(d, 256)};
}
inline Veri rsaImzala(const Rsa &a, const Veri &mesaj) { // PKCS#1 v1.5, SHA-256
    static const uint8_t bilgi[] = {0x30,0x31,0x30,0x0d,6,9,0x60,0x86,0x48,1,0x65,3,4,2,1,5,0,4,0x20};
    Veri m(256, 0xff); m[0] = 0; m[1] = 1; m[256 - 52] = 0; memcpy(&m[256 - 51], bilgi, 19); Veri h = sha256(mesaj); memcpy(&m[224], h.data(), 32);
    return yaz(Montgomery(oku(a.n.data(), 256)).us(oku(m.data(), 256), oku(a.d.data(), 256)), 256);
}
}
