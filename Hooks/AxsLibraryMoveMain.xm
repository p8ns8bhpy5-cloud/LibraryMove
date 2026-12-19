//  AxsLibraryMoveMain.xm
//  资源库整理：注入 SpringBoard，启动后安装长按菜单 hook。
//  纯 runtime method_setImplementation，不链 CydiaSubstrate / libellekit。
//
%config(generator=internal);

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <time.h>
#import "AxsLibraryMoveMenuHook.h"
#import "AxsLibraryMoveLog.h"

static BOOL axs_librarymove_ran = NO;

static void axs_librarymove_touchCtorMarker(void) {
    FILE *m = fopen("/var/mobile/Library/AxsLibraryMove.ctor", "w");
    if (m) {
        fprintf(m, "%ld\n", (long)time(NULL));
        fclose(m);
    }
}

// 诊断期：不截断日志（崩溃重启后旧落点会被清掉），改为追加一条带时间戳的启动分隔标记。
static void axs_librarymove_startupMarker(void) {
    FILE *f = fopen("/var/mobile/Library/AxsLibraryMove.log", "a");
    if (f) {
        fprintf(f, "\n===== startup %ld =====\n", (long)time(NULL));
        fclose(f);
    }
}

%ctor {
    @autoreleasepool {
        axs_librarymove_touchCtorMarker();
        axs_librarymove_startupMarker();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            // 半只读探测成功形态：先让 SpringBoard 类注册/绑定完成，再延后 1.5s 挂菜单 hook。
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                if (axs_librarymove_ran) return;
                axs_librarymove_ran = YES;
                @autoreleasepool {
                    @try {
                        [AxsLibraryMoveMenuHook axs_librarymove_install];
                    } @catch (NSException *e) {
                        axs_librarymove_log(@"ctor fatal: %@", e.reason);
                    }
                }
            });
        });
    }
}
