// Derleyici ve bağlayıcıya verilen ayarlar. Bilgisayardaki deneme ile telefondaki motor aynı listeyi kullanır.
#pragma once
#include <string>
#include <vector>

namespace zipa {
constexpr const char *kEnDusukIOS = "16.0";
constexpr const char *kSdkSurumu = "18.0";

inline std::vector<std::string> derlemeAyarlari(const std::string &kaynak, const std::string &nesne, const std::string &sdk) {
    return {"-triple", std::string("arm64-apple-ios") + kEnDusukIOS, std::string("-target-sdk-version=") + kSdkSurumu,
            "-emit-obj", "-mrelocation-model", "pic", "-pic-level", "2", "-mframe-pointer=non-leaf",
            "-target-cpu", "apple-a11", "-target-abi", "darwinpcs", "-O1", "-stack-protector", "1",
            "-nostdsysteminc", "-nobuiltininc", "-I", sdk + "/include",
            "-fblocks", "-fobjc-arc", "-fobjc-exceptions", "-fexceptions",
            std::string("-fobjc-runtime=ios-") + kEnDusukIOS, "-fobjc-weak", "-fencode-extended-block-signature",
            "-fregister-global-dtors-with-atexit", "-ferror-limit", "20",
            "-o", nesne, "-x", "objective-c", kaynak};
}

inline std::vector<std::string> baglamaAyarlari(const std::vector<std::string> &nesneler, const std::string &cikti, const std::string &sdk) {
    std::vector<std::string> a = {"-arch", "arm64", "-platform_version", "ios", kEnDusukIOS, kSdkSurumu,
                                  "-adhoc_codesign", "-dead_strip", "-ObjC", "-o", cikti};
    a.insert(a.end(), nesneler.begin(), nesneler.end());
    for (const char *k : {"UIKit", "Foundation", "CoreFoundation", "libobjc", "libSystem"}) a.push_back(sdk + "/lib/" + k + ".tbd");
    return a;
}
}
