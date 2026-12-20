#import "WXRuntime.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <stdlib.h>
#import <string.h>

static const char *WXSkipTypeQualifiers(const char *type) {
    if (!type) return "";
    while (*type == 'r' || *type == 'n' || *type == 'N' ||
           *type == 'o' || *type == 'O' || *type == 'R' || *type == 'V') type++;
    return type;
}

static BOOL WXMethodReturnsObjectWithArgumentTypes(id target, SEL selector, NSArray<NSString *> *expectedTypes) {
    if (!target || !selector || ![target respondsToSelector:selector]) return NO;
    NSMethodSignature *signature = [target methodSignatureForSelector:selector];
    if (!signature || signature.numberOfArguments != expectedTypes.count + 2) return NO;
    if (*WXSkipTypeQualifiers(signature.methodReturnType) != '@') return NO;
    for (NSUInteger i = 0; i < expectedTypes.count; i++) {
        const char *actual = WXSkipTypeQualifiers([signature getArgumentTypeAtIndex:i + 2]);
        const char *expected = WXSkipTypeQualifiers(expectedTypes[i].UTF8String);
        if (!actual || !expected || *actual != *expected) return NO;
    }
    return YES;
}

static NSMutableDictionary<NSString *, NSValue *> *WXTraceOriginals;
static NSMutableArray<NSString *> *WXTraceRecords;
static NSMutableDictionary<NSString *, NSNumber *> *WXTraceMethodCounts;
static NSLock *WXTraceLock;
static NSUInteger WXTraceSequence = 0;
static NSUInteger WXTraceHookCount = 0;
static NSInteger WXTraceStage = 0;
static BOOL WXTraceInstallAttempted = NO;
static const NSUInteger WXTraceMaxHooks = 220;
static const NSUInteger WXTraceMaxRecords = 500;
static const NSUInteger WXTraceMaxRecordsPerMethod = 12;
static NSUInteger WXTraceSuppressedRecords = 0;

static NSString *WXTraceKey(Class cls, SEL selector) {
    return [NSString stringWithFormat:@"%p:%p", cls, selector];
}

static IMP WXTraceOriginalFor(id receiver, SEL selector) {
    Class cls = object_getClass(receiver);
    [WXTraceLock lock];
    IMP found = NULL;
    for (Class current = cls; current && !found; current = class_getSuperclass(current)) {
        NSValue *value = WXTraceOriginals[WXTraceKey(current, selector)];
        if (value) [value getValue:&found];
    }
    [WXTraceLock unlock];
    return found;
}

static NSString *WXTraceObjectType(id value) {
    if (!value) return @"nil";
    Class cls = object_getClass(value);
    const char *name = cls ? class_getName(cls) : NULL;
    return name ? [NSString stringWithUTF8String:name] : @"unknown";
}

