#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// 适配 iPhone Air（逻辑分辨率 440x956，@3x）
// v2：修复分辨率 + 自动拉满写死宽度的列表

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

// —— 布局修正：递归把"写死宽度"的列表/滚动视图拉满父视图 ——
static void widenScrollViews(UIView *view) {
    if (!view) return;
    for (UIView *sub in view.subviews) {
        if ([sub isKindOfClass:[UIScrollView class]]) {
            CGRect f = sub.frame;
            CGFloat pw = view.bounds.size.width;
            if (pw > 0 && fabs(f.size.width - pw) > 1.0) {
                f.size.width = pw;
                f.origin.x = 0;
                sub.frame = f;
            }
            sub.autoresizingMask |= UIViewAutoresizingFlexibleWidth;
        }
        widenScrollViews(sub);
    }
}

static void (*orig_vdl)(UIViewController *, SEL);

static void hooked_viewDidLayoutSubviews(UIViewController *self, SEL _cmd) {
    orig_vdl(self, _cmd);
    widenScrollViews(self.view);
    // 老 App 布局常在一帧后才稳定，延迟再补一刀
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        widenScrollViews(self.view);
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
}
