// Zipa'nın kendi küçük UIKit/Foundation bildirimleri. Apple SDK'sından kopya değildir;
// yalnızca ilk denemelerin ihtiyaç duyduğu sınıf ve yöntemleri tanımlar.
#pragma once
typedef signed char zp_int8;
typedef _Bool BOOL;
#define YES ((BOOL)1)
#define NO ((BOOL)0)
#define nil ((id)0)
#define NULL ((void *)0)
typedef long NSInteger;
typedef unsigned long NSUInteger;
typedef double CGFloat;
typedef double NSTimeInterval;
typedef struct { CGFloat x, y; } CGPoint;
typedef struct { CGFloat width, height; } CGSize;
typedef struct { CGPoint origin; CGSize size; } CGRect;
typedef struct _NSZone NSZone;
static inline CGRect CGRectMake(CGFloat x, CGFloat y, CGFloat w, CGFloat h) { CGRect r = {{x, y}, {w, h}}; return r; }

#pragma clang assume_nonnull begin
@protocol NSObject
@end
// isa alanı şart: derleyici NSObject'in boyunu sabit sayar, alan yazılmazsa alt sınıfların ilk değişkeni isa'nın üstüne biner.
__attribute__((objc_root_class)) @interface NSObject <NSObject> { Class isa; }
+ (instancetype)alloc;
+ (instancetype)new;
+ (Class)class;
- (instancetype)init;
- (Class)class;
- (BOOL)isKindOfClass:(Class)c;
@end

@interface NSString : NSObject
@property (readonly) NSUInteger length;
+ (instancetype)stringWithFormat:(NSString *)bicim, ...;
- (BOOL)isEqualToString:(NSString *)diger;
@end
@interface NSConstantString : NSString
@end
@interface NSNumber : NSObject
+ (NSNumber *)numberWithInt:(int)v;
+ (NSNumber *)numberWithLong:(long)v;
+ (NSNumber *)numberWithDouble:(double)v;
+ (NSNumber *)numberWithBool:(BOOL)v;
@end
@interface NSArray : NSObject
@property (readonly) NSUInteger count;
+ (instancetype)arrayWithObjects:(const id _Nonnull [_Nonnull])o count:(NSUInteger)n;
- (id)objectAtIndexedSubscript:(NSUInteger)i;
@end
@interface NSDictionary : NSObject
+ (instancetype)dictionaryWithObjects:(const id _Nonnull [_Nonnull])o forKeys:(const id _Nonnull [_Nonnull])k count:(NSUInteger)n;
- (id)objectForKeyedSubscript:(id)k;
@end
extern void NSLog(NSString *bicim, ...);
extern NSString *NSStringFromClass(Class c);

@class UIWindow, UIView, UIViewController, UIApplication, UIColor;

@interface UIColor : NSObject
+ (UIColor *)colorWithRed:(CGFloat)r green:(CGFloat)g blue:(CGFloat)b alpha:(CGFloat)a;
+ (UIColor *)whiteColor;
+ (UIColor *)blackColor;
+ (UIColor *)systemBlueColor;
+ (UIColor *)systemIndigoColor;
+ (UIColor *)systemBackgroundColor;
+ (UIColor *)labelColor;
@end
@interface UIFont : NSObject
+ (UIFont *)systemFontOfSize:(CGFloat)b;
+ (UIFont *)boldSystemFontOfSize:(CGFloat)b;
@end
@interface UIScreen : NSObject
+ (UIScreen *)mainScreen;
@property (readonly) CGRect bounds;
@end

@interface UIResponder : NSObject
@end
typedef NSUInteger UIViewAutoresizing;
enum { UIViewAutoresizingFlexibleLeftMargin = 1, UIViewAutoresizingFlexibleWidth = 2, UIViewAutoresizingFlexibleRightMargin = 4,
       UIViewAutoresizingFlexibleTopMargin = 8, UIViewAutoresizingFlexibleHeight = 16, UIViewAutoresizingFlexibleBottomMargin = 32 };
@interface UIView : UIResponder
- (instancetype)initWithFrame:(CGRect)f;
@property (nonatomic) CGRect frame;
@property (nonatomic) CGRect bounds;
@property (nonatomic) CGPoint center;
@property (nonatomic, copy) UIColor *backgroundColor;
@property (nonatomic) CGFloat alpha;
@property (nonatomic, getter=isHidden) BOOL hidden;
@property (nonatomic) UIViewAutoresizing autoresizingMask;
- (void)addSubview:(UIView *)v;
- (void)removeFromSuperview;
+ (void)animateWithDuration:(NSTimeInterval)s animations:(void (^)(void))a;
@end
@interface UIWindow : UIView
@property (nonatomic, strong) UIViewController *rootViewController;
- (void)makeKeyAndVisible;
@end
typedef NSInteger NSTextAlignment;
enum { NSTextAlignmentLeft = 0, NSTextAlignmentCenter = 1, NSTextAlignmentRight = 2 };
@interface UILabel : UIView
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic, strong) UIColor *textColor;
@property (nonatomic) NSTextAlignment textAlignment;
@property (nonatomic) NSInteger numberOfLines;
@end
typedef NSUInteger UIControlEvents;
enum { UIControlEventTouchUpInside = 1 << 6 };
typedef NSUInteger UIControlState;
enum { UIControlStateNormal = 0 };
@interface UIControl : UIView
- (void)addTarget:(id)h action:(SEL)a forControlEvents:(UIControlEvents)e;
@end
typedef NSInteger UIButtonType;
enum { UIButtonTypeCustom = 0, UIButtonTypeSystem = 1 };
@interface UIButton : UIControl
+ (instancetype)buttonWithType:(UIButtonType)t;
- (void)setTitle:(NSString *)y forState:(UIControlState)d;
@property (nonatomic, readonly, strong) UILabel *titleLabel;
@end
@interface UIViewController : UIResponder
@property (nonatomic, strong) UIView *view;
- (void)viewDidLoad;
@end
@protocol UIApplicationDelegate <NSObject>
@optional
- (BOOL)application:(UIApplication *)u didFinishLaunchingWithOptions:(NSDictionary *_Nullable)s;
@end
@interface UIApplication : UIResponder
+ (UIApplication *)sharedApplication;
@end
extern int UIApplicationMain(int argc, char *_Nullable argv[_Nullable], NSString *_Nullable ana, NSString *temsilci);
#pragma clang assume_nonnull end
