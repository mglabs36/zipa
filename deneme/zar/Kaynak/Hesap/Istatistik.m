#import "Istatistik.h"

@implementation Istatistik
- (void)ekle:(NSInteger)toplam {
    _adet++;
    if (toplam > _enYuksek) _enYuksek = toplam;
}
@end
