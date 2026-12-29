// Swift'in çağırdığı motor arayüzü. Dönen metin zipa_birak ile bırakılır.
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
/// Derlenecek uygulama. Listeler satır satır tam yoldur; kopru boş ya da NULL olabilir.
typedef struct { const char *kaynaklar, *basliklar, *modul, *kopru, *enDusuk, *swiftSurumu; } ZipaIs;
/// Dosyaları derleyip tek bir iPhone programına dönüştürür. Derleyici çıktısı *gunluk içine yazılır.
bool zipa_derle(const ZipaIs *is, const char *klasor, const char *program, const char *sdk, char **gunluk);
typedef struct {
    const char *kimlik, *takim, *profil, *sertifika, *araSertifika, *kokSertifika; // profil ve sertifikalar dosya yolu
    const uint8_t *anahtar;                                                       // 512 bayt: n + d
} ZipaImza;
/// Zip'i klasöre açar, içindeki projeyi tanır ve Zipa tarifini JSON olarak döner. Sorun varsa JSON'da "hata" alanı bulunur.
char *zipa_proje_ac(const char *zip, const char *klasor);
char *zipa_proje_oku(const char *klasor);
/// Program ve Info.plist'ten IPA yapar. dosyalar: satır satır "uygulamadaki yer<TAB>dosya yolu" (NULL olabilir). imza NULL ise IPA imzasız olur. Hata varsa metni döner (zipa_birak ile bırakılır), yoksa NULL.
char *zipa_paketle(const char *program, const char *infoPlist, const char *dosyalar, const ZipaImza *imza, const char *ipa);
/// Mac'te derlenmiş .app klasörünü IPA yapar. tarif: [{"yer","program","kimlik","ana","profil","yetkiler"}], içteki parça önce. imza NULL ise imzaya dokunmaz.
char *zipa_hazir_paketle(const char *uygulama, const char *tarif, const ZipaImza *imza, const char *ipa);
/// Zip'i klasöre açar. Hata varsa metni döner, yoksa NULL.
char *zipa_ac(const char *zip, const char *klasor);
/// App Store Connect anahtarından (32 bayt özel, 65 bayt açık) imza anahtarını türetir: 512 bayt n + d.
void zipa_anahtar_turet(const uint8_t *ozel, const uint8_t *acik, uint8_t *sonuc);
/// Sertifika isteği (CSR, DER). sonuc en az 2048 bayt olmalı; uzunluk döner.
size_t zipa_sertifika_istegi(const uint8_t *anahtar, uint8_t *sonuc);
/// Yerel kurulum sunucusunun sertifikası (DER). acik NULL ise kök sertifika üretilir. ipler: dörder bayt. sonuc en az 2048 bayt; uzunluk döner.
size_t zipa_sunucu_sertifikasi(const uint8_t *kokAnahtar, const uint8_t *acik, size_t acikBoy, const uint8_t *ipler, size_t ipSayisi, const uint8_t *seri16, int64_t baslangic, int64_t bitis, uint8_t *sonuc);
void zipa_birak(char *metin);
#ifdef __cplusplus
}
#endif
