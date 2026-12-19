#pragma once

#import <Foundation/Foundation.h>

// 资源库归属表模型：读取 / 反查 / 改写 SBIconController → provider → map 上的归属字典。
// 字典 key = SBHLibraryCategoryIdentifier，value = NSArray<NSString>（bundleID）。
// 派生类「建议」「最近添加」不作为移动目标。
@interface AxsLibraryMoveMap : NSObject

// 归属字典（只读）；链路任一步取不到返回 nil。
+ (NSDictionary *)axs_librarymove_categoryMapDictionary;

// 某 bundleID 当前所属类别标识数组（去重，保持字典顺序）。
+ (NSArray *)axs_librarymove_categoriesForBundleID:(NSString *)bid;

// 可选目标：普通类别标识数组（已排除派生类）。
+ (NSArray *)axs_librarymove_availableCategories;

// 类别显示名；取不到返回 nil。
+ (NSString *)axs_librarymove_displayNameOfCategory:(id)cat;

// 移动：把 bid 从所有当前类别移除，加入目标类别（唯一移动）。返回是否发生改动。
+ (BOOL)axs_librarymove_moveBundleID:(NSString *)bid toCategory:(id)cat;

@end
