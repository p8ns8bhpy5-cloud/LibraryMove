#import "AxsLibraryMoveMenuHook.h"
#import "AxsLibraryMoveMap.h"
#import "AxsLibraryMoveRuntime.h"
#import "AxsLibraryMoveLog.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <string.h>
#include <stdarg.h>

// 0 = configurationForMenuAtLocation:（产 configuration）
// 1 = overrideSuggestedActionsForConfiguration:（建议动作覆盖数组）
static IMP g_origImp[2] = { NULL, NULL };
static void *g_origCall[2] = { NULL, NULL };

// 同步落盘诊断（不走异步队列，崩溃前最后一段能留下落点）。
static void axs_librarymove_syncLog(NSString *format, ...) {
    if (!format) return;
    va_list ap;
    va_start(ap, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:ap];
    va_end(ap);
    FILE *f = fopen("/var/mobile/Library/AxsLibraryMove.log", "a");
    if (f) {
        fprintf(f, "%s\n", [msg UTF8String]);
        fclose(f);
    }
}

// 从 SBIconView 的 _icon ivar 取 bundleID；类别封面 pod 取不到则返回 nil。
static NSString *axs_librarymove_bundleIDOfIconView(id self) {
    if (![axs_librarymove_className(self) hasPrefix:@"SBIconView"]) return nil;
    Ivar iv = class_getInstanceVariable(object_getClass(self), "_icon");
    id icon = iv ? object_getIvar(self, iv) : nil;
    if (!icon) return nil;
    if (!axs_librarymove_returnsObject(object_getClass(icon), @selector(applicationBundleID), YES)) return nil;
    return ((id(*)(id, SEL))objc_msgSend)(icon, @selector(applicationBundleID));
}

// #5：id(*)(id, SEL, id, CGPoint)，返回 configuration。
// 基线已确认 orig 调用 / bid 读取 / 归属表枚举安全；在此之上构造「移动到…」类别子菜单。
// 分步同步落盘定位崩溃点；handler 内仅做内存改写 + 日志，暂不做 UI 刷新与持久化。
static id axs_librarymove_repConfig(id self, SEL _cmd, id interaction, CGPoint location) {
    axs_librarymove_syncLog(@"[cfg] replacement entered self=%@", axs_librarymove_className(self));
    id (*orig)(id, SEL, id, CGPoint) = g_origCall[0];
    id origCfg = orig ? orig(self, _cmd, interaction, location) : nil;
    @try {
        NSString *bid = axs_librarymove_bundleIDOfIconView(self);
        if (!bid.length) {
            axs_librarymove_syncLog(@"[cfg] skip: no bundleID");
            return origCfg;
        }
        axs_librarymove_syncLog(@"[cfg] bid=%@", bid);

        NSArray *cats = [AxsLibraryMoveMap axs_librarymove_availableCategories];
        axs_librarymove_syncLog(@"[cfg] availableCategories.count=%lu", (unsigned long)cats.count);
        if (!cats.count) return origCfg;

        NSMutableArray<UIAction *> *actions = [NSMutableArray array];
        NSString *bidCopy = [bid copy];
        for (id cat in cats) {
            NSString *title = [AxsLibraryMoveMap axs_librarymove_displayNameOfCategory:cat];
            if (!title.length) title = @"Untitled";
            id catKey = cat;
            UIAction *action = [UIAction actionWithTitle:title image:nil identifier:nil
                handler:^(UIAction *_Nonnull action) {
                @try {
                    axs_librarymove_syncLog(@"[move] tap bid=%@ cat=%@", bidCopy, axs_librarymove_desc(catKey));
                    [AxsLibraryMoveMap axs_librarymove_moveBundleID:bidCopy toCategory:catKey];
                } @catch (NSException *e) {
                    axs_librarymove_syncLog(@"[move] exception: %@", e.reason);
                }
            }];
            [actions addObject:action];
        }
        UIMenu *moveMenu = [UIMenu menuWithTitle:@"Move to" children:actions];
        axs_librarymove_syncLog(@"[cfg] actions built count=%lu", (unsigned long)actions.count);

        UIContextMenuConfiguration *newCfg =
            [UIContextMenuConfiguration configurationWithIdentifier:nil
                                                    previewProvider:nil
                                                     actionProvider:^UIMenu * _Nullable(NSArray<UIMenuElement *> *suggested) {
            axs_librarymove_syncLog(@"[cfg] provider invoked suggested.count=%lu",
                                    (unsigned long)[suggested count]);
            return moveMenu;
        }];
        axs_librarymove_syncLog(@"[cfg] after newCfg ret=%@", axs_librarymove_className(newCfg));
        return newCfg ?: origCfg;
    } @catch (NSException *e) {
        axs_librarymove_syncLog(@"[cfg] exception: %@", e.reason);
        return origCfg;
    }
}

// #4：id(*)(id, SEL, id, id)，返回建议动作数组。仅放行 orig + 分段日志。
static id axs_librarymove_repOverride(id self, SEL _cmd, id interaction, id configuration) {
    id (*orig)(id, SEL, id, id) = g_origCall[1];
    id origArr = orig ? orig(self, _cmd, interaction, configuration) : nil;
    @try {
        NSString *bid = axs_librarymove_bundleIDOfIconView(self);
        NSUInteger cnt = [origArr isKindOfClass:[NSArray class]] ? [(NSArray *)origArr count] : 0;
        axs_librarymove_syncLog(@"[ovr] enter self=%@ bid=%@ origArr=%@ count=%lu",
                                axs_librarymove_className(self), bid ?: @"<nil>",
                                axs_librarymove_className(origArr), (unsigned long)cnt);
    } @catch (NSException *e) {
        axs_librarymove_syncLog(@"[ovr] exception: %@", e.reason);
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
