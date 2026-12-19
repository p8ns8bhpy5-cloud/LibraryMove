#pragma once

#import <Foundation/Foundation.h>

// 长按菜单 hook：在资源库单个 App 的系统菜单追加「移动到…」子菜单。
// 仅介入 SBIconView（单 App）；类别封面 pod（SBHLibraryCategoryPodIconView）原样放行。
@interface AxsLibraryMoveMenuHook : NSObject
+ (void)axs_librarymove_install;
@end
