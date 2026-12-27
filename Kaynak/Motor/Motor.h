// Swift'in çağırdığı motor arayüzü. Dönen metin zipa_birak ile bırakılır.
#pragma once
#include <stdbool.h>
#ifdef __cplusplus
extern "C" {
#endif
/// Tek bir Objective-C dosyasını derleyip çalıştırılabilir iPhone programına dönüştürür. Derleyici çıktısı *gunluk içine yazılır.
bool zipa_derle(const char *kaynak, const char *klasor, const char *program, const char *sdk, char **gunluk);
/// Program ve Info.plist'ten IPA yapar.
bool zipa_paketle(const char *program, const char *infoPlist, const char *ipa);
void zipa_birak(char *metin);
#ifdef __cplusplus
}
#endif
