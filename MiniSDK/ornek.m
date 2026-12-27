#import <ZipaUI.h>

@interface Ekran : UIViewController
@property (nonatomic, strong) UILabel *yazi;
@property (nonatomic) int sayac;
@end

@implementation Ekran
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemIndigoColor;
    CGRect b = self.view.bounds;

    self.yazi = [[UILabel alloc] initWithFrame:CGRectMake(20, b.size.height / 2 - 90, b.size.width - 40, 80)];
    self.yazi.text = @"Merhaba! Beni iPhone derledi.";
    self.yazi.numberOfLines = 2;
    self.yazi.textColor = UIColor.whiteColor;
    self.yazi.textAlignment = NSTextAlignmentCenter;
    self.yazi.font = [UIFont boldSystemFontOfSize:26];
    [self.view addSubview:self.yazi];

    UIButton *d = [UIButton buttonWithType:UIButtonTypeSystem];
    d.frame = CGRectMake(b.size.width / 2 - 90, b.size.height / 2 + 10, 180, 54);
    d.backgroundColor = UIColor.whiteColor;
    [d setTitle:@"Dokun" forState:UIControlStateNormal];
    [d addTarget:self action:@selector(dokun) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:d];
}
- (void)dokun {
    self.sayac++;
    self.yazi.text = [NSString stringWithFormat:@"%d kez dokundun", self.sayac];
}
@end

@interface Temsilci : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation Temsilci
- (BOOL)application:(UIApplication *)u didFinishLaunchingWithOptions:(NSDictionary *)s {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController = [Ekran new];
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([Temsilci class]));
    }
}