static void WXTraceRecord(id receiver, SEL selector, NSArray *arguments, NSString *returnState) {
    NSInteger stage = __atomic_load_n(&WXTraceStage, __ATOMIC_RELAXED);
    if (stage == 0) return;
    Class cls = object_getClass(receiver);
    const char *rawClass = cls ? class_getName(cls) : NULL;
    const char *rawSelector = selector ? sel_getName(selector) : NULL;
    NSMutableArray *types = [NSMutableArray arrayWithCapacity:arguments.count];
    for (id value in arguments) [types addObject:WXTraceObjectType(value)];
    NSString *stageName = stage == 1 ? @"文字" : (stage == 2 ? @"图片" : (stage == 3 ? @"文件" : (stage == 4 ? @"转发图片" : @"转发文件")));
    NSString *methodKey = [NSString stringWithFormat:@"%ld|%p|%p", (long)stage, cls, selector];
    [WXTraceLock lock];
    if (WXTraceStage != stage || WXTraceRecords.count >= WXTraceMaxRecords) {
        if (WXTraceRecords.count >= WXTraceMaxRecords) WXTraceSuppressedRecords++;
        [WXTraceLock unlock];
        return;
    }
    NSUInteger methodCount = [WXTraceMethodCounts[methodKey] unsignedIntegerValue];
    if (methodCount >= WXTraceMaxRecordsPerMethod) {
        WXTraceSuppressedRecords++;
        [WXTraceLock unlock];
        return;
    }
    WXTraceMethodCounts[methodKey] = @(methodCount + 1);
    NSUInteger sequence = ++WXTraceSequence;
    NSString *line = [NSString stringWithFormat:@"%04lu | %@ | %@ | %@ | 参数对象类型=[%@] | 返回=%@",
        (unsigned long)sequence, stageName,
        rawClass ? [NSString stringWithUTF8String:rawClass] : @"unknown",
        rawSelector ? [NSString stringWithUTF8String:rawSelector] : @"unknown",
        [types componentsJoinedByString:@", "], returnState ?: @"未记录"];
    [WXTraceRecords addObject:line];
    [WXTraceLock unlock];
}
#define WX_TRACE_ORIGINAL() IMP original = WXTraceOriginalFor(self, _cmd)
#define WX_TRACE_FALLBACK(RET) do { if (!original) return RET; } while (0)

static id WXTraceObj0(id self, SEL _cmd) {
    WX_TRACE_ORIGINAL(); WX_TRACE_FALLBACK(nil);
    id result = ((id (*)(id, SEL))original)(self, _cmd);
    WXTraceRecord(self, _cmd, @[], result ? @"非空对象" : @"nil");
    return result;
}
static id WXTraceObj1(id self, SEL _cmd, id a) {
    WX_TRACE_ORIGINAL(); WX_TRACE_FALLBACK(nil);
    id result = ((id (*)(id, SEL, id))original)(self, _cmd, a);
    WXTraceRecord(self, _cmd, @[a ?: NSNull.null], result ? @"非空对象" : @"nil");
    return result;
}
static id WXTraceObj2(id self, SEL _cmd, id a, id b) {
    WX_TRACE_ORIGINAL(); WX_TRACE_FALLBACK(nil);
    id result = ((id (*)(id, SEL, id, id))original)(self, _cmd, a, b);
    WXTraceRecord(self, _cmd, @[a ?: NSNull.null, b ?: NSNull.null], result ? @"非空对象" : @"nil");
    return result;
}
static id WXTraceObj3(id self, SEL _cmd, id a, id b, id c) {
    WX_TRACE_ORIGINAL(); WX_TRACE_FALLBACK(nil);
    id result = ((id (*)(id, SEL, id, id, id))original)(self, _cmd, a, b, c);
    WXTraceRecord(self, _cmd, @[a ?: NSNull.null, b ?: NSNull.null, c ?: NSNull.null], result ? @"非空对象" : @"nil");
    return result;
}
static void WXTraceVoid0(id self, SEL _cmd) {
    WX_TRACE_ORIGINAL(); if (!original) return;
    ((void (*)(id, SEL))original)(self, _cmd);
    WXTraceRecord(self, _cmd, @[], @"void");
}
static void WXTraceVoid1(id self, SEL _cmd, id a) {
    WX_TRACE_ORIGINAL(); if (!original) return;
    ((void (*)(id, SEL, id))original)(self, _cmd, a);
    WXTraceRecord(self, _cmd, @[a ?: NSNull.null], @"void");
}
static void WXTraceVoid2(id self, SEL _cmd, id a, id b) {
    WX_TRACE_ORIGINAL(); if (!original) return;
    ((void (*)(id, SEL, id, id))original)(self, _cmd, a, b);
    WXTraceRecord(self, _cmd, @[a ?: NSNull.null, b ?: NSNull.null], @"void");
}
static void WXTraceVoid3(id self, SEL _cmd, id a, id b, id c) {
    WX_TRACE_ORIGINAL(); if (!original) return;
    ((void (*)(id, SEL, id, id, id))original)(self, _cmd, a, b, c);
    WXTraceRecord(self, _cmd, @[a ?: NSNull.null, b ?: NSNull.null, c ?: NSNull.null], @"void");
}

