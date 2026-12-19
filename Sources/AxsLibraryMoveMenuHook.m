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

// 把「移动到…」子菜单挂到 configuration 的 actionProvider 上。
static void axs_librarymove_attachMenu(id configuration, NSString *bid) {
    if (!configuration || !bid.length) return;
    NSArray *cats = [AxsLibraryMoveMap axs_librarymove_availableCategories];
    if (!cats.count) {
        axs_librarymove_log(@"attach: no available categories");
        return;
    }

    NSMutableArray<UIMenuElement *> *children = [NSMutableArray array];
    for (id cat in cats) {
        NSString *title = [AxsLibraryMoveMap axs_librarymove_displayNameOfCategory:cat] ?: @"?";
        // 捕获 bid 与目标类别；handler 在主线程执行。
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

    UIMenu *moveMenu = [[UIMenu alloc] initWithTitle:@"移动到…"
                                                image:nil
                                          identifier:nil
                                             options:UIMenuOptionsDisplayInline
                                            children:children];

    UIContextMenuActionProvider original = [configuration actionProvider];
    UIContextMenuActionProvider wrapped = ^NSArray<UIMenuElement *> * _Nullable(NSArray<UIMenuElement *> *suggested) {
        NSMutableArray<UIMenuElement *> *out = [NSMutableArray array];
        NSArray *origItems = original ? original(suggested) : suggested;
        if ([origItems isKindOfClass:[NSArray class]]) [out addObjectsFromArray:origItems];
        [out addObject:moveMenu];
        return out;
    };
    [configuration setActionProvider:wrapped];
}

// 签名：id(*)(id, SEL, id, CGPoint)，argc=4。
static id axs_librarymove_repConfig(id self, SEL _cmd, id interaction, CGPoint location) {
    id (*orig)(id, SEL, id, CGPoint) = g_origCall;
    id configuration = orig ? orig(self, _cmd, interaction, location) : nil;
    @try {
        NSString *clsName = axs_librarymove_className(self);
        if (![clsName hasPrefix:@"SBIconView"]) return configuration;

        Ivar iv = class_getInstanceVariable(object_getClass(self), "_icon");
        id icon = iv ? object_getIvar(self, iv) : nil;
        if (!icon) return configuration;

        NSString *bid = nil;
        if (axs_librarymove_returnsObject(object_getClass(icon), @selector(applicationBundleID), YES)) {
            bid = ((id(*)(id, SEL))objc_msgSend)(icon, @selector(applicationBundleID));
        }
        if (!bid.length) return configuration;

        axs_librarymove_attachMenu(configuration, bid);
    } @catch (NSException *e) {
        axs_librarymove_log(@"menu hook exception: %@", e.reason);
    }
    return configuration;
}

@implementation AxsLibraryMoveMenuHook

+ (void)axs_librarymove_install {
    if (g_installed) return;
    @try {
        Class cls = NSClassFromString(@"SBIconView");
        SEL sel = NSSelectorFromString(@"contextMenuInteraction:configurationForMenuAtLocation:");
        if (!cls) { axs_librarymove_log(@"menu: SBIconView missing"); return; }
        Method m = class_getInstanceMethod(cls, sel);
        if (!m) { axs_librarymove_log(@"menu: method missing"); return; }

        unsigned argc = method_getNumberOfArguments(m);
        const char *enc = method_getTypeEncoding(m);
        BOOL sigOK = enc && enc[0] == '@' && argc == 4 &&
                      strstr(enc, "@16") && strstr(enc, "{CGPoint");
        if (!sigOK) {
            axs_librarymove_log(@"menu: signature mismatch argc=%u enc=%s", argc, enc ? enc : "?");
            return;
        }

        g_origImp = method_getImplementation(m);
        g_origCall = (void *)g_origImp;
        method_setImplementation(m, (IMP)axs_librarymove_repConfig);
        g_installed = YES;
        axs_librarymove_log(@"menu: hooked contextMenuInteraction:configurationForMenuAtLocation:");
    } @catch (NSException *e) {
        axs_librarymove_log(@"menu install exception: %@", e.reason);
    }
}

@end
