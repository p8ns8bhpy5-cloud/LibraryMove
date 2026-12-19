#pragma once

#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

// 安全的私有运行时只读工具：ivar 直读、对象 getter 调用前做返回类型编码校验。
// 整型 / BOOL / 浮点 / 结构体返回一律不发对象解引用，避免野指针（EXC_BAD_ACCESS @try 抓不住）。

// 读已知类型 ivar；不存在返回 nil。
id axs_librarymove_ivar(id inst, const char *name);

// 校验方法返回类型首字符是否为 '@'（对象）。
BOOL axs_librarymove_returnsObject(Class cls, SEL sel, BOOL instanceMethod);

// 无参 / 一参 id 的对象 getter（调用前做返回类型校验）。
id axs_librarymove_callObject0(id inst, SEL sel);
id axs_librarymove_callObject1(id inst, SEL sel, id arg);

// 读取类别标识对象的整型 predictionCategoryID；取不到返回 -1。
long long axs_librarymove_categoryID(id ident);

NSString *axs_librarymove_className(id obj);
NSString *axs_librarymove_desc(id obj);
