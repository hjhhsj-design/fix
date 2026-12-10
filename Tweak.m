#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// 适配 iPhone Air（440x956 @3x）
// v3：分辨率修正 + 通用拉宽所有"写死宽度的宽面板"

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

// 递归拉宽：宽度>200pt 的宽面板，比父视图窄就拉满（保留左边距）
static void widenLayout(UIView *view) {
    if (!view) return;
    CGFloat pw = view.bounds.size.width;
    if (pw < 250) return;  // 父视图不够宽就不往下处理，避免误伤小控件
    for (UIView *sub in view.subviews) {
        CGRect f = sub.frame;
        CGFloat target = pw - f.origin.x;
        if (f.size.width > 200 && target - f.size.width > 1) {
            f.size.width = target;
            sub.frame = f;
        }
        sub.autoresizingMask |= UIViewAutoresizingFlexibleWidth;
        widenLayout(sub);
    }
}

static void (*orig_vdl)(UIViewController *, SEL);
static void hooked_viewDidLayoutSubviews(UIViewController *self, SEL _cmd) {
    orig_vdl(self, _cmd);
    widenLayout(self.view);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        widenLayout(self.view);
    });
}

static void (*orig_vda)(UIViewController *, SEL, BOOL);
static void hooked_viewDidAppear(UIViewController *self, SEL _cmd, BOOL animated) {
    orig_vda(self, _cmd, animated);
    widenLayout(self.view);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        widenLayout(self.view);
    });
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

    Class vc = [UIViewController class];
    m = class_getInstanceMethod(vc, @selector(viewDidLayoutSubviews));
    orig_vdl = (void *)method_getImplementation(m);
    method_setImplementation(m, (IMP)hooked_viewDidLayoutSubviews);

    m = class_getInstanceMethod(vc, @selector(viewDidAppear:));
    orig_vda = (void *)method_getImplementation(m);
    method_setImplementation(m, (IMP)hooked_viewDidAppear);
}
