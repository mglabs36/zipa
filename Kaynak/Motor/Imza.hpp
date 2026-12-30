// iOS kod imzası: CodeResources, CodeDirectory ve CMS. Apple'ın codesign aracının çıktısıyla aynı düzeni üretir.
#pragma once
#include "Deger.hpp"
#include <algorithm>
#include <ctime>
#include <map>
#include "Kripto.hpp"

namespace zipa {
// ---- DER ----
inline Veri der(uint8_t tur, const Veri &v) { Veri o{tur}; size_t n = v.size(); if (n < 128) o.push_back(n); else { int b = n > 0xffffff ? 4 : n > 0xffff ? 3 : n > 0xff ? 2 : 1; o.push_back(0x80 | b); while (b--) o.push_back(n >> (8 * b)); } ekle(o, v); return o; }
inline Veri dizi(std::initializer_list<Veri> l, uint8_t tur = 0x30) { Veri v; for (auto &x : l) ekle(v, x); return der(tur, v); }
inline Veri oid(std::initializer_list<uint8_t> l) { return der(6, Veri(l)); }
inline Veri tamsayi(Veri v) { size_t i = 0; while (i + 1 < v.size() && !v[i]) i++; v.erase(v.begin(), v.begin() + i); if (v[0] & 0x80) v.insert(v.begin(), 0); return der(2, v); }
struct Der { uint8_t tur = 0; const uint8_t *bas = nullptr, *ic = nullptr, *son = nullptr; bool gecerli() const { return bas; } Veri tum() const { return Veri(bas, son); } Veri icerik() const { return Veri(ic, son); } };
inline Der derOku(const uint8_t *p, const uint8_t *s) {
    if (s - p < 2) return {}; Der d; d.tur = p[0]; size_t n = p[1]; const uint8_t *q = p + 2;
    if (n & 0x80) { int k = n & 0x7f; if (k < 1 || k > 4 || s - q < k) return {}; n = 0; while (k--) n = n << 8 | *q++; }
    if (size_t(s - q) < n) return {}; d.bas = p; d.ic = q; d.son = q + n; return d;
}
inline std::vector<Der> cocuklar(const Der &d) { std::vector<Der> v; if (d.gecerli()) for (const uint8_t *p = d.ic; p < d.son;) { Der c = derOku(p, d.son); if (!c.gecerli()) return {}; v.push_back(c); p = c.son; } return v; }

struct Sertifika { Veri seri, veren, konu; std::string ad; bool gecerli = false; };
inline Sertifika sertifikaOku(const Veri &v) {
    Sertifika s; auto dis = cocuklar(derOku(v.data(), v.data() + v.size())); if (dis.size() < 3) return s; auto t = cocuklar(dis[0]); if (t.size() < 7) return s;
    s.seri = t[1].tum(); s.veren = t[3].tum(); s.konu = t[5].tum();
    for (auto &r : cocuklar(t[5])) for (auto &a : cocuklar(r)) { auto k = cocuklar(a); if (k.size() == 2 && k[0].tum() == Veri{6, 3, 0x55, 4, 3}) s.ad.assign(k[1].ic, k[1].son); }
    s.gecerli = !s.ad.empty(); return s;
}

inline const Veri kRsa = oid({0x2a,0x86,0x48,0x86,0xf7,0x0d,1,1,1}), kRsaSha = oid({0x2a,0x86,0x48,0x86,0xf7,0x0d,1,1,11}), kSha256 = oid({0x60,0x86,0x48,1,0x65,3,4,2,1}), kNull = {5, 0};

/// Hesapta sertifika yoksa Apple'a gönderilecek istek
inline Veri sertifikaIstegi(const Rsa &a, const std::string &ad) {
    Veri acik = dizi({tamsayi(a.n), tamsayi({1, 0, 1})}); acik.insert(acik.begin(), 0);
    Veri konu = dizi({dizi({dizi({oid({0x55, 4, 3}), der(12, veri(ad))})}, 0x31), dizi({dizi({oid({0x55, 4, 6}), der(19, veri("TR"))})}, 0x31)});
    Veri bilgi = dizi({tamsayi({0}), konu, dizi({dizi({kRsa, kNull}), der(3, acik)}), der(0xa0, {})});
    Veri im = rsaImzala(a, bilgi); im.insert(im.begin(), 0); return dizi({bilgi, dizi({kRsaSha, kNull}), der(3, im)});
}

/// Uygulamayı telefona kurarken kullanılan yerel sunucunun sertifikaları. acik: PKCS#1 açık anahtar (DER).
/// Kök sertifika yalnızca ev içi ağ adresleri için geçerlidir; başka hiçbir site adına kullanılamaz.
inline Veri sunucuSertifikasi(const Rsa &kok, const Veri &acik, bool kokMu, const std::vector<Veri> &ipler, const Veri &seri, time_t bas, time_t bit) {
    auto kisaOid = [](uint8_t n) { return oid({0x55, 0x1d, n}); }; const Veri evet = {1, 1, 0xff};
    auto ek = [&](uint8_t n, bool kritik, const Veri &v) { return kritik ? dizi({kisaOid(n), evet, der(4, v)}) : dizi({kisaOid(n), der(4, v)}); };
    auto ad = [](const char *a) { return dizi({dizi({dizi({oid({0x55, 4, 3}), der(12, veri(a))})}, 0x31)}); };
    auto zaman = [](time_t z) { char t[20]; struct tm g; gmtime_r(&z, &g); strftime(t, sizeof t, "%y%m%d%H%M%SZ", &g); return der(23, veri(t)); };
    auto bilgi = [](const Veri &a) { Veri b = a; b.insert(b.begin(), 0); return dizi({dizi({kRsa, kNull}), der(3, b)}); };
    const Veri kokAcik = dizi({tamsayi(kok.n), tamsayi({1, 0, 1})}), kokNo = sha1(kokAcik);
    Veri e;
    if (kokMu) {
        ekle(e, ek(19, true, dizi({evet, tamsayi({0})}))); ekle(e, ek(15, true, {3, 2, 1, 6})); ekle(e, ek(14, false, der(4, kokNo)));
        Veri izin = dizi({der(0x82, veri("zipa.invalid"))}); // hiçbir gerçek alan adına izin yok
        for (auto &a : std::vector<Veri>{{127,0,0,1,255,255,255,255}, {10,0,0,0,255,0,0,0}, {172,16,0,0,255,240,0,0}, {192,168,0,0,255,255,0,0}}) ekle(izin, dizi({der(0x87, a)}));
        ekle(e, ek(30, true, dizi({der(0xa0, izin)})));
    } else {
        Veri adlar; for (auto &i : ipler) ekle(adlar, der(0x87, i));
        ekle(e, ek(15, true, {3, 2, 5, 0xa0})); ekle(e, ek(37, false, dizi({oid({0x2b, 6, 1, 5, 5, 7, 3, 1})}))); ekle(e, ek(17, false, der(0x30, adlar)));
        ekle(e, ek(35, false, dizi({der(0x80, kokNo)}))); ekle(e, ek(14, false, der(4, sha1(acik))));
    }
    Veri t = dizi({der(0xa0, tamsayi({2})), tamsayi(seri), dizi({kRsaSha, kNull}), ad("Zipa Kurulum"), dizi({zaman(bas), zaman(bit)}), ad(kokMu ? "Zipa Kurulum" : "Zipa"), bilgi(kokMu ? kokAcik : acik), der(0xa3, der(0x30, e))});
    Veri im = rsaImzala(kok, t); im.insert(im.begin(), 0); return dizi({t, dizi({kRsaSha, kNull}), der(3, im)});
}

inline std::string b64(const Veri &v) { static const char *t = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"; std::string s; for (size_t i = 0; i < v.size(); i += 3) { uint32_t x = v[i] << 16 | (i + 1 < v.size() ? v[i+1] << 8 : 0) | (i + 2 < v.size() ? v[i+2] : 0); s += t[x >> 18]; s += t[x >> 12 & 63]; s += i + 1 < v.size() ? t[x >> 6 & 63] : '='; s += i + 2 < v.size() ? t[x & 63] : '='; } return s; }
inline std::string kacis(const std::string &s) { std::string o; for (char c : s) if (c == '&') o += "&amp;"; else if (c == '<') o += "&lt;"; else if (c == '>') o += "&gt;"; else o += c; return o; }
inline const std::string kPlist = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n<plist version=\"1.0\">\n";

using Dosyalar = std::map<std::string, Veri>; // uygulama klasörüne göre yol → içerik

inline std::string kaynakListesi(const Dosyalar &d) {
    auto dil = [](const std::string &a) { return a.find(".lproj/") != std::string::npos && a.rfind("Base.lproj/", 0) != 0; };
    std::string s = kPlist + "<dict>\n\t<key>files</key>\n\t<dict>\n";
    for (auto &[a, v] : d) {
        s += "\t\t<key>" + kacis(a) + "</key>\n";
        if (dil(a)) s += "\t\t<dict>\n\t\t\t<key>hash</key>\n\t\t\t<data>\n\t\t\t" + b64(sha1(v)) + "\n\t\t\t</data>\n\t\t\t<key>optional</key>\n\t\t\t<true/>\n\t\t</dict>\n";
        else s += "\t\t<data>\n\t\t" + b64(sha1(v)) + "\n\t\t</data>\n";
    }
    s += "\t</dict>\n\t<key>files2</key>\n\t<dict>\n";
    for (auto &[a, v] : d) if (a != "Info.plist" && a != "PkgInfo")
        s += "\t\t<key>" + kacis(a) + "</key>\n\t\t<dict>\n\t\t\t<key>hash2</key>\n\t\t\t<data>\n\t\t\t" + b64(sha256(v)) + "\n\t\t\t</data>\n" + (dil(a) ? "\t\t\t<key>optional</key>\n\t\t\t<true/>\n" : "") + "\t\t</dict>\n";
    s += "\t</dict>\n\t<key>rules</key>\n\t<dict>\n";
    auto kural = [&](const char *desen, const char *isaret, const char *agirlik) { s += std::string("\t\t<key>") + desen + "</key>\n"; if (!agirlik) { s += "\t\t<true/>\n"; return; } s += "\t\t<dict>\n"; if (*isaret) s += std::string("\t\t\t<key>") + isaret + "</key>\n\t\t\t<true/>\n"; s += std::string("\t\t\t<key>weight</key>\n\t\t\t<real>") + agirlik + "</real>\n\t\t</dict>\n"; };
    kural("^.*", "", nullptr); kural("^.*\\.lproj/", "optional", "1000"); kural("^.*\\.lproj/locversion.plist$", "omit", "1100"); kural("^Base\\.lproj/", "", "1010"); kural("^version.plist$", "", nullptr);
    s += "\t</dict>\n\t<key>rules2</key>\n\t<dict>\n";
    kural(".*\\.dSYM($|/)", "", "11"); kural("^(.*/)?\\.DS_Store$", "omit", "2000"); kural("^.*", "", nullptr); kural("^.*\\.lproj/", "optional", "1000"); kural("^.*\\.lproj/locversion.plist$", "omit", "1100"); kural("^Base\\.lproj/", "", "1010"); kural("^Info\\.plist$", "omit", "20"); kural("^PkgInfo$", "omit", "20"); kural("^embedded\\.provisionprofile$", "", "20"); kural("^version\\.plist$", "", "20");
    return s + "\t</dict>\n</dict>\n</plist>\n";
}

inline void b4(Veri &v, uint32_t x) { for (int i = 24; i >= 0; i -= 8) v.push_back(x >> i); }
inline void b8(Veri &v, uint64_t x) { b4(v, x >> 32); b4(v, uint32_t(x)); }
inline Veri kutu(uint32_t m, const Veri &v) { Veri o; b4(o, m); b4(o, v.size() + 8); ekle(o, v); return o; }

inline Veri gereksinim(const std::string &kimlik, const std::string &ad) {
    auto yazi = [](Veri &v, const Veri &s) { b4(v, s.size()); ekle(v, s); while (v.size() % 4) v.push_back(0); };
    Veri i; b4(i, 1); b4(i, 6); b4(i, 2); yazi(i, veri(kimlik)); b4(i, 6); b4(i, 15); b4(i, 6); b4(i, 11); b4(i, 0); yazi(i, veri("subject.CN")); b4(i, 1); yazi(i, veri(ad));
    b4(i, 14); b4(i, 1); yazi(i, {0x2a,0x86,0x48,0x86,0xf7,0x63,0x64,6,2,1}); b4(i, 0);
    Veri d; b4(d, 1); b4(d, 3); b4(d, 20); ekle(d, kutu(0xfade0c00, i)); return kutu(0xfade0c01, d);
}
/// Yetki listesi (entitlements). Apple anahtarların sıralı olmasını bekler.
inline Deger yetkiler(const std::string &kimlik, const std::string &takim, const Deger &ek) {
    std::map<std::string, Deger> m; for (auto &x : ek.h) m[x.first] = x.second;
    m["application-identifier"] = takim + "." + kimlik; m["com.apple.developer.team-identifier"] = takim; m["get-task-allow"] = Deger::mantik(false);
    Deger d = Deger::harita(); for (auto &x : m) d.h.push_back(x); return d;
}
inline std::string yetkiXml(const Deger &d) {
    switch (d.tur) {
    case Deger::Mantik: return "<" + d.s + "/>"; case Deger::Sayi: return "<integer>" + d.s + "</integer>";
    case Deger::Liste: { std::string s = "<array>"; for (auto &x : d.l) s += yetkiXml(x); return s + "</array>"; }
    case Deger::Harita: { std::string s = "<dict>\n"; for (auto &x : d.h) s += "<key>" + kacis(x.first) + "</key>" + yetkiXml(x.second) + "\n"; return s + "</dict>"; }
    default: return "<string>" + kacis(d.s) + "</string>"; }
}
inline Veri yetkiDer(const Deger &d) {
    Veri v;
    switch (d.tur) {
    case Deger::Mantik: return {1, 1, uint8_t(d.s == "true" ? 0xff : 0)};
    case Deger::Sayi: { Veri b; for (unsigned long long n = strtoull(d.s.c_str(), nullptr, 10); n || b.empty(); n >>= 8) b.insert(b.begin(), uint8_t(n)); if (b[0] & 0x80) b.insert(b.begin(), 0); return der(2, b); }
    case Deger::Liste: for (auto &x : d.l) ekle(v, yetkiDer(x)); return der(0x30, v);
    case Deger::Harita: { std::map<std::string, Deger> m(d.h.begin(), d.h.end()); for (auto &x : m) ekle(v, dizi({der(12, veri(x.first)), yetkiDer(x.second)})); return der(0xb0, v); }
    default: return der(12, veri(d.s)); }
}

inline Veri cms(const Veri &klasor, const Veri &sertifika, const std::vector<Veri> &zincir, const Rsa &a, time_t zaman) {
    Sertifika s = sertifikaOku(sertifika); Veri oz = sha256(klasor), kisa(oz.begin(), oz.begin() + 20);
    char t[16]; struct tm g; gmtime_r(&zaman, &g); strftime(t, sizeof t, "%y%m%d%H%M%SZ", &g);
    std::string liste = kPlist + "<dict>\n\t<key>cdhashes</key>\n\t<array>\n\t\t<data>\n\t\t" + b64(kisa) + "\n\t\t</data>\n\t</array>\n</dict>\n</plist>\n";
    auto oz9 = [](uint8_t n) { return oid({0x2a,0x86,0x48,0x86,0xf7,0x0d,1,9,n}); }; auto elma = [](uint8_t n) { return oid({0x2a,0x86,0x48,0x86,0xf7,0x63,0x64,9,n}); };
    const Veri duz = oid({0x2a,0x86,0x48,0x86,0xf7,0x0d,1,7,1});
    std::vector<Veri> o = {dizi({oz9(3), dizi({duz}, 0x31)}), dizi({oz9(5), dizi({der(23, veri(t))}, 0x31)}), dizi({oz9(4), dizi({der(4, oz)}, 0x31)}),
                           dizi({elma(2), dizi({dizi({kSha256, der(4, oz)})}, 0x31)}), dizi({elma(1), dizi({der(4, veri(liste))}, 0x31)})};
    std::sort(o.begin(), o.end()); Veri ozellik; for (auto &x : o) ekle(ozellik, x);
    Veri imza = rsaImzala(a, der(0x31, ozellik)), tum; for (auto &z : zincir) ekle(tum, z); ekle(tum, sertifika);
    const Veri sha = dizi({kSha256, kNull});
    Veri imzalayan = dizi({tamsayi({1}), dizi({s.veren, s.seri}), sha, der(0xa0, ozellik), dizi({kRsaSha, kNull}), der(4, imza)});
    return dizi({oid({0x2a,0x86,0x48,0x86,0xf7,0x0d,1,7,2}), der(0xa0, dizi({tamsayi({1}), dizi({sha}, 0x31), dizi({duz}), der(0xa0, tum), dizi({imzalayan}, 0x31)}))});
}

/// ana: uygulamanın ya da eklentinin programı (yetki alır); kütüphanelerde false. ek: temel üç yetkiye eklenecekler.
struct ImzaBilgisi { std::string kimlik, takim; Veri sertifika; std::vector<Veri> zincir; Rsa anahtar; time_t zaman; bool ana = true; Deger ek; };

/// "Universal" kabındaki programı düz arm64 yapar (Flutter, App.framework'ü tek mimari olsa bile bu kaba koyar). Kap değilse dokunmaz.
inline std::string arm64Ayikla(Veri &p) {
    auto b4o = [&](size_t i) { return uint32_t(p[i]) << 24 | uint32_t(p[i + 1]) << 16 | uint32_t(p[i + 2]) << 8 | p[i + 3]; };
    auto b8o = [&](size_t i) { return uint64_t(b4o(i)) << 32 | b4o(i + 4); };
    if (p.size() < 8 || (b4o(0) != 0xcafebabe && b4o(0) != 0xcafebabf)) return "";
    const bool genis = b4o(0) == 0xcafebabf; const size_t kayit = genis ? 32 : 20, n = b4o(4);
    if (n > 32 || 8 + n * kayit > p.size()) return "Universal program başlığı bozuk.";
    uint64_t yer = 0, boy = 0;
    for (size_t i = 0; i < n; i++) {
        const size_t k = 8 + i * kayit; if (b4o(k) != 0x0100000c) continue;
        const bool duz = (b4o(k + 4) & 0xffffff) != 2; if (boy && !duz) continue; // arm64, arm64e'den önce gelir
        yer = genis ? b8o(k + 8) : b4o(k + 8); boy = genis ? b8o(k + 16) : b4o(k + 12); if (duz) break;
    }
    if (!boy) return "Programda arm64 parçası yok.";
    if (yer > p.size() || boy > p.size() - yer) return "Universal program başlığı bozuk.";
    p.erase(p.begin() + yer + boy, p.end()); p.erase(p.begin(), p.begin() + yer); return "";
}

/// Programı yerinde imzalar. dosyalar: program dışındaki her şey (Info.plist ve embedded.mobileprovision dahil). Hata yoksa boş metin döner.
inline std::string imzala(Veri &p, const Dosyalar &dosyalar, const ImzaBilgisi &b, std::string &kaynaklar) {
    auto o4 = [&](size_t i) { uint32_t x; memcpy(&x, &p[i], 4); return x; }; auto o8 = [&](size_t i) { uint64_t x; memcpy(&x, &p[i], 8); return x; };
    auto y4 = [&](size_t i, uint32_t x) { memcpy(&p[i], &x, 4); }; auto y8 = [&](size_t i, uint64_t x) { memcpy(&p[i], &x, 8); };
    Sertifika s = sertifikaOku(b.sertifika); if (!s.gecerli) return "Sertifika okunamadı.";
    if (b.zincir.empty() || sertifikaOku(b.zincir[0]).konu != s.veren) return "Sertifikayı veren Apple ara sertifikası Zipa'da yok.";
    if (const std::string h = arm64Ayikla(p); !h.empty()) return h;
    if (p.size() < 32 || o4(0) != 0xfeedfacf) return "Program dosyası 64 bit Mach-O değil.";
    size_t o = 32, le = 0, cs = 0; uint64_t metin = 0;
    for (uint32_t i = 0; i < o4(16); i++) {
        if (o + 8 > p.size() || o4(o + 4) < 8 || o + o4(o + 4) > p.size()) return "Program başlığı bozuk.";
        if (o4(o) == 0x1d) cs = o;
        if (o4(o) == 0x19) { if (!strncmp((char *)&p[o + 8], "__TEXT", 16)) metin = o8(o + 48); if (!strncmp((char *)&p[o + 8], "__LINKEDIT", 16)) le = o; }
        o += o4(o + 4);
    }
    if (!cs || !le) return "Programda imza için ayrılmış yer yok.";
    const uint32_t sinir = o4(cs + 8); if (sinir > p.size() || sinir < o8(le + 40)) return "İmza yeri geçersiz.";
    kaynaklar = dosyalar.empty() ? "" : kaynakListesi(dosyalar); const uint32_t kS = 16384, sayfa = (sinir + kS - 1) / kS;
    const uint32_t yer = (4096 + 32 * sayfa + 16000 + 15) & ~15u; p.resize(sinir); // başlık değiştikten sonra sayfalar özetlenir
    const uint64_t boy = sinir - o8(le + 40) + yer; y4(cs + 12, yer); y8(le + 48, boy); y8(le + 32, (boy + 0x3fff) & ~uint64_t(0x3fff));
    const Deger yt = b.ana ? yetkiler(b.kimlik, b.takim, b.ek) : Deger();
    const Veri ger = gereksinim(b.kimlik, s.ad), xml = kutu(0xfade7171, veri(kPlist + yetkiXml(yt) + "</plist>\n")), yd = kutu(0xfade7172, dizi({tamsayi({1}), yetkiDer(yt)}, 0x70));
    // dosyalar boşsa imzalanan şey tek başına bir kütüphanedir: Info.plist ve kaynak listesi yoktur
    auto ip = dosyalar.find("Info.plist"); if (ip == dosyalar.end() && !dosyalar.empty()) return "Info.plist yok.";
    const Veri bos(32); std::vector<Veri> ozel; if (b.ana) ozel = {sha256(yd), bos, sha256(xml), bos};
    if (dosyalar.empty()) { ozel.push_back(sha256(ger)); ozel.push_back(bos); } else { ozel.push_back(sha256(veri(kaynaklar))); ozel.push_back(sha256(ger)); ozel.push_back(sha256(ip->second)); }
    const uint32_t kb = 88, tb = kb + b.kimlik.size() + 1, hb = tb + b.takim.size() + 1 + 32 * ozel.size();
    Veri k; b4(k, 0x20400); b4(k, 0); b4(k, hb); b4(k, kb); b4(k, ozel.size()); b4(k, sayfa); b4(k, sinir); ekle(k, {32, 2, 0, 14}); b4(k, 0); b4(k, 0); b4(k, tb); b4(k, 0); b8(k, 0); b8(k, 0); b8(k, metin); b8(k, b.ana ? 1 : 0);
    ekle(k, veri(b.kimlik)); k.push_back(0); ekle(k, veri(b.takim)); k.push_back(0); for (auto &h : ozel) ekle(k, h);
    for (uint32_t i = 0; i < sayfa; i++) ekle(k, sha256(&p[size_t(i) * kS], std::min<size_t>(kS, sinir - size_t(i) * kS)));
    const Veri cd = kutu(0xfade0c02, k); std::vector<std::pair<uint32_t, Veri>> parca = {{0, cd}, {2, ger}}; if (b.ana) { parca.push_back({5, xml}); parca.push_back({7, yd}); } parca.push_back({0x10000, kutu(0xfade0b01, cms(cd, b.sertifika, b.zincir, b.anahtar, b.zaman))});
    Veri dizin, govde; uint32_t bas = 12 + 8 * parca.size(); b4(dizin, parca.size()); for (auto &[t, v] : parca) { b4(dizin, t); b4(dizin, bas + govde.size()); ekle(govde, v); } ekle(dizin, govde);
    const Veri tum = kutu(0xfade0cc0, dizin); if (tum.size() > yer) return "İmza ayrılan yere sığmadı."; ekle(p, tum); p.resize(size_t(sinir) + yer); return "";
}
}
