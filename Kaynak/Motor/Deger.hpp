// YAML (project.yml), eski tarz plist (project.pbxproj) ve JSON için ortak ağaç.
#pragma once
#include <cstdio>
#include <cstring>
#include <string>
#include <utility>
#include <vector>

namespace zipa {
struct Deger {
    enum Tur { Bos, Yazi, Sayi, Mantik, Liste, Harita } tur = Bos;
    std::string s; std::vector<Deger> l; std::vector<std::pair<std::string, Deger>> h;
    Deger() {} Deger(const char *x) : tur(Yazi), s(x) {} Deger(std::string x) : tur(Yazi), s(std::move(x)) {}
    static Deger mantik(bool b) { Deger d; d.tur = Mantik; d.s = b ? "true" : "false"; return d; }
    static Deger liste() { Deger d; d.tur = Liste; return d; } static Deger harita() { Deger d; d.tur = Harita; return d; }
    const Deger &operator[](const std::string &a) const { static const Deger yok; for (auto &x : h) if (x.first == a) return x.second; return yok; }
    void koy(const std::string &a, Deger v) { tur = Harita; for (auto &x : h) if (x.first == a) { x.second = std::move(v); return; } h.emplace_back(a, std::move(v)); }
    void ekle(Deger v) { tur = Liste; l.push_back(std::move(v)); }
    bool var() const { return tur != Bos; } bool harita_mi() const { return tur == Harita; } bool liste_mi() const { return tur == Liste; }
    /// Tek değer de liste gibi gezilebilsin
    std::vector<Deger> hepsi() const { if (tur == Liste) return l; if (tur == Bos) return {}; return {*this}; }
};

inline std::string json(const Deger &d) {
    auto y = [](const std::string &s) { std::string o = "\""; char b[8]; for (unsigned char c : s) { if (c == '"' || c == '\\') { o += '\\'; o += c; } else if (c == '\n') o += "\\n"; else if (c < 32) { snprintf(b, 8, "\\u%04x", c); o += b; } else o += c; } return o + "\""; };
    std::string o; switch (d.tur) {
    case Deger::Bos: return "null"; case Deger::Yazi: return y(d.s); case Deger::Mantik: case Deger::Sayi: return d.s;
    case Deger::Liste: o = "["; for (auto &x : d.l) { if (o.size() > 1) o += ","; o += json(x); } return o + "]";
    case Deger::Harita: o = "{"; for (auto &x : d.h) { if (o.size() > 1) o += ","; o += y(x.first) + ":" + json(x.second); } return o + "}"; } return "null";
}

// ---- YAML: XcodeGen dosyalarında geçen bölümü ----
class Yaml {
    struct Satir { int g; std::string s; int no; }; std::vector<Satir> t; size_t i = 0; int derinlik = 0;
    static constexpr int enDerin = 100; // iç içe geçmiş bozuk dosyalar yığını taşırmasın
    static std::string kirp(const std::string &s) { size_t a = s.find_first_not_of(" \t\r"), b = s.find_last_not_of(" \t\r"); return a == std::string::npos ? "" : s.substr(a, b - a + 1); }
    static std::string yorumsuz(const std::string &s) { char q = 0; for (size_t k = 0; k < s.size(); k++) { char c = s[k]; if (q) { if (c == '\\' && q == '"') k++; else if (c == q) q = 0; } else if ((c == '"' || c == '\'') && (k == 0 || strchr(" :[{,-", s[k - 1]))) q = c; else if (c == '#' && (k == 0 || s[k - 1] == ' ' || s[k - 1] == '\t')) return s.substr(0, k); } return s; }
    static size_t ikiNokta(const std::string &s) { char q = 0; int d = 0; for (size_t k = 0; k < s.size(); k++) { char c = s[k]; if (q) { if (c == '\\' && q == '"') k++; else if (c == q) q = 0; } else if ((c == '"' || c == '\'') && k == 0) q = c; else if (c == '{' || c == '[') d++; else if (c == '}' || c == ']') d--; else if (c == ':' && d <= 0 && (k + 1 == s.size() || s[k + 1] == ' ')) return k; } return std::string::npos; }
    static std::string tirnaksiz(const std::string &s) { if (s.size() < 2 || (s[0] != '"' && s[0] != '\'') || s.back() != s[0]) return s; std::string o; for (size_t k = 1; k + 1 < s.size(); k++) { if (s[0] == '\'' && s[k] == '\'' && s[k + 1] == '\'') { o += '\''; k++; } else if (s[0] == '"' && s[k] == '\\' && k + 2 < s.size()) { char c = s[++k]; o += c == 'n' ? '\n' : c == 't' ? '\t' : c; } else o += s[k]; } return o; }
    static Deger tek(const std::string &h) { std::string s = kirp(h); if (s.empty() || s == "~" || s == "null") return {}; if (s[0] == '"' || s[0] == '\'') return Deger(tirnaksiz(s)); if (s == "true" || s == "True") return Deger::mantik(true); if (s == "false" || s == "False") return Deger::mantik(false); Deger d(s); if (s.size() < 10 && s.find_first_not_of("0123456789") == std::string::npos && (s[0] != '0' || s.size() == 1)) d.tur = Deger::Sayi; return d; }
    static Deger akis(const std::string &s, size_t &k, int derin = 0) {
        if (derin > enDerin) { k = s.size(); return {}; }
        auto bosluk = [&] { while (k < s.size() && strchr(" \t\r\n", s[k])) k++; }; bosluk(); if (k >= s.size()) return {};
        auto parca = [&](const char *son) { size_t b = k; if (s[k] == '"' || s[k] == '\'') { char q = s[k++]; while (k < s.size() && s[k] != q) k += s[k] == '\\' && q == '"' ? 2 : 1; k = std::min(k + 1, s.size()); } else while (k < s.size() && !strchr(son, s[k])) k++; return s.substr(b, k - b); };
        if (s[k] == '[') { Deger d = Deger::liste(); k++; for (;;) { bosluk(); if (k >= s.size()) return d; if (s[k] == ']') { k++; return d; } if (s[k] == ',') { k++; continue; } const size_t once = k; d.l.push_back(akis(s, k, derin + 1)); if (k == once) k++; } }
        if (s[k] == '{') { Deger d = Deger::harita(); k++; for (;;) { bosluk(); if (k >= s.size()) return d; if (s[k] == '}') { k++; return d; } if (s[k] == ',') { k++; continue; } std::string a = tirnaksiz(kirp(parca(":,}"))); bosluk(); Deger v; if (k < s.size() && s[k] == ':') { k++; bosluk(); if (k < s.size() && s[k] != ',' && s[k] != '}') v = akis(s, k, derin + 1); } d.koy(a, v); } }
        return tek(parca(",]}"));
    }
    Deger deger(const std::string &ham, int g) { // anahtarın sağındaki değer ya da altındaki blok
        std::string s = kirp(ham); size_t bas = 0; while (bas < s.size() && (s[bas] == '&' || s[bas] == '!')) { bas = s.find(' ', bas); if (bas != std::string::npos) bas = s.find_first_not_of(" \t\r", bas); } s = bas >= s.size() ? "" : s.substr(bas);
        if (s.empty()) { if (i < t.size() && (t[i].g > g || (t[i].g == g && (t[i].s == "-" || t[i].s.rfind("- ", 0) == 0)))) return blok(t[i].g); return {}; }
        if (s[0] == '|' || s[0] == '>') { std::string o; int ic = -1; while (i < t.size() && t[i].g > g) { if (ic < 0) ic = t[i].g; o += std::string(std::max(0, t[i].g - ic), ' ') + t[i].s + (s[0] == '|' ? "\n" : " "); i++; } return Deger(o); }
        if (s[0] == '[' || s[0] == '{') { auto acik = [](const std::string &x) { int d = 0; for (char c : x) d += (c == '[' || c == '{') - (c == ']' || c == '}'); return d; }; int d = acik(s); while (d > 0 && i < t.size()) { d += acik(t[i].s); s += " " + t[i++].s; } size_t k = 0; return akis(s, k); }
        while (i < t.size() && t[i].g > g && ikiNokta(t[i].s) == std::string::npos && t[i].s[0] != '-') s += " " + t[i++].s; // alta taşan düz metin
        return tek(s);
    }
    Deger blok(int g) {
        Deger d; if (derinlik >= enDerin) { i = t.size(); return d; } derinlik++;
        while (i < t.size() && t[i].g == g) {
            std::string s = t[i].s;
            if (s == "-" || s.rfind("- ", 0) == 0) {
                if (d.tur == Deger::Harita) break; d.tur = Deger::Liste; size_t b = s.find_first_not_of(' ', 1);
                if (b == std::string::npos) { i++; d.l.push_back(deger("", g)); continue; }
                std::string ic = s.substr(b); if (ic[0] != '{' && ic[0] != '[' && (ikiNokta(ic) != std::string::npos || ic.rfind("- ", 0) == 0)) { t[i].g = g + int(b); t[i].s = ic; d.l.push_back(blok(g + int(b))); } else { i++; d.l.push_back(deger(ic, g)); }
            } else { if (d.tur == Deger::Liste) break; size_t k = ikiNokta(s); if (k == std::string::npos) { i++; continue; } i++; std::string a = tirnaksiz(kirp(s.substr(0, k))); d.koy(a, deger(s.substr(k + 1), g)); }
        }
        while (i < t.size() && t[i].g > g) i++; // tanınmayan girintiyi atla
        derinlik--; return d;
    }
public:
    static Deger oku(const std::string &m) {
        if (m.size() > 1 << 20) return {}; // gerçek bir project.yml birkaç KB'tır
        Yaml y; size_t b = 0; int no = 0; while (b <= m.size()) { size_t n = m.find('\n', b); if (n == std::string::npos) n = m.size(); std::string s = yorumsuz(m.substr(b, n - b)); b = n + 1; no++; size_t g = s.find_first_not_of(' '); std::string k = kirp(s); if (!k.empty() && k != "---" && k != "...") y.t.push_back({int(g), k, no}); }
        return y.t.empty() ? Deger() : y.blok(y.t[0].g);
    }
    /// Assets.xcassets içindeki Contents.json gibi dosyalar; JSON, YAML'ın akış biçimidir
    static Deger jsonOku(const std::string &m) { size_t k = 0; return akis(m, k); }
};

// ---- project.pbxproj ----
class EskiPlist {
    const std::string &m; size_t i = 0; int derinlik = 0; EskiPlist(const std::string &x) : m(x) {}
    void bosluk() { for (;;) { while (i < m.size() && strchr(" \t\r\n", m[i])) i++; if (m.compare(i, 2, "/*") == 0) { size_t s = m.find("*/", i + 2); i = s == std::string::npos ? m.size() : s + 2; } else if (m.compare(i, 2, "//") == 0) { size_t s = m.find('\n', i); i = s == std::string::npos ? m.size() : s; } else return; } }
    std::string yazi() { std::string o; if (i < m.size() && m[i] == '"') { for (i++; i < m.size() && m[i] != '"'; i++) { if (m[i] == '\\' && i + 1 < m.size()) { char c = m[++i]; o += c == 'n' ? '\n' : c == 't' ? '\t' : c; } else o += m[i]; } if (i < m.size()) i++; return o; } while (i < m.size() && !strchr(" \t\r\n;,=(){}\"", m[i])) o += m[i++]; return o; }
    Deger deger() {
        bosluk(); if (i >= m.size() || ++derinlik > 200) return {}; Deger d; size_t onceki = i;
        if (m[i] == '{') { d = Deger::harita(); i++; for (;;) { bosluk(); if (i >= m.size()) break; if (m[i] == '}') { i++; break; } if (m[i] == ';' || m[i] == '=') { i++; continue; } onceki = i; std::string a = yazi(); bosluk(); if (i < m.size() && m[i] == '=') { i++; d.h.emplace_back(a, deger()); } if (i == onceki) i++; } }
        else if (m[i] == '(') { d = Deger::liste(); i++; for (;;) { bosluk(); if (i >= m.size()) break; if (m[i] == ')') { i++; break; } if (m[i] == ',') { i++; continue; } onceki = i; d.l.push_back(deger()); if (i == onceki) i++; } }
        else d = Deger(yazi());
        derinlik--; return d;
    }
public:
    static Deger oku(const std::string &m) { EskiPlist p(m); return p.deger(); }
};
}
