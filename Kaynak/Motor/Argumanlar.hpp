// Derleyici ve bağlayıcıya verilen ayarlar. Bilgisayardaki deneme ile telefondaki motor aynı listeyi kullanır.
#pragma once
#include <string>
#include <vector>

namespace zipa {
constexpr const char *kEnDusukIOS = "16.0";
constexpr const char *kSdkSurumu = "18.0";

/// Derlenecek uygulama: tek deneme dosyası da, zip'ten gelen çok dosyalı proje de aynı yoldan geçer.
struct Is { std::vector<std::string> kaynaklar, basliklar; std::string modul = "Uygulama", kopru, enDusuk = kEnDusukIOS, swiftSurumu = "5"; bool kutuphane = false, iyilestir = true; };
inline bool biter(const std::string &s, const std::string &u) { return s.size() > u.size() && s.compare(s.size() - u.size(), u.size(), u) == 0; }

/// Bir Objective-C, C ya da C++ dosyası için clang -cc1 ayarları
inline std::vector<std::string> derlemeAyarlari(const Is &is, const std::string &kaynak, const std::string &nesne, const std::string &sdk) {
    const bool mm = biter(kaynak, ".mm"), objc = mm || biter(kaynak, ".m"), cpp = mm || !(objc || biter(kaynak, ".c"));
    std::vector<std::string> a = {"-triple", "arm64-apple-ios" + is.enDusuk, std::string("-target-sdk-version=") + kSdkSurumu,
            "-emit-obj", "-mrelocation-model", "pic", "-pic-level", "2", "-mframe-pointer=non-leaf",
            "-target-cpu", "apple-a11", "-target-abi", "darwinpcs", "-O1", "-stack-protector", "1",
            "-nostdsysteminc", "-nobuiltininc", "-I", sdk + "/include",
            "-fblocks", "-fexceptions", "-fencode-extended-block-signature",
            "-fregister-global-dtors-with-atexit", "-ferror-limit", "20"};
    if (objc) for (auto &x : {std::string("-fobjc-arc"), std::string("-fobjc-exceptions"), "-fobjc-runtime=ios-" + is.enDusuk, std::string("-fobjc-weak")}) a.push_back(x);
    if (cpp) for (const char *x : {"-std=gnu++17", "-fcxx-exceptions"}) a.push_back(x);
    for (auto &b : is.basliklar) { a.push_back("-I"); a.push_back(b); }
    for (auto &x : {std::string("-o"), nesne, std::string("-x"), std::string(mm ? "objective-c++" : objc ? "objective-c" : cpp ? "c++" : "c"), kaynak}) a.push_back(x);
    return a;
}

/// Swift dosyalarının tümü tek seferde, tek nesne dosyasına derlenir. swift: Swift temel kütüphanesinin klasörü.
inline std::vector<std::string> swiftAyarlari(const Is &is, const std::vector<std::string> &kaynaklar, const std::string &nesne, const std::string &sdk, const std::string &swift, const std::string &onbellek) {
    std::vector<std::string> a = {"-c"}; a.insert(a.end(), kaynaklar.begin(), kaynaklar.end());
    for (auto &x : std::vector<std::string>{"-target", "arm64-apple-ios" + is.enDusuk, "-target-sdk-version", kSdkSurumu,
            "-sdk", sdk, "-resource-dir", swift, "-module-cache-path", onbellek, "-module-name", is.modul, "-swift-version", is.swiftSurumu, is.iyilestir ? "-O" : "-Onone",
            "-import-objc-header", is.kopru.empty() ? sdk + "/include/ZipaSwift.h" : is.kopru, "-Xcc", "-I" + sdk + "/include", "-Xcc", "-fobjc-arc",
            "-disable-implicit-concurrency-module-import", "-disable-implicit-string-processing-module-import",
            "-disable-objc-attr-requires-foundation-module", "-disable-all-autolinking", "-disable-autolinking-runtime-compatibility",
            "-disable-autolinking-runtime-compatibility-concurrency", "-disable-autolinking-runtime-compatibility-dynamic-replacements",
            "-no-color-diagnostics", "-diagnostic-style", "llvm"}) a.push_back(x);
    for (auto &b : is.basliklar) { a.push_back("-Xcc"); a.push_back("-I" + b); }
    // Swift ile yazılmış iyileştirme adımları motorda yok; ölü blokları temizleyen adım da onlara bağlı olduğu için kapalı.
    // code-sinking ölü bloklarla karşılaşınca çöküyor, bu yüzden kapatılır.
    // İyileştirmesiz yol ise ayrı bir kütüphanedeki (SwiftOnoneSupport) hazır kopyaları aramasın.
    a.push_back("-Xllvm"); a.push_back(is.iyilestir ? "-sil-disable-pass=code-sinking" : "-sil-disable-pass=use-prespecialized");
    if (is.kutuphane) a.push_back("-parse-as-library");
    a.push_back("-o"); a.push_back(nesne); return a;
}

inline std::vector<std::string> baglamaAyarlari(const Is &is, const std::vector<std::string> &nesneler, const std::string &cikti, const std::string &sdk, bool swift = false) {
    std::vector<std::string> a = {"-arch", "arm64", "-platform_version", "ios", is.enDusuk, kSdkSurumu,
                                  "-adhoc_codesign", "-dead_strip", "-ObjC", "-o", cikti};
    a.insert(a.end(), nesneler.begin(), nesneler.end());
    for (const char *k : {"UIKit", "Foundation", "CoreFoundation", "libobjc", "libSystem"}) a.push_back(sdk + "/lib/" + k + ".tbd");
    if (swift) a.push_back(sdk + "/swift/libswiftCore.tbd");
    return a;
}
}
