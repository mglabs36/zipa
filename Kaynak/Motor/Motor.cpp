// Zipa'nın derleme motoru: Clang ve LLD ayrı program olarak değil, uygulamanın içinde kütüphane olarak çalışır.
#include "Motor.h"
#include "Argumanlar.hpp"
#include "Paket.hpp"
#include <cstring>
#include <fcntl.h>
#include <mutex>
#include <unistd.h>
#include "clang/Basic/DiagnosticOptions.h"
#include "clang/CodeGen/CodeGenAction.h"
#include "clang/Frontend/CompilerInstance.h"
#include "clang/Frontend/CompilerInvocation.h"
#include "clang/Frontend/TextDiagnosticPrinter.h"
#include "lld/Common/Driver.h"
#include "llvm/Support/CrashRecoveryContext.h"
#include "llvm/Support/TargetSelect.h"
#include "llvm/Support/raw_ostream.h"
#include "swift/FrontendTool/FrontendTool.h"

LLD_HAS_DRIVER(macho)

static std::vector<const char *> isaretciler(const std::vector<std::string> &a) {
    std::vector<const char *> r; for (auto &s : a) r.push_back(s.c_str()); return r;
}

static bool derle(const std::vector<std::string> &ayar, llvm::raw_ostream &os) {
    auto arg = isaretciler(ayar);
    clang::DiagnosticOptions secenek;
    clang::DiagnosticsEngine ilk(new clang::DiagnosticIDs(), secenek, new clang::TextDiagnosticPrinter(os, secenek));
    auto motor = std::make_unique<clang::CompilerInstance>();
    if (!clang::CompilerInvocation::CreateFromArgs(motor->getInvocation(), arg, ilk, "clang")) return false;
    motor->createDiagnostics(new clang::TextDiagnosticPrinter(os, motor->getDiagnosticOpts()), true);
    motor->setVerboseOutputStream(os);
    clang::EmitObjAction is;
    return motor->ExecuteAction(is);
}

/// Swift derleyicisi hatalarını doğrudan stderr'e yazar; o sırada stderr bir dosyaya yönlendirilip okunur.
/// coktu: kod hatası değil, derleyicinin kendisi durdu.
static bool swiftDerle(const std::vector<std::string> &ayar, const std::string &gunlukYolu, llvm::raw_ostream &os, bool &coktu) {
    int eski = dup(2), f = open(gunlukYolu.c_str(), O_CREAT | O_TRUNC | O_WRONLY, 0600);
    if (f >= 0) { dup2(f, 2); close(f); }
    int kod = 1; llvm::CrashRecoveryContext c;
    bool saglam = c.RunSafely([&] { kod = swift::performFrontend(isaretciler(ayar), "swift-frontend", reinterpret_cast<void *>(&isaretciler)); });
    llvm::errs().flush(); fflush(stderr);
    if (eski >= 0) { dup2(eski, 2); close(eski); }
    std::vector<uint8_t> v; zipa::dosyaOku(gunlukYolu, v); os << llvm::StringRef(reinterpret_cast<const char *>(v.data()), v.size());
    coktu = !saglam;
    return saglam && kod == 0;
}

extern "C" bool zipa_derle(const ZipaIs *is, const char *klasor, const char *program, const char *sdk, char **gunluk) {
    static std::mutex kilit; std::lock_guard<std::mutex> g(kilit);
    static bool bozuk = false;
    static std::once_flag bir;
    std::call_once(bir, [] {
        LLVMInitializeAArch64TargetInfo(); LLVMInitializeAArch64Target(); LLVMInitializeAArch64TargetMC();
        LLVMInitializeAArch64AsmPrinter(); LLVMInitializeAArch64AsmParser();
        llvm::CrashRecoveryContext::Enable();
    });
    std::string yazi; bool tamam = false;
    {
        llvm::raw_string_ostream os(yazi);
        if (bozuk) os << "Motor önceki denemede çöktü. Zipa'yı kapatıp yeniden aç.\n";
        else {
            const std::string d = klasor, sd = sdk; zipa::Is z{zipa::satirlar(is->kaynaklar), zipa::satirlar(is->basliklar), is->modul, is->kopru ? is->kopru : "", is->enDusuk, is->swiftSurumu, false};
            std::vector<std::string> nesneler, sw, digerleri; for (auto &k : z.kaynaklar) (zipa::biter(k, ".swift") ? sw : digerleri).push_back(k);
            const bool swift = !sw.empty(); if (swift) digerleri.push_back(sd + "/kopru.m");
            if (sw.size() == 1) { std::vector<uint8_t> v; zipa::dosyaOku(sw[0], v); z.kutuphane = !zipa::biter(sw[0], "/main.swift") && llvm::StringRef(reinterpret_cast<const char *>(v.data()), v.size()).contains("@main"); }
            // Derleyiciler derin özyineleme kullanır; iOS'un küçük iş parçacığı yığını yetmediği için 64 MB verilir.
            llvm::CrashRecoveryContext c1;
            if (!c1.RunSafelyOnThread([&] {
                    tamam = true;
                    if (swift) {
                        nesneler.push_back(d + "/swift.o"); bool coktu = false;
                        for (bool iyi : {true, false}) { // iyileştirme adımlarından biri çökerse iyileştirmesiz yeniden denenir
                            z.iyilestir = iyi; tamam = swiftDerle(zipa::swiftAyarlari(z, sw, nesneler[0], sd, sd + "/swift", d + "/onbellek"), d + "/swift.log", os, coktu);
                            if (!coktu) break; os << (iyi ? "İyileştirme sırasında sorun çıktı, iyileştirmesiz yeniden denendi.\n" : "Swift derleyicisi beklenmedik şekilde durdu.\n");
                        }
                    }
                    // İlk hatada durmak yerine bütün dosyaların hataları birlikte gösterilir.
                    for (size_t i = 0; i < digerleri.size(); i++) { nesneler.push_back(d + "/n" + std::to_string(i) + ".o"); tamam &= derle(zipa::derlemeAyarlari(z, digerleri[i], nesneler.back(), sd), os); }
                }, 64u << 20)) {
                bozuk = true; tamam = false; os << "Derleyici beklenmedik şekilde durdu.\n";
            }
            if (tamam) {
                tamam = false;
                llvm::CrashRecoveryContext c2;
                bool saglam = c2.RunSafelyOnThread([&] {
                    auto ayar = zipa::baglamaAyarlari(z, nesneler, program, sdk, swift); ayar.insert(ayar.begin(), "ld64.lld");
                    auto r = lld::lldMain(isaretciler(ayar), os, os, {{lld::Darwin, &lld::macho::link}});
                    tamam = r.retCode == 0; bozuk = !r.canRunAgain;
                }, 16u << 20);
                if (!saglam) { bozuk = true; tamam = false; os << "Bağlayıcı beklenmedik şekilde durdu.\n"; }
            }
        }
    }
    if (gunluk) *gunluk = strdup(yazi.c_str());
    return tamam;
}

extern "C" void zipa_birak(char *metin) { free(metin); }
