// Zip açıcı ile proje çeviriciyi bilgisayarda dener: proje <zip> <hedef klasör> → zipa.json
#include "../Kaynak/Motor/Proje.hpp"
#include <iostream>
int main(int c, char **v) {
    if (c == 3) { std::cout << zipa::zipProje(v[1], v[2]) << "\n"; return 0; }
    std::cout << zipa::json(zipa::ProjeCevirici::cevir(v[c - 1])) << "\n";
}
