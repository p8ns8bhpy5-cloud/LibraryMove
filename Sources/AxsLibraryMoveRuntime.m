#import "AxsLibraryMoveRuntime.h"

id axs_librarymove_ivar(id inst, const char *name) {
    if (!inst) return nil;
    Ivar v = class_getInstanceVariable(object_getClass(inst), name);
    if (!v) return nil;
    return object_getIvar(inst, v);
}

BOOL axs_librarymove_returnsObject(Class cls, SEL sel, BOOL instanceMethod) {
    if (!cls || !sel) return NO;
    Method m = instanceMethod ? class_getInstanceMethod(cls, sel) : class_getClassMethod(cls, sel);
    if (!m) return NO;
    const char *enc = method_getTypeEncoding(m);
    return enc && enc[0] == '@';
}

id axs_librarymove_callObject0(id inst, SEL sel) {
    if (!inst || !axs_librarymove_returnsObject(object_getClass(inst), sel, YES)) return nil;
    return ((id(*)(id, SEL))objc_msgSend)(inst, sel);
}

id axs_librarymove_callObject1(id inst, SEL sel, id arg) {
    if (!inst || !axs_librarymove_returnsObject(object_getClass(inst), sel, YES)) return nil;
    return ((id(*)(id, SEL, id))objc_msgSend)(inst, sel, arg);
}

long long axs_librarymove_categoryID(id ident) {
    if (!ident) return -1;
    SEL sel = @selector(predictionCategoryID);
    Method m = class_getInstanceMethod(object_getClass(ident), sel);
    if (!m) return -1;
    const char *enc = method_getTypeEncoding(m);
    // 整型返回：编码首字符为 'q'/'Q'/'l'/'L'/'i'/'I'。
    if (!enc || !(enc[0] == 'q' || enc[0] == 'Q' || enc[0] == 'l' || enc[0] == 'L' ||
                  enc[0] == 'i' || enc[0] == 'I')) {
        return -1;
    }
    return ((long long(*)(id, SEL))objc_msgSend)(ident, sel);
}

NSString *axs_librarymove_className(id obj) {
    if (!obj) return @"<nil>";
    return NSStringFromClass(object_getClass(obj));
}

NSString *axs_librarymove_desc(id obj) {
    if (!obj) return @"<nil>";
    @try { return [NSString stringWithFormat:@"%@", obj]; }
    @catch (NSException *e) { return [NSString stringWithFormat:@"<desc-exception %@>", e.name]; }
}
