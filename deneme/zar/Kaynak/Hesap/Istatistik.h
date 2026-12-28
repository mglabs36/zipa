#import <ZipaUI.h>
/// Atılan zarların kaydını tutar (Objective-C).
@interface Istatistik : NSObject
@property (nonatomic, readonly) NSInteger adet;
@property (nonatomic, readonly) NSInteger enYuksek;
- (void)ekle:(NSInteger)toplam;
@end
