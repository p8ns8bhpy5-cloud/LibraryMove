#import "AxsLibraryMoveMap.h"
#import "AxsLibraryMoveRuntime.h"
#import "AxsLibraryMoveLog.h"

// 取 SBIconController 单例。
static id axs_librarymove_iconController(void) {
    Class cls = NSClassFromString(@"SBIconController");
    if (!cls || !axs_librarymove_returnsObject(cls, @selector(sharedInstance), NO)) return nil;
    return ((id(*)(id, SEL))objc_msgSend)(cls, @selector(sharedInstance));
}

// provider → map → 归属字典。
static id axs_librarymove_provider(id controller) { return axs_librarymove_ivar(controller, "_categoryMapProvider"); }
static id axs_librarymove_map(id provider) {
    if (!provider) return nil;
    id map = axs_librarymove_callObject0(provider, @selector(libraryCategoryMap));
    if (!map) map = axs_librarymove_ivar(provider, "_libraryCategoryMap");
    return map;
}
static id axs_librarymove_dict(id map) {
    if (!map) return nil;
    return axs_librarymove_ivar(map, "_sortedApplicationIdentifiersByCategoryIdentifier");
}

// 派生类：建议(ID 3)、最近添加(ID 4)；名字兜底。
static BOOL axs_librarymove_isDerivedCategory(id cat) {
    long long cid = axs_librarymove_categoryID(cat);
    if (cid == 3 || cid == 4) return YES;
    NSString *name = axs_librarymove_desc(axs_librarymove_callObject0(cat, @selector(localizedDisplayName)));
    return [name isEqualToString:@"建议"] || [name isEqualToString:@"最近添加"];
}

// 类别标识相等：先比指针，再比整型 ID，再 isEqual。
static BOOL axs_librarymove_sameCategory(id a, id b) {
    if (!a || !b) return NO;
    if (a == b) return YES;
    long long ia = axs_librarymove_categoryID(a), ib = axs_librarymove_categoryID(b);
    if (ia >= 0 && ib >= 0 && ia == ib) return YES;
    @try { return [a isEqual:b]; } @catch (NSException *e) { return NO; }
}

@implementation AxsLibraryMoveMap

+ (NSDictionary *)axs_librarymove_categoryMapDictionary {
    @try {
        id ctrl = axs_librarymove_iconController();
        if (!ctrl) { axs_librarymove_log(@"map: controller nil"); return nil; }
        id provider = axs_librarymove_provider(ctrl);
        id map = axs_librarymove_map(provider);
        id dict = axs_librarymove_dict(map);
        if (![dict isKindOfClass:[NSDictionary class]]) {
            axs_librarymove_log(@"map: dict not NSDictionary: %@", axs_librarymove_className(dict));
            return nil;
        }
        return (NSDictionary *)dict;
    } @catch (NSException *e) {
        axs_librarymove_log(@"map: dict read exception: %@", e.reason);
        return nil;
    }
}

+ (NSArray *)axs_librarymove_categoriesForBundleID:(NSString *)bid {
    NSMutableArray *out = [NSMutableArray array];
    if (!bid) return out;
    NSDictionary *dict = [self axs_librarymove_categoryMapDictionary];
    if (!dict) return out;
    @try {
        for (id key in dict) {
            id arr = dict[key];
            if ([arr isKindOfClass:[NSArray class]] && [arr containsObject:bid]) {
                if (![out containsObject:key]) [out addObject:key];
            }
        }
    } @catch (NSException *e) {
        axs_librarymove_log(@"map: categoriesFor exception: %@", e.reason);
    }
    return out;
}

+ (NSArray *)axs_librarymove_availableCategories {
    NSMutableArray *out = [NSMutableArray array];
    NSDictionary *dict = [self axs_librarymove_categoryMapDictionary];
    if (!dict) return out;
    @try {
        for (id key in dict) {
            if (!axs_librarymove_isDerivedCategory(key) && ![out containsObject:key]) [out addObject:key];
        }
    } @catch (NSException *e) {
        axs_librarymove_log(@"map: available exception: %@", e.reason);
    }
    return out;
}

+ (NSString *)axs_librarymove_displayNameOfCategory:(id)cat {
    if (!cat) return nil;
    @try {
        id name = axs_librarymove_callObject0(cat, @selector(localizedDisplayName));
        return [name isKindOfClass:[NSString class]] ? name : nil;
    } @catch (NSException *e) { return nil; }
}

+ (BOOL)axs_librarymove_moveBundleID:(NSString *)bid toCategory:(id)cat {
    if (!bid || !cat) return NO;
    NSDictionary *dictRaw = [self axs_librarymove_categoryMapDictionary];
    if (!dictRaw) return NO;

    @try {
        NSMutableDictionary *dict = (NSMutableDictionary *)dictRaw;

        // 定位目标类别在字典里的 key。
        id targetKey = nil;
        for (id key in dict) {
            if (axs_librarymove_sameCategory(key, cat)) { targetKey = key; break; }
        }
        if (!targetKey) {
            axs_librarymove_log(@"move: target category not found in dict: %@", axs_librarymove_desc(cat));
            return NO;
        }

        BOOL changed = NO;
        // 从所有源类别移除 bid（目标类别跳过）。
        for (id key in [dict allKeys]) {
            if (axs_librarymove_sameCategory(key, targetKey)) continue;
            id arr = dict[key];
            if (![arr isKindOfClass:[NSArray class]] || ![arr containsObject:bid]) continue;
            NSMutableArray *marr = [NSMutableArray arrayWithArray:arr];
            [marr removeObject:bid];
            dict[key] = marr.count ? marr : @[];
            changed = YES;
        }

        // 加入目标类别（已存在则不重复）。
        id tarrRaw = dict[targetKey];
        NSMutableArray *tarr = [NSMutableArray arrayWithArray:
            [tarrRaw isKindOfClass:[NSArray class]] ? tarrRaw : @[]];
        if (![tarr containsObject:bid]) { [tarr addObject:bid]; changed = YES; }
        dict[targetKey] = tarr;

        axs_librarymove_log(@"move: %@ -> %@ (changed=%@)", bid,
                            [self axs_librarymove_displayNameOfCategory:targetKey], changed ? @"YES" : @"NO");
        return changed;
    } @catch (NSException *e) {
        axs_librarymove_log(@"move: exception: %@", e.reason);
        return NO;
    }
}

@end
