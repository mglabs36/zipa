// Swift denemesinin gördüğü küçük arayüz. Apple SDK'sı olmadan Swift'ten ekran açmaya yeter.
#pragma once
#import <ZipaUI.h>
#pragma clang assume_nonnull begin
@interface ZipaEkran : UIViewController
/// Ekran açılırken bir kez çağrılır; Swift sınıfı bunu ezer.
- (void)hazirla;
- (void)yaziGoster:(const char *)metin;
- (void)dugme:(const char *)ad eylem:(void (^)(void))eylem;
@end
extern void ZipaBaslat(ZipaEkran *(^uret)(void));
#pragma clang assume_nonnull end
