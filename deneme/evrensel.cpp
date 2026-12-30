// "Universal" kabındaki programların imzasını dener: evrensel <düz arm64 program> [imzalanması gereken başka dosyalar]
#include "../Kaynak/Motor/Imza.hpp"
#include <fstream>
#include <iostream>
#include <iterator>
using namespace zipa;
static Veri dosya(const std::string &y) { std::ifstream f(y, std::ios::binary); return Veri(std::istreambuf_iterator<char>(f), {}); }
static void dogru(bool d, const std::string &ne) { std::cout << (d ? "tamam: " : "YANLIŞ: ") << ne << "\n"; if (!d) exit(1); }

struct Parca { uint32_t tur, alt; Veri v; };
static const uint32_t kArm = 0x0100000c, kX86 = 0x01000007;
/// lipo'nun yaptığı kap; genis: 64 bitlik (cafebabf) başlık
static Veri kap(const std::vector<Parca> &l, bool genis = false) {
    Veri o; auto b4 = [&](uint32_t x) { for (int i = 24; i >= 0; i -= 8) o.push_back(uint8_t(x >> i)); }; auto b8 = [&](uint64_t x) { b4(uint32_t(x >> 32)); b4(uint32_t(x)); };
    b4(genis ? 0xcafebabf : 0xcafebabe); b4(uint32_t(l.size())); size_t yer = 16384;
    for (auto &p : l) { b4(p.tur); b4(p.alt); if (genis) { b8(yer); b8(p.v.size()); b4(14); b4(0); } else { b4(uint32_t(yer)); b4(uint32_t(p.v.size())); b4(14); } yer = (yer + p.v.size() + 16383) & ~size_t(16383); }
    for (auto &p : l) { o.resize((o.size() + 16383) & ~size_t(16383)); o.insert(o.end(), p.v.begin(), p.v.end()); }
    return o;
}
static Veri turlu(Veri v, uint32_t tur, uint32_t alt) { memcpy(&v[4], &tur, 4); memcpy(&v[8], &alt, 4); return v; }

int main(int c, char **v) {
    const Veri duz = dosya(v[1]); dogru(duz.size() > 32, "örnek program okundu");
    uint8_t a[32], n[65]; for (int i = 0; i < 65; i++) { if (i < 32) a[i] = uint8_t(i + 1); n[i] = uint8_t(3 * i + 4); }
    ImzaBilgisi b{"com.dene", "TAKIM12345", {}, {}, rsaTuret(a, n), 1767000000}; b.ana = false;
    b.sertifika = sunucuSertifikasi(b.anahtar, Veri(), true, {}, Veri(16, 7), 1760000000, 1790000000); b.zincir = {b.sertifika, b.sertifika}; // kendi kendini imzalayan deneme sertifikası
    const Dosyalar d{{"Info.plist", veri("<plist/>")}};
    auto imza = [&](Veri p, std::string &h) { std::string k; h = imzala(p, d, b, k); return p; };
    std::string h; const Veri beklenen = imza(duz, h); dogru(h.empty(), "düz arm64 imzalandı " + h);
    Veri ayni = duz; dogru(arm64Ayikla(ayni).empty() && ayni == duz, "düz arm64'e dokunulmadı");

    const Parca arm{kArm, 0, duz}, x86{kX86, 3, turlu(duz, kX86, 3)}, e{kArm, 0x80000002, turlu(duz, kArm, 0x80000002)};
    // Kaptan çıkan imza, düz dosyanınkiyle bayt bayt aynı olmalı: doğru parça seçilmiş demektir
    auto olmali = [&](const std::string &ad, const Veri &p) { const Veri s = imza(p, h); dogru(h.empty() && s == beklenen, ad + " " + h); };
    for (bool g : {false, true}) {
        const std::string s = g ? " (64 bitlik kap)" : "";
        olmali("tek mimarili universal" + s, kap({arm}, g)); olmali("arm64 + x86_64" + s, kap({arm, x86}, g)); olmali("x86_64 + arm64" + s, kap({x86, arm}, g));
        olmali("arm64e + arm64" + s, kap({e, arm}, g)); olmali("arm64 + arm64e" + s, kap({arm, e}, g));
    }
    auto olmamali = [&](const std::string &ad, const Veri &p, const std::string &beklenenHata) { imza(p, h); dogru(!h.empty() && (beklenenHata.empty() || h == beklenenHata), ad + ": " + h); };
    olmamali("arm64 içermeyen", kap({x86}), "Programda arm64 parçası yok."); olmamali("boş kap", kap({}), "Programda arm64 parçası yok.");
    const std::string bozuk = "Universal program başlığı bozuk.";
    const Veri tam = kap({x86, arm}), genis = kap({arm}, true); olmamali("yarım kalmış", Veri(tam.begin(), tam.end() - 100), bozuk); olmamali("başlığı yarım", Veri(tam.begin(), tam.begin() + 30), bozuk); olmamali("64 bitlik kap yarım", Veri(genis.begin(), genis.end() - 1), bozuk);
    Veri asan = genis; std::fill(asan.begin() + 16, asan.begin() + 32, 0xff); olmamali("taşan adres", asan, bozuk);
    Veri cok = kap({arm}); std::fill(cok.begin() + 4, cok.begin() + 8, 0xff); olmamali("uydurma parça sayısı", cok, bozuk);
    olmamali("iç içe kap", kap({{kArm, 0, kap({arm})}}), "Program dosyası 64 bit Mach-O değil.");
    // Her uzunlukta kesilen başlık çökmemeli
    for (size_t i = 0; i < 80; i++) { Veri k(tam.begin(), tam.begin() + i); imza(k, h); if (h.empty()) dogru(false, "kesik başlık imzalandı"); }
    dogru(true, "kesik başlıklar çökmedi");
    for (int i = 2; i < c; i++) { imza(dosya(v[i]), h); dogru(h.empty(), std::string(v[i]) + " imzalandı " + h); }
}