static IMP WXTraceWrapperFor(char returnCode, NSUInteger objectArguments) {
    if (returnCode == '@') {
        switch (objectArguments) {
            case 0: return (IMP)WXTraceObj0; case 1: return (IMP)WXTraceObj1;
            case 2: return (IMP)WXTraceObj2; case 3: return (IMP)WXTraceObj3;
        }
    } else if (returnCode == 'v') {
        switch (objectArguments) {
            case 0: return (IMP)WXTraceVoid0; case 1: return (IMP)WXTraceVoid1;
            case 2: return (IMP)WXTraceVoid2; case 3: return (IMP)WXTraceVoid3;
        }
    }
    return NULL;
}

static BOOL WXTraceIsPlainObjectArgument(Method method, unsigned int index) {
    char *type = method_copyArgumentType(method, index);
    const char *normalized = WXSkipTypeQualifiers(type);
    BOOL valid = normalized && strcmp(normalized, "@") == 0;
    free(type);
    return valid;
}

static BOOL WXTraceClassBelongsToWeChat(Class cls) {
    const char *image = class_getImageName(cls);
    NSString *imagePath = image ? [NSString stringWithUTF8String:image] : nil;
    NSString *bundlePath = NSBundle.mainBundle.bundlePath;
    if (!imagePath.length || !bundlePath.length) return NO;
    return [imagePath hasPrefix:[bundlePath stringByAppendingString:@"/"]];
}

static NSInteger WXTraceClassPriority(NSString *className) {
    NSString *lower = className.lowercaseString;
    if ([lower containsString:@"lsm"] || [lower containsString:@"storage"] ||
        [lower containsString:@"database"] || [lower containsString:@"sqlite"] ||
        [lower containsString:@"cache"]) return 0;
    if ([lower containsString:@"message"]) return 100;
    if ([lower containsString:@"chat"]) return 90;
    if ([lower containsString:@"send"]) return 85;
    if ([lower containsString:@"conversation"]) return 80;
    if ([lower containsString:@"session"]) return 70;
    if ([lower containsString:@"msg"]) return 60;
    if ([lower containsString:@"media"]) return 50;
    return 0;
}

static NSInteger WXTraceMethodPriority(NSString *methodName, BOOL allowMediaMethods) {
    NSString *lower = methodName.lowercaseString;
    if ([lower containsString:@"tryload"] || [lower containsString:@"loadfrom"] ||
        [lower containsString:@"read"] || [lower containsString:@"compact"] ||
        [lower containsString:@"cache"] || [lower containsString:@"cleanup"] ||
        [lower containsString:@"remove"] || [lower containsString:@"delete"]) return 0;
    if ([lower containsString:@"send"]) return 100;
    if ([lower containsString:@"addmsg"]) return 95;
    if ([lower containsString:@"message"]) return 90;
    if ([lower containsString:@"forward"]) return 80;
    if ([lower containsString:@"enqueue"]) return 70;
    if ([lower containsString:@"transfer"]) return 60;
    if (allowMediaMethods && [lower containsString:@"upload"]) return 50;
    if (allowMediaMethods && [lower containsString:@"attach"]) return 40;
    if (allowMediaMethods && [lower containsString:@"file"]) return 30;
    return 0;
}

