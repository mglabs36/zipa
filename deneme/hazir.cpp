// hazir <uygulama.app> <tarif.json> <n+d> <sertifika> <ara> <kök> <profil> <takım> <çıktı.ipa>
#include "../Kaynak/Motor/Motor.h"
#include <cstdio>
#include <fstream>
#include <iterator>
#include <string>
static std::string oku(const char *y) { std::ifstream f(y, std::ios::binary); return {std::istreambuf_iterator<char>(f), {}}; }
int main(int, char **v) {
    const std::string t = oku(v[2]), a = oku(v[3]); ZipaImza z{"", v[8], v[7], v[4], v[5], v[6], reinterpret_cast<const uint8_t *>(a.data())};
    char *h = zipa_hazir_paketle(v[1], t.c_str(), &z, v[9]); if (h) puts(h); return h != nullptr;
}
