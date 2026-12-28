// Zip açıcı ile proje çeviriciyi bilgisayarda dener: proje <zip> <hedef klasör> → zipa.json
#include "../Kaynak/Motor/Proje.hpp"
#include <iostream>
int main(int c, char **v) {
    if (c == 3) { std::string h = zipa::zipAc(v[1], v[2]); if (!h.empty()) { std::cerr << h << "\n"; return 1; } }
    std::cout << zipa::json(zipa::ProjeCevirici::cevir(v[c - 1])) << "\n";
}