static NSUInteger WXTraceInstallSafeHooks(void) {
    if (WXTraceInstallAttempted) return WXTraceHookCount;
    WXTraceInstallAttempted = YES;
    int capacity = objc_getClassList(NULL, 0);
    if (capacity <= 0) return 0;
    Class *classes = (Class *)calloc((size_t)capacity, sizeof(Class));
    if (!classes) return 0;
    int actual = objc_getClassList(classes, capacity);

    // Rank candidate classes first so low-level storage classes cannot consume
    // the fixed hook budget before message/chat classes are examined.
    NSMutableArray<NSDictionary *> *classCandidates = [NSMutableArray array];
    for (int i = 0; i < MIN(actual, capacity); i++) {
        Class cls = classes[i];
        if (!WXTraceClassBelongsToWeChat(cls)) continue;
        const char *rawName = class_getName(cls);
        if (!rawName) continue;
        NSString *className = [NSString stringWithUTF8String:rawName];
        NSInteger priority = WXTraceClassPriority(className);
        if (priority == 0) continue;
        [classCandidates addObject:@{@"class": [NSValue valueWithPointer:(const void *)cls],
                                     @"name": className,
                                     @"priority": @(priority)}];
    }
    [classCandidates sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"priority"] compare:a[@"priority"]];
    }];

    for (NSDictionary *candidate in classCandidates) {
        if (WXTraceHookCount >= WXTraceMaxHooks) break;
        Class cls = (Class)[candidate[@"class"] pointerValue];
        NSString *className = candidate[@"name"];
        BOOL allowMediaMethods = [className.lowercaseString containsString:@"message"] ||
                                 [className.lowercaseString containsString:@"chat"] ||
                                 [className.lowercaseString containsString:@"conversation"] ||
                                 [className.lowercaseString containsString:@"session"] ||
                                 [className.lowercaseString containsString:@"send"] ||
                                 [className.lowercaseString containsString:@"media"];
        unsigned int count = 0;
        Method *methods = class_copyMethodList(cls, &count);
        NSMutableArray<NSDictionary *> *methodCandidates = [NSMutableArray array];
        for (unsigned int j = 0; j < count; j++) {
            Method method = methods[j];
            SEL selector = method_getName(method);
            const char *rawSelector = sel_getName(selector);
            if (!rawSelector) continue;
            NSString *selectorName = [NSString stringWithUTF8String:rawSelector];
            NSInteger priority = WXTraceMethodPriority(selectorName, allowMediaMethods);
            if (priority == 0) continue;
            [methodCandidates addObject:@{@"method": [NSValue valueWithPointer:(const void *)method],
                                          @"priority": @(priority)}];
        }
        [methodCandidates sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [b[@"priority"] compare:a[@"priority"]];
        }];

        for (NSDictionary *methodCandidate in methodCandidates) {
            if (WXTraceHookCount >= WXTraceMaxHooks) break;
            Method method = (Method)[methodCandidate[@"method"] pointerValue];
            SEL selector = method_getName(method);
            unsigned int argc = method_getNumberOfArguments(method);
            if (argc < 2 || argc > 5) continue;
            BOOL argsOK = YES;
            for (unsigned int k = 2; k < argc; k++) {
                if (!WXTraceIsPlainObjectArgument(method, k)) { argsOK = NO; break; }
            }
            if (!argsOK) continue;
            char *returnType = method_copyReturnType(method);
            const char *normalizedReturn = WXSkipTypeQualifiers(returnType);
            IMP wrapper = (normalizedReturn && (normalizedReturn[0] == '@' || normalizedReturn[0] == 'v') &&
                           normalizedReturn[1] == '\0') ? WXTraceWrapperFor(normalizedReturn[0], argc - 2) : NULL;
            free(returnType);
            if (!wrapper) continue;
            IMP original = method_getImplementation(method);
            if (!original) continue;
            NSString *key = WXTraceKey(cls, selector);
            [WXTraceLock lock];
            if (WXTraceOriginals[key]) {
                [WXTraceLock unlock];
                continue;
            }
            WXTraceOriginals[key] = [NSValue valueWithBytes:&original objCType:@encode(IMP)];
            [WXTraceLock unlock];
            method_setImplementation(method, wrapper);
            WXTraceHookCount++;
        }
        free(methods);
    }
    free(classes);
    return WXTraceHookCount;
}
@implementation WXRuntime
+ (void)initialize {
    if (self == WXRuntime.class) {
        WXTraceLock = [NSLock new];
        WXTraceOriginals = [NSMutableDictionary dictionary];
        WXTraceRecords = [NSMutableArray array];
        WXTraceMethodCounts = [NSMutableDictionary dictionary];
    }
}

