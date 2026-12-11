#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// v5.2 通用版：适配任何 iPhone
// 关键修复：iPhone Air 的缩放模式是"bounds 不变、只降 scale"，
// 所以必须同时检查 bounds 和 scale，任一不符即介入。

static CGRect  (*orig_bounds)(UIScreen *, SEL);
static CGFloat (*orig_scale)(UIScreen *, SEL);
static BOOL g_fixActive = NO;

static CGRect hooked_bounds(UIScreen *self, SEL _cmd) {
    CGRect bounds = orig_bounds(self, _cmd);
    if (self != UIScreen.mainScreen) return bounds;

    CGSize physical = self.nativeBounds.size;
    CGFloat nativeScale = self.nativeScale;
    if (nativeScale <= 0) return bounds;

    CGSize logical = CGSizeMake(physical.width / nativeScale,
                                physical.height / nativeScale);

    BOOL boundsBad = (fabs(logical.width  - bounds.size.width)  > 0.5 ||
                      fabs(logical.height - bounds.size.height) > 0.5);
    if (boundsBad) {
        g_fixActive = YES;
        return CGRectMake(0, 0, logical.width, logical.height);
    }
    return bounds;
}

// scale 不一致也触发（这是 iPhone Air 发虚的真正原因）
static CGFloat hooked_scale(UIScreen *self, SEL _cmd) {
    if (self == UIScreen.mainScreen) {
        CGFloat ns = self.nativeScale;
        CGFloat cur = orig_scale(self, _cmd);
        if (ns > 0 && fabs(cur - ns) > 0.01) {
            g_fixActive = YES;
            return ns;
        }
        return cur;
    }
    return orig_scale(self, _cmd);
}

// 布局拉宽：只处理宽度>200pt 的宽面板，保留左右对称边距；仅修正生效时运行
static void widenLayout(UIView *view) {
    if (!view || !g_fixActive) return;
    CGFloat pw = view.bounds.size.width;
    if (pw < 250) return;
    for (UIView *sub in view.subviews) {
        CGRect f = sub.frame;
        CGFloat x = f.origin.x;
        CGFloat target = (x <= 25) ? (pw - 2 * x) : (pw - x);
        if (f.size.width > 200 && target - f.size.width > 1) {
            f.size.width = target;
            sub.frame = f;
            sub.autoresizingMask |= UIViewAutoresizingFlexibleWidth;
        }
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
