# Zipa

Kodu iPhone'un içinde derleyip IPA'ya çeviren uygulama. MGLabs by Mahsun.

**Şu an:** tek dosyalık Objective-C uygulamasını telefonda derler; imzasız (SideStore) ya da Ad Hoc imzalı IPA verir. Kendini uygulama içinden günceller.

Sıradaki: Swift · zip içe aktarma ve Xcode projesi dönüştürme (Storyboard ve Core Data dahil) · kod editörü.

- `Kaynak/Motor`: derleme motoru (uygulamaya gömülü Clang ve LLD)
- `Kaynak/Motor/Imza.hpp`: Apple'ın codesign çıktısıyla aynı düzeni üreten iOS imzası
- `Kaynak/Uygulama`: ekranlar
- `MiniSDK`: elle yazılmış küçük UIKit bildirimleri. Apple SDK'sı içermez.
- `deneme/dene.sh`: motorun ayarlarını bilgisayarda dener