+ (NSArray<NSString *> *)settingsClassDiagnostics {
    int capacity = objc_getClassList(NULL, 0);
    if (capacity <= 0) return @[@"运行时类列表暂不可用。"];
    Class *classes = (Class *)calloc((size_t)capacity, sizeof(Class));
    if (!classes) return @[@"无法分配运行时诊断缓冲区。"];
    int actual = objc_getClassList(classes, capacity);
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    NSUInteger matchedClasses = 0;
    for (int i = 0; i < MIN(actual, capacity) && matchedClasses < 80; i++) {
        Class cls = classes[i];
        const char *rawName = class_getName(cls);
        if (!rawName) continue;
        NSString *className = [NSString stringWithUTF8String:rawName];
        NSString *lowerName = className.lowercaseString;
        if (![lowerName containsString:@"setting"] && ![lowerName containsString:@"config"]) continue;
        matchedClasses++;
        [lines addObject:[NSString stringWithFormat:@"候选类：%@", className]];
        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(cls, &methodCount);
        NSUInteger emittedMethods = 0;
        for (unsigned int j = 0; j < methodCount && emittedMethods < 12; j++) {
            SEL selector = method_getName(methods[j]);
            const char *selectorName = sel_getName(selector);
            if (!selectorName) continue;
            char *types = method_copyReturnType(methods[j]);
            NSMutableArray<NSString *> *argumentTypes = [NSMutableArray array];
            unsigned int argumentCount = method_getNumberOfArguments(methods[j]);
            for (unsigned int k = 2; k < argumentCount; k++) {
                char *argumentType = method_copyArgumentType(methods[j], k);
                [argumentTypes addObject:argumentType ? [NSString stringWithUTF8String:argumentType] : @"?"];
                free(argumentType);
            }
            [lines addObject:[NSString stringWithFormat:@"  %@ (参数类型：%@；返回类型：%@)",
                [NSString stringWithUTF8String:selectorName],
                argumentTypes.count ? [argumentTypes componentsJoinedByString:@", "] : @"无",
                types ? [NSString stringWithUTF8String:types] : @"?"]];
            free(types); emittedMethods++;
        }
        free(methods);
        if (emittedMethods == 0) [lines addObject:@"  未发现该类直接声明的实例方法。"];
    }
    free(classes);
    if (matchedClasses == 0) [lines addObject:@"未发现类名包含 Setting 或 Config 的已加载类。"];
    [lines insertObject:@"只枚举已加载类及其直接声明的实例方法；不会调用方法、安装 Hook 或修改微信行为。" atIndex:0];
    return [lines copy];
}

