#import "WXContacts.h"
#import "WXRuntime.h"
#import <objc/runtime.h>
#include <string.h>
#include <stdlib.h>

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
    // Verified against the user's WeChat 8.0.81 CContact/CBaseContact runtime.
    // These are zero-argument Objective-C getters, not direct ivar reads. Keep
    // signature/type checks in safeStringFromObject and never invoke setters.
    NSString *user = [self safeStringFromObject:contact selectorName:@"userName"];
    if (user.length) info[@"userName"] = user;

    // CBaseContact nickname and remark accessors exposed by this WeChat build.
    NSString *nickname = [self safeStringFromObject:contact selectorName:@"m_nsNickName"];
    if (!nickname.length) nickname = [self safeStringFromObject:contact selectorName:@"getContactDisplayName"];
    if (nickname.length) info[@"nickname"] = nickname;

    NSString *remark = [self safeStringFromObject:contact selectorName:@"m_nsRemark"];
    if (remark.length) info[@"remark"] = remark;

    NSString *alias = [self safeStringFromObject:contact selectorName:@"m_nsAliasName"];
    if (alias.length) info[@"alias"] = alias;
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

+ (void)appendContactObjectStructure:(id)contact toLines:(NSMutableArray<NSString *> *)lines {
    if (!contact) return;
    Class cls = object_getClass(contact);
    NSUInteger propertyTotal = 0, ivarTotal = 0, methodTotal = 0;
    NSMutableSet<NSString *> *invoked = [NSMutableSet set];
    NSArray<NSString *> *exactGetters = @[
        @"userName", @"nickname", @"remark", @"alias", @"displayName",
        @"getUserName", @"getNickName", @"getNickname", @"getRemark",
        @"getAlias", @"getDisplayName", @"getContactDisplayName",
        @"getContactNickName", @"getContactRemark", @"getContactAlias",
        @"m_nsNickName", @"m_nsRemark", @"m_nsUsrName"
    ];

    [lines addObject:[NSString stringWithFormat:@"样本联系人运行时类：%@", NSStringFromClass([contact class])]];
    for (Class current = cls; current && current != NSObject.class; current = class_getSuperclass(current)) {
        NSString *className = NSStringFromClass(current) ?: @"<unknown>";
        [lines addObject:[NSString stringWithFormat:@"结构层：%@", className]];

        unsigned int propertyCount = 0;
        objc_property_t *properties = class_copyPropertyList(current, &propertyCount);
        for (unsigned int i = 0; i < propertyCount && propertyTotal < 80; i++, propertyTotal++) {
            const char *rawName = property_getName(properties[i]);
            const char *rawAttrs = property_getAttributes(properties[i]);
            NSString *name = rawName ? [NSString stringWithUTF8String:rawName] : @"?";
            NSString *attrs = rawAttrs ? [NSString stringWithUTF8String:rawAttrs] : @"?";
            [lines addObject:[NSString stringWithFormat:@"  属性 %@ | %@", name, attrs]];
        }
        free(properties);

        unsigned int ivarCount = 0;
        Ivar *ivars = class_copyIvarList(current, &ivarCount);
        for (unsigned int i = 0; i < ivarCount && ivarTotal < 100; i++, ivarTotal++) {
            const char *rawName = ivar_getName(ivars[i]);
            const char *rawType = ivar_getTypeEncoding(ivars[i]);
            NSString *name = rawName ? [NSString stringWithUTF8String:rawName] : @"?";
            NSString *type = rawType ? [NSString stringWithUTF8String:rawType] : @"?";
            [lines addObject:[NSString stringWithFormat:@"  成员变量 %@ | %@", name, type]];
        }
        free(ivars);

        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(current, &methodCount);
        for (unsigned int i = 0; i < methodCount && methodTotal < 160; i++) {
            SEL selector = method_getName(methods[i]);
            NSString *name = NSStringFromSelector(selector);
            NSString *lower = name.lowercaseString;
            BOOL relevant = NO;
            for (NSString *key in @[@"username", @"nickname", @"remark", @"alias", @"displayname", @"usrname", @"nsnickname", @"nsremark"]) {
                if ([lower containsString:key]) { relevant = YES; break; }
            }
            if (!relevant) continue;
            methodTotal++;

            NSMethodSignature *signature = [contact methodSignatureForSelector:selector];
            if (!signature) {
                [lines addObject:[NSString stringWithFormat:@"  候选方法 %@ | 无法取得签名", name]];
                continue;
            }
            const char *returnType = signature.methodReturnType;
            while (returnType && strchr("rnNoORV", *returnType)) returnType++;
            NSString *returnEncoding = signature.methodReturnType ? [NSString stringWithUTF8String:signature.methodReturnType] : @"?";
            [lines addObject:[NSString stringWithFormat:@"  候选方法 %@ | 参数数=%lu | 返回=%@", name, (unsigned long)(signature.numberOfArguments - 2), returnEncoding]];

            BOOL getterLike = [name hasPrefix:@"get"] || [exactGetters containsObject:name];
            if (!getterLike || signature.numberOfArguments != 2 || !returnType || *returnType != '@' || [invoked containsObject:name]) continue;
            [invoked addObject:name];
            @try {
                NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
                invocation.target = contact;
                invocation.selector = selector;
                [invocation invoke];
                __unsafe_unretained id value = nil;
                [invocation getReturnValue:&value];
                if (!value || value == NSNull.null) {
                    [lines addObject:[NSString stringWithFormat:@"    只读探测结果：%@ = nil", name]];
                } else if ([value isKindOfClass:NSString.class]) {
                    NSString *textValue = [(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
                    [lines addObject:[NSString stringWithFormat:@"    只读探测结果：%@ = NSString，长度=%lu，非空=%@", name, (unsigned long)textValue.length, textValue.length ? @"是" : @"否"]];
                } else {
                    [lines addObject:[NSString stringWithFormat:@"    只读探测结果：%@ = %@", name, NSStringFromClass([value class])]];
                }
            } @catch (NSException *exception) {
                [lines addObject:[NSString stringWithFormat:@"    只读探测结果：%@ 调用异常（%@）", name, exception.name ?: @"unknown"]];
            }
        }
        free(methods);
    }
    if (propertyTotal >= 80) [lines addObject:@"属性列表达到 80 项上限，后续已截断。"];
    if (ivarTotal >= 100) [lines addObject:@"成员变量列表达到 100 项上限，后续已截断。"];
    if (methodTotal >= 160) [lines addObject:@"候选方法达到 160 项上限，后续已截断。"];
    if (invoked.count == 0) [lines addObject:@"没有找到符合安全签名条件的候选零参数对象 getter；未尝试读取成员变量。"];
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
            [self appendContactObjectStructure:contact toLines:lines];
        }
    } else {
        [lines addObject:@"没有可用于查询样本联系人的字符串用户名；跳过对象检查。"];
    }
    [lines insertObject:@"PATCH034 只读诊断：不输出联系人用户名或字段实际内容；仅记录结构、类型、签名和字符串长度。不会读取/修改成员变量值，不调用写入接口。" atIndex:0];
    return lines.copy;
}


