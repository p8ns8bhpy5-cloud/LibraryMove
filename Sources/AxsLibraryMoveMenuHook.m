#import "AxsLibraryMoveMenuHook.h"
#import "AxsLibraryMoveRuntime.h"
#import "AxsLibraryMoveLog.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <string.h>

// 0 = configurationForMenuAtLocation:（产 configuration）
// 1 = overrideSuggestedActionsForConfiguration:（建议动作覆盖数组）
static IMP g_origImp[2] = { NULL, NULL };
static void *g_origCall[2] = { NULL, NULL };

// 从 SBIconView 的 _icon ivar 取 bundleID；类别封面 pod 取不到则返回 nil。
static NSString *axs_librarymove_bundleIDOfIconView(id self) {
    if (![axs_librarymove_className(self) hasPrefix:@"SBIconView"]) return nil;
    Ivar iv = class_getInstanceVariable(object_getClass(self), "_icon");
    id icon = iv ? object_getIvar(self, iv) : nil;
    if (!icon) return nil;
    if (!axs_librarymove_returnsObject(object_getClass(icon), @selector(applicationBundleID), YES)) return nil;
    return ((id(*)(id, SEL))objc_msgSend)(icon, @selector(applicationBundleID));
}

// #5：id(*)(id, SEL, id, CGPoint)，返回 configuration。当前为止血二分版：只放行 orig + 命中日志，
// 不读 configuration 内部 ivar、不新建配置、不访问归属表。
static id axs_librarymove_repConfig(id self, SEL _cmd, id interaction, CGPoint location) {
    id (*orig)(id, SEL, id, CGPoint) = g_origCall[0];
    id ret = orig ? orig(self, _cmd, interaction, location) : nil;
    @try {
        NSString *bid = axs_librarymove_bundleIDOfIconView(self);
        axs_librarymove_log(@"[cfg] HIT self=%@ bid=%@ ret=%@",
                            axs_librarymove_className(self), bid ?: @"<nil>",
                            axs_librarymove_className(ret));
    } @catch (NSException *e) {
        axs_librarymove_log(@"[cfg] exception: %@", e.reason);
    }
    return ret;
}

// #4：id(*)(id, SEL, id, id)，返回建议动作数组。只放行 orig + 命中日志。
static id axs_librarymove_repOverride(id self, SEL _cmd, id interaction, id configuration) {
    id (*orig)(id, SEL, id, id) = g_origCall[1];
    id origArr = orig ? orig(self, _cmd, interaction, configuration) : nil;
    @try {
        NSString *bid = axs_librarymove_bundleIDOfIconView(self);
        NSUInteger cnt = [origArr isKindOfClass:[NSArray class]] ? [(NSArray *)origArr count] : 0;
        axs_librarymove_log(@"[ovr] HIT self=%@ bid=%@ origArr=%@ count=%lu",
                            axs_librarymove_className(self), bid ?: @"<nil>",
                            axs_librarymove_className(origArr), (unsigned long)cnt);
    } @catch (NSException *e) {
        axs_librarymove_log(@"[ovr] exception: %@", e.reason);
    }
    return origArr;
}

static void axs_librarymove_installOne(Class cls, SEL sel, int index, BOOL isPoint) {
    if (!cls) { axs_librarymove_log(@"menu: class missing"); return; }
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) { axs_librarymove_log(@"menu: method missing %@", NSStringFromSelector(sel)); return; }

    unsigned argc = method_getNumberOfArguments(m);
    const char *enc = method_getTypeEncoding(m);
    BOOL sigOK = enc && enc[0] == '@' && argc == 4 && strstr(enc, "@16");
    if (isPoint) {
        sigOK = sigOK && strstr(enc, "{CGPoint");
    } else {
        sigOK = sigOK && strstr(enc, "@24");
    }
    if (!sigOK) {
        axs_librarymove_log(@"menu: signature mismatch %@ argc=%u enc=%s",
                            NSStringFromSelector(sel), argc, enc ? enc : "?");
        return;
    }

    g_origImp[index] = method_getImplementation(m);
    g_origCall[index] = (void *)g_origImp[index];
    IMP rep = index == 0 ? (IMP)axs_librarymove_repConfig : (IMP)axs_librarymove_repOverride;
    method_setImplementation(m, rep);
    axs_librarymove_log(@"menu: hooked %@", NSStringFromSelector(sel));
}

@implementation AxsLibraryMoveMenuHook

+ (void)axs_librarymove_install {
    @try {
        Class cls = NSClassFromString(@"SBIconView");
        axs_librarymove_installOne(cls, NSSelectorFromString(@"contextMenuInteraction:configurationForMenuAtLocation:"), 0, YES);
        axs_librarymove_installOne(cls, NSSelectorFromString(@"_contextMenuInteraction:overrideSuggestedActionsForConfiguration:"), 1, NO);
    } @catch (NSException *e) {
        axs_librarymove_log(@"menu install exception: %@", e.reason);
    }
}

@end