+ (NSArray<NSString *> *)messageSendDiagnostics {
    int capacity = objc_getClassList(NULL, 0);
    if (capacity <= 0) return @[@"运行时类列表暂不可用。"];
    Class *classes = (Class *)calloc((size_t)capacity, sizeof(Class));
    if (!classes) return @[@"无法分配运行时诊断缓冲区。"];
    int actual = objc_getClassList(classes, capacity);
    NSMutableArray<NSDictionary *> *candidates = [NSMutableArray array];
    NSSet *classTerms = [NSSet setWithArray:@[@"message", @"msg", @"chat", @"send", @"media", @"file", @"upload", @"session", @"conversation", @"forward", @"attach", @"transfer"]];
    NSSet *methodTerms = [NSSet setWithArray:@[@"send", @"addmsg", @"message", @"upload", @"attach", @"file", @"forward", @"enqueue", @"prepare", @"transfer", @"commit", @"complete", @"callback", @"finish", @"success", @"failure", @"progress"]];
    NSSet *storageTerms = [NSSet setWithArray:@[@"lsm", @"storage", @"database", @"sqlite", @"cache"]];
    for (int i = 0; i < MIN(actual, capacity); i++) {
        Class cls = classes[i];
        if (!WXTraceClassBelongsToWeChat(cls)) continue;
        const char *rawName = class_getName(cls);
        if (!rawName) continue;
        NSString *className = [NSString stringWithUTF8String:rawName];
        NSString *lower = className.lowercaseString;
        BOOL match = NO;
        for (NSString *term in classTerms) if ([lower containsString:term]) { match = YES; break; }
        if (!match) continue;
        BOOL storage = NO;
        for (NSString *term in storageTerms) if ([lower containsString:term]) { storage = YES; break; }
        if (storage) continue;
        NSInteger priority = 0;
        if (!storage) {
            if ([lower containsString:@"forward"]) priority = 100;
            else if ([lower containsString:@"send"]) priority = 95;
            else if ([lower containsString:@"message"]) priority = 90;
            else if ([lower containsString:@"chat"]) priority = 80;
            else if ([lower containsString:@"media"]) priority = 70;
            else if ([lower containsString:@"file"] || [lower containsString:@"attach"]) priority = 65;
            else priority = 50;
        }
        [candidates addObject:@{@"class": [NSValue valueWithPointer:(const void *)cls],
                                @"name": className, @"priority": @(priority)}];
    }
    [candidates sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"priority"] compare:a[@"priority"]];
    }];
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    NSUInteger emittedClasses = 0, emittedMethods = 0;
    for (NSDictionary *candidate in candidates) {
        if (emittedClasses >= 240 || lines.count >= 1800) break;
        Class cls = (Class)[candidate[@"class"] pointerValue];
        NSString *className = candidate[@"name"];
        NSString *lower = className.lowercaseString;
        NSString *category = @"消息/会话";
        if ([lower containsString:@"forward"]) category = @"转发";
        else if ([lower containsString:@"send"]) category = @"发送";
        else if ([lower containsString:@"media"] || [lower containsString:@"image"]) category = @"图片/媒体";
        else if ([lower containsString:@"file"] || [lower containsString:@"attach"]) category = @"文件/附件";
        else if ([lower containsString:@"callback"] || [lower containsString:@"complete"]) category = @"回调/状态";
        [lines addObject:[NSString stringWithFormat:@"[%@] 类：%@", category, className]];
        emittedClasses++;
        for (NSUInteger kind = 0; kind < 2 && lines.count < 1800; kind++) {
            Class methodClass = kind == 0 ? cls : object_getClass(cls);
            unsigned int count = 0;
            Method *methods = class_copyMethodList(methodClass, &count);
            NSMutableArray<NSDictionary *> *methodCandidates = [NSMutableArray array];
            for (unsigned int j = 0; j < count; j++) {
                Method method = methods[j];
                SEL selector = method_getName(method);
                const char *raw = sel_getName(selector);
                if (!raw) continue;
                NSString *name = [NSString stringWithUTF8String:raw];
                NSString *methodLower = name.lowercaseString;
                BOOL methodMatch = NO;
                for (NSString *term in methodTerms) if ([methodLower containsString:term]) { methodMatch = YES; break; }
                if (!methodMatch) continue;
                BOOL noisy = NO;
                for (NSString *term in @[@"tryload", @"loadfrom", @"read", @"compact", @"cache", @"cleanup", @"remove", @"delete"]) {
                    if ([methodLower containsString:term]) { noisy = YES; break; }
                }
                NSInteger methodPriority = 0;
                if (!noisy) {
                    if ([methodLower containsString:@"forward"]) methodPriority = 100;
                    else if ([methodLower containsString:@"send"]) methodPriority = 95;
                    else if ([methodLower containsString:@"upload"]) methodPriority = 90;
                    else if ([methodLower containsString:@"attach"] || [methodLower containsString:@"file"]) methodPriority = 80;
                    else if ([methodLower containsString:@"complete"] || [methodLower containsString:@"callback"] ||
                             [methodLower containsString:@"success"] || [methodLower containsString:@"failure"]) methodPriority = 70;
                    else methodPriority = 50;
                }
                if (methodPriority == 0) continue;
                [methodCandidates addObject:@{@"method": [NSValue valueWithPointer:(const void *)method],
                                              @"name": name, @"priority": @(methodPriority)}];
            }
            [methodCandidates sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                return [b[@"priority"] compare:a[@"priority"]];
            }];
            NSUInteger perClass = 0;
            for (NSDictionary *entry in methodCandidates) {
                if (perClass >= 32 || lines.count >= 1800) break;
                Method method = (Method)[entry[@"method"] pointerValue];
                const char *encoding = method_getTypeEncoding(method);
                char *returnType = method_copyReturnType(method);
                NSMutableArray<NSString *> *argumentTypes = [NSMutableArray array];
                unsigned int argumentCount = method_getNumberOfArguments(method);
                for (unsigned int arg = 2; arg < argumentCount; arg++) {
                    char *argumentType = method_copyArgumentType(method, arg);
                    [argumentTypes addObject:argumentType ? [NSString stringWithUTF8String:argumentType] : @"?"];
                    free(argumentType);
                }
                [lines addObject:[NSString stringWithFormat:@"  %@方法 %@ | ABI=%@ | 返回类型=%@ | 显式参数数=%u | 参数类型=[%@]",
                    kind == 0 ? @"实例" : @"类", entry[@"name"],
                    encoding ? [NSString stringWithUTF8String:encoding] : @"?",
                    returnType ? [NSString stringWithUTF8String:returnType] : @"?",
                    argumentCount >= 2 ? argumentCount - 2 : 0,
                    argumentTypes.count ? [argumentTypes componentsJoinedByString:@", "] : @"无"]];
                free(returnType);
                perClass++;
                emittedMethods++;
            }
            free(methods);
        }
    }
    free(classes);
    [lines insertObject:[NSString stringWithFormat:@"微信主程序只读 ABI 枚举：候选类 %lu、方法 %lu；按发送/转发/媒体/附件/回调优先排序。仅枚举签名，不调用方法、不安装这些未知 ABI 的 Hook。", (unsigned long)emittedClasses, (unsigned long)emittedMethods] atIndex:0];
    [lines addObject:@"隐私边界：不读取参数值、聊天正文、联系人资料、媒体内容、文件路径或 URL。"];
    return [lines copy];
}

