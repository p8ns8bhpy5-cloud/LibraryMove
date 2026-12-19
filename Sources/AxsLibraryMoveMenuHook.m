#import "AxsLibraryMoveMenuHook.h"
#import "AxsLibraryMoveMap.h"
#import "AxsLibraryMoveRuntime.h"
#import "AxsLibraryMoveLog.h"
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <string.h>

static IMP g_origImp = NULL;
static void *g_origCall = NULL;
static BOOL g_installed = NO;

// 从 SBIconView 的 _icon ivar 取 bundleID；类别封面 pod 取不到则返回 nil。
static NSString *axs_librarymove_bundleIDOfIconView(id self) {
    if (![axs_librarymove_className(self) hasPrefix:@"SBIconView"]) return nil;
    Ivar iv = class_getInstanceVariable(object_getClass(self), "_icon");
    id icon = iv ? object_getIvar(self, iv) : nil;
    if (!icon) return nil;
    if (!axs_librarymove_returnsObject(object_getClass(icon), @selector(applicationBundleID), YES)) return nil;
    return ((id(*)(id, SEL))objc_msgSend)(icon, @selector(applicationBundleID));
}

// 构造「移动到…」子菜单：每个普通分类一个 UIAction。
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
                // 归属改写后的 UI 刷新入口待真机第二轮校准，此处先只落数据。
            } @catch (NSException *e) {
                axs_librarymove_log(@"action exception: %@", e.reason);
            }
        }];
        [children addObject:act];
    }
    return [UIMenu menuWithTitle:@"移动到…" children:children];
}

// 签名：id(*)(id, SEL, id, id)，argc=4，返回建议动作数组。
static id axs_librarymove_repOverride(id self, SEL _cmd, id interaction, id configuration) {
    id (*orig)(id, SEL, id, id) = g_origCall;
    id origArr = orig ? orig(self, _cmd, interaction, configuration) : nil;
    @try {
        NSString *bid = axs_librarymove_bundleIDOfIconView(self);
        if (!bid.length) return origArr;

        UIMenu *moveMenu = axs_librarymove_buildMoveMenu(bid);
        if (!moveMenu) return origArr;

        NSMutableArray<UIMenuElement *> *out = [NSMutableArray array];
        if ([origArr isKindOfClass:[NSArray class]]) [out addObjectsFromArray:origArr];
        [out addObject:moveMenu];
        return out;
    } @catch (NSException *e) {
        axs_librarymove_log(@"menu hook exception: %@", e.reason);
        return origArr;
    }
}

@implementation AxsLibraryMoveMenuHook

+ (void)axs_librarymove_install {
    if (g_installed) return;
    @try {
        Class cls = NSClassFromString(@"SBIconView");
        SEL sel = NSSelectorFromString(@"_contextMenuInteraction:overrideSuggestedActionsForConfiguration:");
        if (!cls) { axs_librarymove_log(@"menu: SBIconView missing"); return; }
        Method m = class_getInstanceMethod(cls, sel);
        if (!m) { axs_librarymove_log(@"menu: method missing"); return; }

        unsigned argc = method_getNumberOfArguments(m);
        const char *enc = method_getTypeEncoding(m);
        BOOL sigOK = enc && enc[0] == '@' && argc == 4 &&
                      strstr(enc, "@16") && strstr(enc, "@24");
        if (!sigOK) {
            axs_librarymove_log(@"menu: signature mismatch argc=%u enc=%s", argc, enc ? enc : "?");
            return;
        }

        g_origImp = method_getImplementation(m);
        g_origCall = (void *)g_origImp;
        method_setImplementation(m, (IMP)axs_librarymove_repOverride);
        g_installed = YES;
        axs_librarymove_log(@"menu: hooked _contextMenuInteraction:overrideSuggestedActionsForConfiguration:");
    } @catch (NSException *e) {
        axs_librarymove_log(@"menu install exception: %@", e.reason);
    }
}

@end
