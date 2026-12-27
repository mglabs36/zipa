#include "../Kaynak/Motor/Argumanlar.hpp"
#include <cstdio>
int main(int c, char **v) {
    auto a = v[1][0] == 'd' ? zipa::derlemeAyarlari(v[2], v[3], v[4]) : zipa::baglamaAyarlari({v[2]}, v[3], v[4]);
    for (auto &s : a) puts(s.c_str());
}