+ (NSString *)startMessageSendTraceForStage:(NSInteger)stage {
    if (stage < 1 || stage > 5) return @"阶段参数无效；未启动采集。";
    NSUInteger hooks = WXTraceInstallSafeHooks();
    [WXTraceLock lock];
    if (WXTraceRecords.count >= WXTraceMaxRecords) {
        [WXTraceLock unlock];
        return @"记录已达到安全上限，请先停止并复制报告；未启动新阶段。";
    }
    __atomic_store_n(&WXTraceStage, (int)stage, __ATOMIC_RELAXED);
    [WXTraceLock unlock];
    NSString *label = stage == 1 ? @"文字" : (stage == 2 ? @"图片" : (stage == 3 ? @"文件" : (stage == 4 ? @"转发图片" : @"转发文件")));
    return [NSString stringWithFormat:@"已开启%@阶段采集。安全 Hook 安装数：%lu。现在请到测试聊天中手动发送一条%@，完成后返回本页点击“停止采集”。只记录方法元数据，不记录内容。", label, (unsigned long)hooks, label];
}

+ (void)stopMessageSendTrace {
    __atomic_store_n(&WXTraceStage, 0, __ATOMIC_RELAXED);
}

+ (NSString *)messageSendTraceReport {
    [WXTraceLock lock];
    NSArray *records = [WXTraceRecords copy];
    NSUInteger hooks = WXTraceHookCount;
    BOOL attempted = WXTraceInstallAttempted;
    NSUInteger suppressed = WXTraceSuppressedRecords;
    [WXTraceLock unlock];
    NSMutableString *report = [NSMutableString stringWithFormat:@"WXPlugin PATCH039 动态发送与转发调用诊断\n状态：%@\n安全 Hook 数：%lu\n记录数：%lu\n记录上限：%lu\n\n",
        (__atomic_load_n(&WXTraceStage, __ATOMIC_RELAXED) == 0 ? @"已停止（wrapper 仍转发原实现，不再采集；重启微信可彻底清理）" : @"采集中"),
        (unsigned long)hooks, (unsigned long)records.count, (unsigned long)WXTraceMaxRecords];
    if (!attempted) [report appendString:@"尚未安装探针。\n"];
    for (NSString *line in records) [report appendFormat:@"%@\n", line];
    if (suppressed) [report appendFormat:@"\n因单方法频率限制或总记录上限而省略的事件：%lu\n", (unsigned long)suppressed];
    [report appendFormat:@"同一方法每个阶段最多记录：%lu 次\n", (unsigned long)WXTraceMaxRecordsPerMethod];
    [report appendString:@"\n隐私说明：不记录聊天正文、联系人资料、媒体内容、真实路径、URL 或对象 description。"];
    return report;
}