+ (NSArray<NSString *> *)contactAvatarRuntimeDiagnostics {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    [lines addObject:@"PATCH042 头像接口只读诊断：仅枚举运行时类名、属性/成员变量名称与类型、方法签名；不调用头像 getter，不读取成员变量值，不下载图片，不修改联系人。"];
    id mgr = [WXRuntime serviceNamed:@"CContactMgr"];
    if (!mgr) {
        [lines addObject:@"CContactMgr 服务不可用；未检查联系人样本。"];
    } else {
        id raw = [self allContactUserNamesRaw];
        id sampleName = nil;
        if ([raw isKindOfClass:NSArray.class] || [raw isKindOfClass:NSOrderedSet.class] || [raw isKindOfClass:NSSet.class]) {
            NSArray *items = [raw isKindOfClass:NSArray.class] ? raw : ([raw isKindOfClass:NSOrderedSet.class] ? [raw array] : [raw allObjects]);
            for (id item in items) {
                if ([item isKindOfClass:NSString.class] && [item length]) { sampleName = item; break; }
                NSString *candidate = [self safeStringFromObject:item selectorName:@"userName"];
                if (candidate.length) { sampleName = candidate; break; }
            }
        }
        id contact = [sampleName isKindOfClass:NSString.class] ? [self contactForUserName:sampleName] : nil;
        if (!contact) [lines addObject:@"未取得样本 CContact 对象；跳过联系人字段枚举。"];
        else {
            [lines addObject:[NSString stringWithFormat:@"样本联系人运行时类：%@", NSStringFromClass([contact class])]];
            NSUInteger emitted = 0;
            for (Class current = object_getClass(contact); current && current != NSObject.class && emitted < 100; current = class_getSuperclass(current)) {
                unsigned int pc = 0; objc_property_t *props = class_copyPropertyList(current, &pc);
                for (unsigned int i=0; i<pc && emitted<100; i++) {
                    NSString *name = [NSString stringWithUTF8String:property_getName(props[i]) ?: ""];
                    NSString *lower = name.lowercaseString;
                    if ([lower containsString:@"avatar"] || [lower containsString:@"head"] || [lower containsString:@"image"] || [lower containsString:@"photo"] || [lower containsString:@"portrait"] || [lower containsString:@"thumb"]) {
                        const char *attrs = property_getAttributes(props[i]);
                        [lines addObject:[NSString stringWithFormat:@"联系人候选属性 %@ | %@",name,attrs?[NSString stringWithUTF8String:attrs]:@"?"]]; emitted++;
                    }
                }
                free(props);
                unsigned int ic=0; Ivar *ivars=class_copyIvarList(current,&ic);
                for(unsigned int i=0;i<ic && emitted<100;i++){
                    NSString *name=[NSString stringWithUTF8String:ivar_getName(ivars[i]) ?: ""];
                    NSString *lower=name.lowercaseString;
                    if([lower containsString:@"avatar"]||[lower containsString:@"head"]||[lower containsString:@"image"]||[lower containsString:@"photo"]||[lower containsString:@"portrait"]||[lower containsString:@"thumb"]){
                        const char *type=ivar_getTypeEncoding(ivars[i]);
                        [lines addObject:[NSString stringWithFormat:@"联系人候选成员变量 %@ | %@",name,type?[NSString stringWithUTF8String:type]:@"?"]]; emitted++;
                    }
                }
                free(ivars);
                unsigned int mc=0; Method *methods=class_copyMethodList(current,&mc);
                for(unsigned int i=0;i<mc && emitted<100;i++){
                    NSString *name=NSStringFromSelector(method_getName(methods[i]));
                    NSString *lower=name.lowercaseString;
                    if(!([lower containsString:@"avatar"]||[lower containsString:@"head"]||[lower containsString:@"image"]||[lower containsString:@"photo"]||[lower containsString:@"portrait"]||[lower containsString:@"thumb"])) continue;
                    const char *abi=method_getTypeEncoding(methods[i]);
                    [lines addObject:[NSString stringWithFormat:@"联系人候选方法 %@ | ABI=%@",name,abi?[NSString stringWithUTF8String:abi]:@"?"]]; emitted++;
                }
                free(methods);
            }
            if(!emitted) [lines addObject:@"联系人类层级未发现明显头像字段；头像可能由独立管理器提供。"];
        }
    }
    int capacity=objc_getClassList(NULL,0);
    if(capacity<=0){[lines addObject:@"运行时类列表不可用。"];return lines.copy;}
    Class *classes=(Class *)calloc((size_t)capacity,sizeof(Class));
    if(!classes){[lines addObject:@"无法分配运行时类列表缓冲区。"];return lines.copy;}
    int actual=objc_getClassList(classes,capacity);
    NSUInteger classCount=0, methodCountTotal=0;
    for(int i=0;i<MIN(actual,capacity)&&classCount < 80&&methodCountTotal < 900;i++){
        const char *rawName=class_getName(classes[i]); if(!rawName) continue;
        NSString *className=[NSString stringWithUTF8String:rawName], *lower=className.lowercaseString;
        BOOL match=[lower containsString:@"avatar"]||[lower containsString:@"headimage"]||[lower containsString:@"headimg"]||[lower containsString:@"imagecache"]||[lower containsString:@"image_manager"]||[lower containsString:@"imagemanager"]||[lower containsString:@"photo"]||[lower containsString:@"portrait"];
        if(!match) continue;
        classCount++; [lines addObject:[NSString stringWithFormat:@"头像/图片候选运行时类：%@",className]];
        for(NSUInteger kind=0;kind<2&&methodCountTotal < 900;kind++){
            Class target=kind==0?classes[i]:object_getClass(classes[i]);
            unsigned int count=0; Method *methods=class_copyMethodList(target,&count); NSUInteger perClass=0;
            for(unsigned int j=0;j<count&&perClass<16&&methodCountTotal < 900;j++){
                NSString *sel=NSStringFromSelector(method_getName(methods[j])), *low=sel.lowercaseString;
                if(!([low containsString:@"avatar"]||[low containsString:@"head"]||[low containsString:@"image"]||[low containsString:@"photo"]||[low containsString:@"portrait"]||[low containsString:@"thumb"])) continue;
                const char *abi=method_getTypeEncoding(methods[j]);
                [lines addObject:[NSString stringWithFormat:@"  %@方法 %@ | ABI=%@",kind==0?@"实例":@"类",sel,abi?[NSString stringWithUTF8String:abi]:@"?"]];
                perClass++; methodCountTotal++;
            }
            free(methods);
        }
    }
    free(classes);
    [lines insertObject:[NSString stringWithFormat:@"头像/图片候选类：%lu；候选方法：%lu（受限枚举）",(unsigned long)classCount,(unsigned long)methodCountTotal] atIndex:1];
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
