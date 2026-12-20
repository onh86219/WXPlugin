#import "WXContacts.h"
#import "WXRuntime.h"
#import <objc/runtime.h>

@implementation WXContacts
+ (id)allContactUserNamesRaw {
    id mgr = [WXRuntime serviceNamed:@"CContactMgr"];
    return [WXRuntime invokeObject:mgr selectorName:@"getAllContactUserNameFromCache" arguments:@[]];
}
+ (id)contactForUserName:(NSString *)userName {
    if (userName.length == 0) return nil;
    id mgr = [WXRuntime serviceNamed:@"CContactMgr"];
    return [WXRuntime invokeObject:mgr selectorName:@"getContactByNameFromCache:" arguments:@[userName]];
}

/// Never treats an arbitrary getter return as an object. Verify a zero-argument
/// object-return signature first, invoke through NSInvocation, then validate NSString.
+ (NSString *)safeStringFromObject:(id)object selectorName:(NSString *)selectorName {
    if (!object || !selectorName.length) return nil;
    SEL selector = NSSelectorFromString(selectorName);
    if (![object respondsToSelector:selector]) return nil;
    NSMethodSignature *signature = [object methodSignatureForSelector:selector];
    if (!signature || signature.numberOfArguments != 2) return nil;
    const char *type = signature.methodReturnType;
    while (*type == 'r' || *type == 'n' || *type == 'N' || *type == 'o' || *type == 'O' || *type == 'R' || *type == 'V') type++;
    if (*type != '@') return nil;
    @try {
        NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
        invocation.target = object;
        invocation.selector = selector;
        [invocation invoke];
        __unsafe_unretained id value = nil;
        [invocation getReturnValue:&value];
        if (![value isKindOfClass:NSString.class]) return nil;
        NSString *trimmed = [(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        return trimmed.length ? trimmed : nil;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

+ (NSDictionary<NSString *,NSString *> *)contactDisplayInfoForUserName:(NSString *)userName {
    if (![userName isKindOfClass:NSString.class] || userName.length == 0) return @{};
    id contact = [self contactForUserName:userName];
    if (!contact) return @{};
    NSMutableDictionary<NSString *, NSString *> *info = [NSMutableDictionary dictionary];
    // These are candidate public-style accessors; missing, non-object, or non-string
    // results are ignored. Runtime verification on the target WeChat build is still required.
    NSArray<NSString *> *fields = @[@"userName", @"nickname", @"remark", @"alias"];
    for (NSString *field in fields) {
        NSString *value = [self safeStringFromObject:contact selectorName:field];
        if (value.length) info[field] = value;
    }
    return info.copy;
}
+ (id)allLabelsRaw {
    id mgr = [WXRuntime serviceNamed:@"ContactTagMgr"];
    return [WXRuntime invokeObject:mgr selectorName:@"getAllLabelsFromLocal" arguments:@[]];
}
+ (NSString *)labelReadCapabilityDiagnostic {
    id mgr = [WXRuntime serviceNamed:@"ContactTagMgr"];
    if (!mgr) return @"标签服务 ContactTagMgr 当前不可用；不能据此判断微信没有标签。";
    SEL selector = NSSelectorFromString(@"getAllLabelsFromLocal");
    if (![mgr respondsToSelector:selector]) return @"标签服务已取得，但未发现 getAllLabelsFromLocal；当前不能读取本地标签。";
    NSMethodSignature *signature = [mgr methodSignatureForSelector:selector];
    if (!signature || signature.numberOfArguments != 2) return @"标签读取方法存在，但参数签名与预期不符；已停止调用。";
    const char *type = signature.methodReturnType;
    while (*type == 'r' || *type == 'n' || *type == 'N' || *type == 'o' || *type == 'O' || *type == 'R' || *type == 'V') type++;
    if (*type != '@') return @"标签读取方法返回值不是 Objective-C 对象；通用读取桥接不适用。";
    return @"标签服务、读取方法及对象返回签名均存在。若返回 nil，可能是微信标签缓存尚未初始化；这不等于标签为空。";
}
+ (void)appendRuntimeSignaturesForObject:(id)object label:(NSString *)label selectors:(NSArray<NSString *> *)names toLines:(NSMutableArray<NSString *> *)lines {
    if (!object) {
        [lines addObject:[NSString stringWithFormat:@"%@：服务不可用；未检查 selector。", label]];
        return;
    }
    [lines addObject:[NSString stringWithFormat:@"%@运行时类：%@", label, NSStringFromClass([object class])]];
    for (NSString *name in names) {
        SEL selector = NSSelectorFromString(name);
        if (![object respondsToSelector:selector]) {
            [lines addObject:[NSString stringWithFormat:@"%@.%@：未发现", label, name]];
            continue;
        }
        NSMethodSignature *sig = [object methodSignatureForSelector:selector];
        if (!sig) {
            [lines addObject:[NSString stringWithFormat:@"%@.%@：存在，但无法取得方法签名", label, name]];
            continue;
        }
        NSMutableArray<NSString *> *args = [NSMutableArray array];
        for (NSUInteger i = 2; i < sig.numberOfArguments; i++) {
            const char *type = [sig getArgumentTypeAtIndex:i];
            [args addObject:type ? [NSString stringWithUTF8String:type] : @"?"];
        }
        const char *ret = sig.methodReturnType;
        NSString *returnType = ret ? [NSString stringWithUTF8String:ret] : @"?";
        [lines addObject:[NSString stringWithFormat:@"%@.%@：参数数=%lu；参数编码=[%@]；返回编码=%@", label, name, (unsigned long)(sig.numberOfArguments - 2), [args componentsJoinedByString:@", "], returnType]];
    }
}

+ (NSArray<NSString *> *)tagRuntimeDiagnostics {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    id tagMgr = [WXRuntime serviceNamed:@"ContactTagMgr"];
    id contactMgr = [WXRuntime serviceNamed:@"CContactMgr"];
    [self appendRuntimeSignaturesForObject:tagMgr label:@"ContactTagMgr" selectors:@[
        @"getAllLabelsFromLocal", @"getAllLabelsFromServer",
        @"getLabelsForContact:", @"getContactsForLabel:", @"setLabelsToContact:"
    ] toLines:lines];
    // The username-to-tag-ID lookup and relation DB methods belong to CContactMgr,
    // not ContactTagMgr. Keep them read-only here: signatures do not establish
    // the concrete argument container or side effects.
    [self appendRuntimeSignaturesForObject:contactMgr label:@"CContactMgr" selectors:@[
        @"getArrContactTagIDWithUserName:",
        @"batchInsertContactTagRelationWithUserName:arrContactTagID:",
        @"updateContactTagRelationToDBWithUserName:nsLabelIDList:",
        @"updateContactTagRelationToDBWithUserName:arrContactTagID:"
    ] toLines:lines];
    return lines.copy;
}

+ (NSArray<NSString *> *)contactRuntimeDiagnostics {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    id mgr = [WXRuntime serviceNamed:@"CContactMgr"];
    if (!mgr) return @[@"CContactMgr：服务不可用；未调用联系人读取接口。"];
    [lines addObject:[NSString stringWithFormat:@"联系人服务运行时类：%@", NSStringFromClass([mgr class])]];

    NSArray<NSString *> *selectors = @[@"getAllContactUserNameFromCache", @"getContactByNameFromCache:"];
    for (NSString *name in selectors) {
        SEL sel = NSSelectorFromString(name);
        if (![mgr respondsToSelector:sel]) {
            [lines addObject:[NSString stringWithFormat:@"%@：未发现", name]];
            continue;
        }
        NSMethodSignature *sig = [mgr methodSignatureForSelector:sel];
        if (!sig) {
            [lines addObject:[NSString stringWithFormat:@"%@：存在，但无法取得签名", name]];
            continue;
        }
        NSMutableArray<NSString *> *args = [NSMutableArray array];
        for (NSUInteger i = 2; i < sig.numberOfArguments; i++) {
            const char *type = [sig getArgumentTypeAtIndex:i];
            [args addObject:type ? [NSString stringWithUTF8String:type] : @"?"];
        }
        const char *ret = sig.methodReturnType;
        [lines addObject:[NSString stringWithFormat:@"%@：参数=[%@]；返回=%s", name, [args componentsJoinedByString:@", "], ret ?: "?"]];
    }

    id raw = [self allContactUserNamesRaw];
    if (!raw || raw == NSNull.null) {
        [lines addObject:@"联系人缓存返回 nil；不能判断为通讯录为空。"];
        return lines.copy;
    }
    [lines addObject:[NSString stringWithFormat:@"缓存返回对象：%@", NSStringFromClass([raw class])]];
    id sampleName = nil;
    if ([raw isKindOfClass:NSArray.class] || [raw isKindOfClass:NSOrderedSet.class] || [raw isKindOfClass:NSSet.class]) {
        NSArray *items = [raw isKindOfClass:NSArray.class] ? raw : ([raw isKindOfClass:NSOrderedSet.class] ? [raw array] : [raw allObjects]);
        [lines addObject:[NSString stringWithFormat:@"缓存元素数量：%lu", (unsigned long)items.count]];
        for (id item in items) {
            if ([item isKindOfClass:NSString.class] && [item length]) { sampleName = item; break; }
            NSString *candidate = [self safeStringFromObject:item selectorName:@"userName"];
            if (candidate.length) { sampleName = candidate; break; }
        }
        for (NSUInteger i = 0; i < MIN((NSUInteger)3, items.count); i++) {
            id item = items[i];
            [lines addObject:[NSString stringWithFormat:@"样本元素[%lu]类型：%@", (unsigned long)i, item ? NSStringFromClass([item class]) : @"nil"]];
        }
    } else if ([raw isKindOfClass:NSDictionary.class]) {
        [lines addObject:[NSString stringWithFormat:@"缓存字典键值数量：%lu；当前不猜测键语义。", (unsigned long)[(NSDictionary *)raw count]]];
    } else {
        [lines addObject:@"缓存不是已识别的 Foundation 容器；保留原对象，不做强制转换。"];
    }

    if ([sampleName isKindOfClass:NSString.class]) {
        id contact = [self contactForUserName:sampleName];
        if (!contact) {
            [lines addObject:@"样本用户名可取得，但 getContactByNameFromCache: 返回 nil。"];
        } else {
            Class cls = [contact class];
            [lines addObject:[NSString stringWithFormat:@"样本联系人对象类型：%@", NSStringFromClass(cls)]];
            unsigned int count = 0;
            Method *methods = class_copyMethodList(cls, &count);
            NSMutableArray<NSString *> *matches = [NSMutableArray array];
            for (unsigned int i = 0; i < count; i++) {
                SEL sel = method_getName(methods[i]);
                NSString *name = NSStringFromSelector(sel);
                NSString *lower = name.lowercaseString;
                if ([lower containsString:@"username"] || [lower containsString:@"nickname"] ||
                    [lower containsString:@"remark"] || [lower containsString:@"alias"] ||
                    [lower containsString:@"displayname"]) {
                    NSMethodSignature *sig = [contact methodSignatureForSelector:sel];
                    if (sig) [matches addObject:[NSString stringWithFormat:@"%@ (args=%lu, return=%s)", name, (unsigned long)(sig.numberOfArguments - 2), sig.methodReturnType ?: "?"]];
                }
            }
            free(methods);
            [lines addObject:matches.count ? [NSString stringWithFormat:@"联系人相关 getter（仅列出，不调用）：%@", [matches componentsJoinedByString:@"；"]] : @"样本联系人类中未发现名称明显对应用户名/昵称/备注/别名的实例方法。"];
        }
    } else {
        [lines addObject:@"没有可用于查询样本联系人的字符串用户名；跳过对象检查。"];
    }
    return lines.copy;
}

+ (id)labelsForContact:(NSString *)userName {
    // Fail closed: static metadata proves only an object argument. It does not
    // prove this selector expects a username string rather than a CContact.
    // Keep the API surface for compatibility, but do not invoke it until the
    // concrete parameter contract is verified in a live WeChat 8.0.81 process.
    (void)userName;
    return nil;
}
+ (id)contactsForLabel:(id)label {
    // Fail closed: getContactsForLabel: accepts an object, but the expected
    // label representation is unknown. Passing an arbitrary raw label object
    // could trigger invalid assumptions inside WeChat.
    (void)label;
    return nil;
}
@end