+ (id)serviceNamed:(NSString *)className {
    if (![className isKindOfClass:NSString.class] || className.length == 0) return nil;
    @try {
        Class contextClass = NSClassFromString(@"MMContext");
        SEL currentSel = NSSelectorFromString(@"currentContext");
        if (!contextClass || !WXMethodReturnsObjectWithArgumentTypes(contextClass, currentSel, @[])) return nil;
        id context = ((id (*)(id, SEL))objc_msgSend)(contextClass, currentSel);
        if (!context) return nil;
        SEL centerSel = NSSelectorFromString(@"serviceCenter");
        if (!WXMethodReturnsObjectWithArgumentTypes(context, centerSel, @[])) return nil;
        id center = ((id (*)(id, SEL))objc_msgSend)(context, centerSel);
        if (!center) return nil;
        Class serviceClass = NSClassFromString(className);
        SEL getServiceSel = NSSelectorFromString(@"getService:");
        if (!serviceClass || !WXMethodReturnsObjectWithArgumentTypes(center, getServiceSel, @[@"#"])) return nil;
        return ((id (*)(id, SEL, Class))objc_msgSend)(center, getServiceSel, serviceClass);
    } @catch (__unused NSException *exception) { return nil; }
}

+ (id)invokeObject:(id)target selectorName:(NSString *)selectorName arguments:(NSArray *)arguments {
    if (!target || !selectorName.length || ![arguments isKindOfClass:NSArray.class]) return nil;
    SEL selector = NSSelectorFromString(selectorName);
    if (![target respondsToSelector:selector]) return nil;
    NSMethodSignature *sig = [target methodSignatureForSelector:selector];
    if (!sig || sig.numberOfArguments != arguments.count + 2) return nil;
    if (*WXSkipTypeQualifiers(sig.methodReturnType) != '@') return nil;
    for (NSUInteger i = 0; i < arguments.count; i++) if (*WXSkipTypeQualifiers([sig getArgumentTypeAtIndex:i + 2]) != '@') return nil;
    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
    inv.target = target; inv.selector = selector;
    for (NSUInteger i = 0; i < arguments.count; i++) {
        id value = arguments[i] == NSNull.null ? nil : arguments[i];
        [inv setArgument:&value atIndex:i + 2];
    }
    [inv retainArguments];
    @try {
        [inv invoke]; __unsafe_unretained id result = nil; [inv getReturnValue:&result]; return result;
    } @catch (__unused NSException *exception) { return nil; }
}
@end
