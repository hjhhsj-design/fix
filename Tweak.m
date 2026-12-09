#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// 只适配 iPhone Air（逻辑分辨率 440x956，@3x）

static CGRect  (*orig_bounds)(UIScreen *, SEL);
static CGFloat (*orig_scale)(UIScreen *, SEL);

static CGRect hooked_bounds(UIScreen *self, SEL _cmd) {
    if (self == UIScreen.mainScreen) return CGRectMake(0, 0, 440, 956);
    return orig_bounds(self, _cmd);
}

static CGFloat hooked_scale(UIScreen *self, SEL _cmd) {
    if (self == UIScreen.mainScreen) return 3.0;
    return orig_scale(self, _cmd);
}

__attribute__((constructor))
static void init_fix(void) {
    Class cls = [UIScreen class];
    Method m = class_getInstanceMethod(cls, @selector(bounds));
    orig_bounds = (void *)method_getImplementation(m);
    method_setImplementation(m, (IMP)hooked_bounds);

    m = class_getInstanceMethod(cls, @selector(scale));
    orig_scale = (void *)method_getImplementation(m);
    method_setImplementation(m, (IMP)hooked_scale);
}
