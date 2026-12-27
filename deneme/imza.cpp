// İmza kodunu bilgisayarda dener.
#include "../Kaynak/Motor/Imza.hpp"
#include "../Kaynak/Motor/Paket.hpp"
#include <fstream>
#include <iostream>
#include <iterator>
using namespace zipa;
static Veri dosya(const std::string &y) { std::ifstream f(y, std::ios::binary); return Veri(std::istreambuf_iterator<char>(f), {}); }
static void kaydet(const std::string &y, const Veri &v) { std::ofstream(y, std::ios::binary).write((const char *)v.data(), v.size()); }
static std::string hex(const Veri &v) { std::string s; char b[3]; for (auto x : v) snprintf(b, 3, "%02x", x), s += b; return s; }
int main(int c, char **v) {
    std::string is = v[1];
    if (is == "ozet") { Veri d = dosya(v[2]); std::cout << hex(sha1(d)) << "\n" << hex(sha256(d)) << "\n" << hex(sha512(d.data(), d.size())) << "\n"; }
    if (is == "turet") { Veri d = dosya(v[2]); Rsa r = rsaTuret(d.data(), d.data() + 32); Veri o = r.n; ekle(o, r.d); kaydet(v[3], o); } // özel(32)+açık(65) → n+d
    if (is == "istek") { Veri a = dosya(v[2]); kaydet(v[3], sertifikaIstegi({Veri(a.begin(), a.begin() + 256), Veri(a.begin() + 256, a.end())}, "MGLabs")); }
    if (is == "imzala") { // program klasör anahtar sertifika ara kök kimlik takım çıktıKlasörü
        Veri p = dosya(v[2]), a = dosya(v[4]); Dosyalar d; std::string ad, k; std::string l = v[11]; size_t i = 0;
        while (i < l.size()) { size_t j = l.find(',', i); if (j == std::string::npos) j = l.size(); ad = l.substr(i, j - i); d[ad] = dosya(std::string(v[3]) + "/" + ad); i = j + 1; }
        std::string h = imzala(p, d, {v[8], v[9], dosya(v[5]), {dosya(v[6]), dosya(v[7])}, {Veri(a.begin(), a.begin() + 256), Veri(a.begin() + 256, a.end())}, time(nullptr)}, k);
        if (!h.empty()) { std::cerr << h << "\n"; return 1; }
        kaydet(std::string(v[10]) + "/program", p); kaydet(std::string(v[10]) + "/CodeResources", veri(k));
    }
}
