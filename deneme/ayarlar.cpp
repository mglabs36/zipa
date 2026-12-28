#include "../Kaynak/Motor/Argumanlar.hpp"
#include <cstdio>
int main(int c, char **v) { // d kaynak nesne sdk [başlık klasörü] | s nesne sdk swift önbellek köprü başlık kaynak… ("-" boş demek) | b nesne çıktı sdk | B çıktı sdk nesne…
    zipa::Is is; std::vector<std::string> a, l;
    switch (v[1][0]) {
    case 'd': if (c > 5) is.basliklar = {v[5]}; a = zipa::derlemeAyarlari(is, v[2], v[3], v[4]); break;
    case 's': if (std::string(v[6]) != "-") is.kopru = v[6]; if (std::string(v[7]) != "-") is.basliklar = {v[7]}; for (int i = 8; i < c; i++) l.push_back(v[i]); a = zipa::swiftAyarlari(is, l, v[2], v[3], v[4], v[5]); break;
    case 'B': for (int i = 4; i < c; i++) l.push_back(v[i]); a = zipa::baglamaAyarlari(is, l, v[2], v[3], true); break;
    default: a = zipa::baglamaAyarlari(is, {v[2]}, v[3], v[4]);
    }
    for (auto &s : a) puts(s.c_str());
}
