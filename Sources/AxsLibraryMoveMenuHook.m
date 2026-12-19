#import "AxsLibraryMoveMenuHook.h"
#import "AxsLibraryMoveMap.h"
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

// 构造「移动到…」子菜单：每个普通分类一个 UIAction。归属表读取失败则返回 nil（不挂菜单）。
static UIMenu *axs_librarymove_buildMoveMenu(NSString *bid) {
    NSArray *cats = [AxsLibraryMoveMap axs_librarymove_availableCategories];
    if (!cats.count) {
        axs_librarymove_log(@"menu: no available categories");
        return nil;
    }
    NSMutableArray<UIMenuElement *> *children = [NSMutableArray array];
    for (id cat in cats) {
        NSString *title = [AxsLibraryMoveMap axs_librarymove_displayNameOfCategory:cat] ?: @"?";
        UIAction *act = [UIAction actionWithTitle:title
                                           image:nil
                                      identifier:nil
                                         handler:^(UIAction *_Nonnull action) {
            @try {
                BOOL ok = [AxsLibraryMoveMap axs_librarymove_moveBundleID:bid toCategory:cat];
                axs_librarymove_log(@"action: %@ -> %@ ok=%@", bid, title, ok ? @"YES" : @"NO");
            } @catch (NSException *e) {
                axs_librarymove_log(@"action exception: %@", e.reason);
            }
        }];
        [children addObject:act];
    }
    return [UIMenu menuWithTitle:@"移动到…" children:children];
}

// #5：id(*)(id, SEL, id, CGPoint)，返回 configuration。
// 放行 orig 取原配置；仅对带 bundleID 的 SBIconView，新建配置，actionProvider 合并系统 suggestedActions 与移动子菜单。
// 不遍历 configuration 私有 ivar；block 内联作构造器参数，由 ARC 管理堆拷贝。
static id axs_librarymove_repConfig(id self, SEL _cmd, id interaction, CGPoint location) {
    id (*orig)(id, SEL, id, CGPoint) = g_origCall[0];
    id origCfg = orig ? orig(self, _cmd, interaction, location) : nil;
    @try {
        NSString *bid = axs_librarymove_bundleIDOfIconView(self);
        if (!bid.length) return origCfg;

        UIMenu *moveMenu = axs_librarymove_buildMoveMenu(bid);
        if (!moveMenu) return origCfg;

        UIContextMenuConfiguration *newCfg =
            [UIContextMenuConfiguration configurationWithIdentifier:nil
                                                    previewProvider:nil
                                                     actionProvider:^UIMenu * _Nullable(NSArray<UIMenuElement *> *suggested) {
            NSMutableArray<UIMenuElement *> *children = [NSMutableArray array];
            if ([suggested isKindOfClass:[NSArray class]]) [children addObjectsFromArray:suggested];
            [children addObject:moveMenu];
            return [UIMenu menuWithTitle:@"" children:children];
        }];
        return newCfg ?: origCfg;
    } @catch (NSException *e) {
        axs_librarymove_log(@"[cfg] exception: %@", e.reason);
        return origCfg;
    }
}

// #4：id(*)(id, SEL, id, id)，返回建议动作数组。仅放行 orig + 命中日志。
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
