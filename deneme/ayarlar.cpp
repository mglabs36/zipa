#include "../Kaynak/Motor/Argumanlar.hpp"
#include <cstdio>
int main(int c, char **v) { // d kaynak nesne sdk | s kaynak nesne sdk swift önbellek | b nesne çıktı sdk | B nesne1 nesne2 çıktı sdk
    auto a = v[1][0] == 'd' ? zipa::derlemeAyarlari(v[2], v[3], v[4]) : v[1][0] == 's' ? zipa::swiftAyarlari(v[2], v[3], v[4], v[5], v[6])
           : v[1][0] == 'B' ? zipa::baglamaAyarlari({v[2], v[3]}, v[4], v[5], true) : zipa::baglamaAyarlari({v[2]}, v[3], v[4]);
    for (auto &s : a) puts(s.c_str());
}
