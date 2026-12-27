# Zipa

Kodu iPhone'un içinde derleyip IPA'ya çeviren uygulama. MGLabs by Mahsun.

**0.1:** tek dosyalık Objective-C uygulamasını telefonda derler, imzasız IPA verir (SideStore ile kurulur).

Sıradaki: IPA imzalama · Swift · zip içe aktarma ve Xcode projesi dönüştürme (Storyboard ve Core Data dahil) · kod editörü.

- `Kaynak/Motor`: derleme motoru (uygulamaya gömülü Clang ve LLD)
- `Kaynak/Uygulama`: ekranlar
- `MiniSDK`: elle yazılmış küçük UIKit bildirimleri. Apple SDK'sı içermez.
- `deneme/dene.sh`: motorun ayarlarını bilgisayarda dener
