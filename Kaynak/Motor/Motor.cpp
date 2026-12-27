// Zipa'nın derleme motoru: Clang ve LLD ayrı program olarak değil, uygulamanın içinde kütüphane olarak çalışır.
#include "Motor.h"
#include "Argumanlar.hpp"
#include "Paket.hpp"
#include <cstring>
#include <mutex>
#include "clang/Basic/DiagnosticOptions.h"
#include "clang/CodeGen/CodeGenAction.h"
#include "clang/Frontend/CompilerInstance.h"
#include "clang/Frontend/CompilerInvocation.h"
#include "clang/Frontend/TextDiagnosticPrinter.h"
#include "lld/Common/Driver.h"
#include "llvm/Support/CrashRecoveryContext.h"
#include "llvm/Support/TargetSelect.h"
#include "llvm/Support/raw_ostream.h"

LLD_HAS_DRIVER(macho)

static std::vector<const char *> isaretciler(const std::vector<std::string> &a) {
    std::vector<const char *> r; for (auto &s : a) r.push_back(s.c_str()); return r;
}

static bool derle(const std::vector<std::string> &ayar, llvm::raw_ostream &os) {
    auto arg = isaretciler(ayar);
    llvm::IntrusiveRefCntPtr<clang::DiagnosticOptions> secenek(new clang::DiagnosticOptions());
    clang::DiagnosticsEngine ilk(new clang::DiagnosticIDs(), secenek, new clang::TextDiagnosticPrinter(os, secenek.get()));
    auto motor = std::make_unique<clang::CompilerInstance>();
    if (!clang::CompilerInvocation::CreateFromArgs(motor->getInvocation(), arg, ilk, "clang")) return false;
    motor->createDiagnostics(new clang::TextDiagnosticPrinter(os, &motor->getDiagnosticOpts()), true);
    motor->setVerboseOutputStream(os);
    clang::EmitObjAction is;
    return motor->ExecuteAction(is);
}

extern "C" bool zipa_derle(const char *kaynak, const char *klasor, const char *program, const char *sdk, char **gunluk) {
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
            std::string nesne = std::string(klasor) + "/kod.o";
            // Clang derin özyineleme kullanır; iOS'un küçük iş parçacığı yığını yetmediği için 16 MB verilir.
            llvm::CrashRecoveryContext c1;
            if (!c1.RunSafelyOnThread([&] { tamam = derle(zipa::derlemeAyarlari(kaynak, nesne, sdk), os); }, 16u << 20)) {
                bozuk = true; tamam = false; os << "Derleyici beklenmedik şekilde durdu.\n";
            }
            if (tamam) {
                tamam = false;
                llvm::CrashRecoveryContext c2;
                bool saglam = c2.RunSafelyOnThread([&] {
                    auto ayar = zipa::baglamaAyarlari({nesne}, program, sdk); ayar.insert(ayar.begin(), "ld64.lld");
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

extern "C" bool zipa_paketle(const char *program, const char *infoPlist, const char *ipa) {
    const std::string k = "Payload/Uygulama.app/";
    return zipa::zipYaz(ipa, {{k + "Info.plist", infoPlist, false}, {k + "Uygulama", program, true}});
}

extern "C" void zipa_birak(char *metin) { free(metin); }
