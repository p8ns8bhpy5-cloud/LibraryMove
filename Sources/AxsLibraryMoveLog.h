#pragma once

#import <Foundation/Foundation.h>

// 资源库整理插件落盘日志：每次启动截断重写，后续追加。
FOUNDATION_EXPORT void axs_librarymove_resetLog(void);
FOUNDATION_EXPORT void axs_librarymove_log(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
FOUNDATION_EXPORT void axs_librarymove_logSeparator(NSString *title);
