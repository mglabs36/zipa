#import <ZipaSwift.h>
@interface NSString (Zipa)
+ (instancetype)stringWithUTF8String:(const char *)s;
@end

@implementation ZipaEkran { UILabel *_yazi; void (^_eylem)(void); }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemIndigoColor;
    CGRect b = self.view.bounds;
    _yazi = [[UILabel alloc] initWithFrame:CGRectMake(20, b.size.height / 2 - 90, b.size.width - 40, 80)];
    _yazi.numberOfLines = 2;
    _yazi.textColor = UIColor.whiteColor;
    _yazi.textAlignment = NSTextAlignmentCenter;
    _yazi.font = [UIFont boldSystemFontOfSize:26];
    [self.view addSubview:_yazi];
    [self hazirla];
}
- (void)hazirla {}
- (void)yaziGoster:(const char *)metin { _yazi.text = [NSString stringWithUTF8String:metin]; }
- (void)dugme:(const char *)ad eylem:(void (^)(void))eylem {
    _eylem = eylem;
    CGRect b = self.view.bounds;
    UIButton *d = [UIButton buttonWithType:UIButtonTypeSystem];
    d.frame = CGRectMake(b.size.width / 2 - 90, b.size.height / 2 + 10, 180, 54);
    d.backgroundColor = UIColor.whiteColor;
    [d setTitle:[NSString stringWithUTF8String:ad] forState:UIControlStateNormal];
    [d addTarget:self action:@selector(basildi) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:d];
}
- (void)basildi { if (_eylem) _eylem(); }
@end

static ZipaEkran *(^gUret)(void);
@interface ZipaTemsilci : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end
@implementation ZipaTemsilci
- (BOOL)application:(UIApplication *)u didFinishLaunchingWithOptions:(NSDictionary *)s {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = gUret();
    [self.window makeKeyAndVisible];
    return YES;
}
@end
void ZipaBaslat(ZipaEkran *(^uret)(void)) {
    gUret = uret;
    char *bos[] = {0};
    @autoreleasepool { UIApplicationMain(0, bos, nil, NSStringFromClass([ZipaTemsilci class])); }
}
