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

static IMP WXAvatarTraceOriginalGetContactHeadImage = NULL;
static BOOL WXAvatarTraceHookInstalled = NO;
static NSString *WXAvatarTraceInstallMode = @"未安装";
static BOOL WXAvatarTraceActive = NO;
static NSUInteger WXAvatarTraceSuppressed = 0;
static NSMutableArray<NSString *> *WXAvatarTraceRecords;
static const NSUInteger WXAvatarTraceMaxRecords = 200;
static NSMutableDictionary<NSString *, NSValue *> *WXAvatarPipelineOriginals;
static NSMutableArray<NSString *> *WXAvatarPipelineRecords;
static NSMutableDictionary<NSString *, NSNumber *> *WXAvatarPipelineCounts;
static NSMutableArray<NSString *> *WXAvatarPipelineInstallResults;
static BOOL WXAvatarPipelineActive = NO;
static NSUInteger WXAvatarPipelineSuppressed = 0;
static const NSUInteger WXAvatarPipelineMaxRecords = 300;
static const NSUInteger WXAvatarPipelineMaxPerMethod = 80;

/* PATCH047: narrowly-scoped, ABI-checked natural avatar pipeline observers.
   Keys include both declaring class and selector so same-named methods in
   different WeChat classes can never share the wrong original IMP. */
static NSMutableDictionary<NSString *, NSValue *> *WXAvatar047Originals;
static NSMutableDictionary<NSString *, NSNumber *> *WXAvatar047Counts;
static NSMutableArray<NSString *> *WXAvatar047Records;
static NSMutableArray<NSString *> *WXAvatar047InstallResults;
static BOOL WXAvatar047Active = NO;
static NSUInteger WXAvatar047Suppressed = 0;
static NSUInteger WXAvatar047Sequence = 0;
static const NSUInteger WXAvatar047MaxRecords = 400;
static const NSUInteger WXAvatar047MaxPerMethod = 60;

/* PATCH049: read-only observation of the verified avatar cache read/write ABI. */
static NSMutableDictionary<NSString *, NSValue *> *WXAvatar049Originals;
static NSMutableDictionary<NSString *, NSNumber *> *WXAvatar049Counts;
static NSMutableArray<NSString *> *WXAvatar049Records;
static NSMutableArray<NSString *> *WXAvatar049InstallResults;
static BOOL WXAvatar049Active = NO;
static NSUInteger WXAvatar049Suppressed = 0;
static NSUInteger WXAvatar049Sequence = 0;
static const NSUInteger WXAvatar049MaxRecords = 240;
static const NSUInteger WXAvatar049MaxPerMethod = 80;

static NSString *WXAvatar047Key(Class cls, SEL selector) {
    return [NSString stringWithFormat:@"%p:%p", cls, selector];
}
static IMP WXAvatar047OriginalFor(id receiver, SEL selector) {
    [WXTraceLock lock];
    IMP found = NULL;
    for (Class current = receiver ? object_getClass(receiver) : Nil; current && !found; current = class_getSuperclass(current)) {
        NSValue *boxed = WXAvatar047Originals[WXAvatar047Key(current, selector)];
        if (boxed) [boxed getValue:&found];
    }
    [WXTraceLock unlock];
    return found;
}
static NSString *WXAvatar047ObjectType(id value) {
    if (!value) return @"nil";
    Class cls = object_getClass(value);
    const char *name = cls ? class_getName(cls) : NULL;
    return name ? [NSString stringWithUTF8String:name] : @"unknown";
}
static void WXAvatar047Record(id receiver, SEL selector, NSArray *arguments) {
    NSString *key = selector ? NSStringFromSelector(selector) : @"unknown-selector";
    NSMutableArray<NSString *> *types = [NSMutableArray arrayWithCapacity:arguments.count];
    for (id value in arguments) [types addObject:WXAvatar047ObjectType(value)];
    [WXTraceLock lock];
    if (WXAvatar047Active) {
        NSUInteger count = [WXAvatar047Counts[key] unsignedIntegerValue];
        WXAvatar047Counts[key] = @(count + 1);
        if (count < WXAvatar047MaxPerMethod && WXAvatar047Records.count < WXAvatar047MaxRecords) {
            Class cls = receiver ? object_getClass(receiver) : Nil;
            const char *rawClass = cls ? class_getName(cls) : NULL;
            const char *rawSelector = selector ? sel_getName(selector) : NULL;
            NSUInteger sequence = ++WXAvatar047Sequence;
            [WXAvatar047Records addObject:[NSString stringWithFormat:
                @"%04lu | %@.%@ | 参数对象类型=[%@] | 返回=void",
                (unsigned long)sequence,
                rawClass ? [NSString stringWithUTF8String:rawClass] : @"unknown",
                rawSelector ? [NSString stringWithUTF8String:rawSelector] : @"unknown",
                types.count ? [types componentsJoinedByString:@", "] : @"无"]];
        } else {
            WXAvatar047Suppressed++;
        }
    }
    [WXTraceLock unlock];
}
static void WXAvatar047Void0(id receiver, SEL selector) {
    IMP original = WXAvatar047OriginalFor(receiver, selector);
    if (!original) return;
    ((void (*)(id, SEL))original)(receiver, selector);
    WXAvatar047Record(receiver, selector, @[]);
}
static void WXAvatar047Void1(id receiver, SEL selector, id a) {
    IMP original = WXAvatar047OriginalFor(receiver, selector);
    if (!original) return;
    ((void (*)(id, SEL, id))original)(receiver, selector, a);
    WXAvatar047Record(receiver, selector, @[a ?: NSNull.null]);
}
static void WXAvatar047Void2(id receiver, SEL selector, id a, id b) {
    IMP original = WXAvatar047OriginalFor(receiver, selector);
    if (!original) return;
    ((void (*)(id, SEL, id, id))original)(receiver, selector, a, b);
    WXAvatar047Record(receiver, selector, @[a ?: NSNull.null, b ?: NSNull.null]);
}
static void WXAvatar047Void3(id receiver, SEL selector, id a, id b, id c) {
    IMP original = WXAvatar047OriginalFor(receiver, selector);
    if (!original) return;
    ((void (*)(id, SEL, id, id, id))original)(receiver, selector, a, b, c);
    WXAvatar047Record(receiver, selector, @[a ?: NSNull.null, b ?: NSNull.null, c ?: NSNull.null]);
}
static BOOL WXAvatar047InstallOne(NSString *className, NSString *selectorName, NSArray<NSString *> *argumentTypes) {
    Class cls = NSClassFromString(className);
    if (!cls || !WXTraceClassBelongsToWeChat(cls)) return NO;
    SEL selector = NSSelectorFromString(selectorName);
    unsigned int directCount = 0;
    Method *directMethods = class_copyMethodList(cls, &directCount);
    Method target = NULL;
    for (unsigned int i = 0; i < directCount; i++) {
        if (method_getName(directMethods[i]) == selector) { target = directMethods[i]; break; }
    }
    free(directMethods);
    BOOL direct = target != NULL;
    if (!target) target = class_getInstanceMethod(cls, selector);
    if (!target || method_getNumberOfArguments(target) != argumentTypes.count + 2) return NO;

    char *returnType = method_copyReturnType(target);
    char *selfType = method_copyArgumentType(target, 0);
    char *selectorType = method_copyArgumentType(target, 1);
    BOOL valid = strcmp(WXSkipTypeQualifiers(returnType), "v") == 0 &&
                 strcmp(WXSkipTypeQualifiers(selfType), "@") == 0 &&
                 strcmp(WXSkipTypeQualifiers(selectorType), ":") == 0;
    free(returnType); free(selfType); free(selectorType);
    for (NSUInteger i = 0; valid && i < argumentTypes.count; i++) {
        char *actual = method_copyArgumentType(target, (unsigned int)i + 2);
        const char *expected = WXSkipTypeQualifiers(argumentTypes[i].UTF8String);
        valid = actual && strcmp(WXSkipTypeQualifiers(actual), expected) == 0;
        free(actual);
    }
    if (!valid) return NO;

    IMP wrapper = argumentTypes.count == 0 ? (IMP)WXAvatar047Void0 :
                  argumentTypes.count == 1 ? (IMP)WXAvatar047Void1 :
                  argumentTypes.count == 2 ? (IMP)WXAvatar047Void2 :
                  argumentTypes.count == 3 ? (IMP)WXAvatar047Void3 : NULL;
    if (!wrapper) return NO;
    NSString *key = WXAvatar047Key(cls, selector);
    [WXTraceLock lock];
    BOOL alreadyInstalled = WXAvatar047Originals[key] != nil;
    [WXTraceLock unlock];
    if (alreadyInstalled) return YES;

    IMP original = method_getImplementation(target);
    if (!original || original == wrapper) return NO;
    NSValue *boxed = [NSValue valueWithBytes:&original objCType:@encode(IMP)];
    if (direct) {
        [WXTraceLock lock];
        WXAvatar047Originals[key] = boxed;
        [WXTraceLock unlock];
        method_setImplementation(target, wrapper);
    } else {
        const char *encoding = method_getTypeEncoding(target);
        if (!encoding) return NO;
        [WXTraceLock lock];
        WXAvatar047Originals[key] = boxed;
        [WXTraceLock unlock];
        if (!class_addMethod(cls, selector, wrapper, encoding)) {
            [WXTraceLock lock];
            [WXAvatar047Originals removeObjectForKey:key];
            [WXTraceLock unlock];
            return NO;
        }
    }
    return YES;
}
static NSArray<NSString *> *WXAvatar047Install(void) {
    NSArray<NSDictionary *> *specs = @[
        @{@"class":@"MMHeadImageView", @"selector":@"ImageDidLoad:Url:", @"args":@[@"@", @"@"]},
        @{@"class":@"MMHeadImageView", @"selector":@"ImageDidFail:", @"args":@[@"@"]},
        @{@"class":@"MMHeadImageView", @"selector":@"setHeadImageByName:", @"args":@[@"@"]},
        @{@"class":@"MMHeadImageView", @"selector":@"updateHeadImage:", @"args":@[@"@"]},
        @{@"class":@"MMHeadImageView", @"selector":@"updateHeadImageUrl:", @"args":@[@"@"]},
        @{@"class":@"MMHeadImageView", @"selector":@"checkAndUpdateImage", @"args":@[]},
        @{@"class":@"MMHeadImageDownloader", @"selector":@"onHDHeadImgDownloadFinish:", @"args":@[@"@"]},
        @{@"class":@"HeadImgDownloaderByUrl", @"selector":@"onDownloadComplete:request:path:", @"args":@[@"@", @"@", @"@"]},
        @{@"class":@"HeadImgDownloaderByUrl", @"selector":@"onDownloadHeadImageFail:", @"args":@[@"@"]},
        @{@"class":@"MMHDHeadImgDownloader", @"selector":@"onDownloadCompleteForTask:", @"args":@[@"@"]},
        @{@"class":@"MMHDHeadImgDownloader", @"selector":@"onDownloadPartFailForTask:", @"args":@[@"@"]},
        @{@"class":@"MMHDHeadImgDownloader", @"selector":@"onDownloadPartOK:task:", @"args":@[@"@", @"@"]}
    ];
    NSMutableArray<NSString *> *results = [NSMutableArray arrayWithCapacity:specs.count];
    for (NSDictionary *spec in specs) {
        BOOL ok = WXAvatar047InstallOne(spec[@"class"], spec[@"selector"], spec[@"args"]);
        [results addObject:[NSString stringWithFormat:@"%@.%@：%@", spec[@"class"], spec[@"selector"],
            ok ? @"观察器已安装/已存在" : @"未安装（类/方法不存在或 ABI 不匹配）"]];
    }
    return results.copy;
}




static NSString *WXAvatar049Key(Class cls, SEL selector) {
    return [NSString stringWithFormat:@"%p:%p", cls, selector];
}
static IMP WXAvatar049OriginalFor(id receiver, SEL selector) {
    [WXTraceLock lock];
    IMP found = NULL;
    for (Class current = receiver ? object_getClass(receiver) : Nil; current && !found; current = class_getSuperclass(current)) {
        NSValue *boxed = WXAvatar049Originals[WXAvatar049Key(current, selector)];
        if (boxed) [boxed getValue:&found];
    }
    [WXTraceLock unlock];
    return found;
}
static void WXAvatar049Record(id receiver, SEL selector, NSString *resultDescription) {
    NSString *method = selector ? NSStringFromSelector(selector) : @"unknown-selector";
    [WXTraceLock lock];
    if (WXAvatar049Active) {
        NSUInteger count = [WXAvatar049Counts[method] unsignedIntegerValue];
        WXAvatar049Counts[method] = @(count + 1);
        if (count < WXAvatar049MaxPerMethod && WXAvatar049Records.count < WXAvatar049MaxRecords) {
            Class cls = receiver ? object_getClass(receiver) : Nil;
            const char *rawClass = cls ? class_getName(cls) : NULL;
            NSUInteger sequence = ++WXAvatar049Sequence;
            [WXAvatar049Records addObject:[NSString stringWithFormat:
                @"%04lu | %@.%@ | %@",
                (unsigned long)sequence,
                rawClass ? [NSString stringWithUTF8String:rawClass] : @"unknown",
                method, resultDescription ?: @"返回结果元数据不可用"]];
        } else {
            WXAvatar049Suppressed++;
        }
    }
    [WXTraceLock unlock];
}

/* ABI from PATCH046 inventory:
   @32@0:8@16C24B28
   The original object return is preserved; only nil/class metadata is recorded afterward. */
static id WXAvatar049LoadImageFromLocal(id receiver, SEL selector, id imageName,
                                         unsigned char category, bool isHD) {
    IMP original = WXAvatar049OriginalFor(receiver, selector);
    if (!original) return nil;
    id result = ((id (*)(id, SEL, id, unsigned char, bool))original)(receiver, selector, imageName, category, isHD);
    WXAvatar049Record(receiver, selector,
        [NSString stringWithFormat:@"返回对象类型=%@", WXAvatar047ObjectType(result)]);
    return result;
}

/* ABI from PATCH046 inventory:
   B48@0:8@16@24C32B36B40B44
   Do not inspect user/data arguments; record only the BOOL outcome after forwarding. */
static bool WXAvatar049SaveUsrImgToLocal(id receiver, SEL selector, id userName, id imageData,
                                          unsigned char category, bool isHD,
                                          bool forceReload, bool saveAsTemp) {
    IMP original = WXAvatar049OriginalFor(receiver, selector);
    if (!original) return false;
    bool result = ((bool (*)(id, SEL, id, id, unsigned char, bool, bool, bool))original)(receiver, selector, userName, imageData, category, isHD, forceReload, saveAsTemp);
    WXAvatar049Record(receiver, selector, result ? @"返回BOOL=YES" : @"返回BOOL=NO");
    return result;
}

static BOOL WXAvatar049InstallOne(NSString *className, NSString *selectorName,
                                  NSString *expectedReturn, NSArray<NSString *> *expectedArguments,
                                  IMP wrapper) {
    Class cls = NSClassFromString(className);
    if (!cls || !WXTraceClassBelongsToWeChat(cls) || !selectorName.length || !wrapper) return NO;
    SEL selector = NSSelectorFromString(selectorName);
    unsigned int directCount = 0;
    Method *directMethods = class_copyMethodList(cls, &directCount);
    Method target = NULL;
    for (unsigned int i = 0; i < directCount; i++) {
        if (method_getName(directMethods[i]) == selector) { target = directMethods[i]; break; }
    }
    free(directMethods);
    BOOL direct = target != NULL;
    if (!target) target = class_getInstanceMethod(cls, selector);
    if (!target || method_getNumberOfArguments(target) != expectedArguments.count + 2) return NO;

    char *returnType = method_copyReturnType(target);
    char *selfType = method_copyArgumentType(target, 0);
    char *selectorType = method_copyArgumentType(target, 1);
    BOOL valid = returnType && selfType && selectorType &&
        strcmp(WXSkipTypeQualifiers(returnType), WXSkipTypeQualifiers(expectedReturn.UTF8String)) == 0 &&
        strcmp(WXSkipTypeQualifiers(selfType), "@") == 0 &&
        strcmp(WXSkipTypeQualifiers(selectorType), ":") == 0;
    free(returnType); free(selfType); free(selectorType);
    for (NSUInteger i = 0; valid && i < expectedArguments.count; i++) {
        char *actual = method_copyArgumentType(target, (unsigned int)i + 2);
        const char *expected = WXSkipTypeQualifiers(expectedArguments[i].UTF8String);
        valid = actual && strcmp(WXSkipTypeQualifiers(actual), expected) == 0;
        free(actual);
    }
    if (!valid) return NO;

    NSString *key = WXAvatar049Key(cls, selector);
    [WXTraceLock lock];
    BOOL alreadyInstalled = WXAvatar049Originals[key] != nil;
    [WXTraceLock unlock];
    if (alreadyInstalled) return YES;

    IMP original = method_getImplementation(target);
    if (!original || original == wrapper) return NO;
    NSValue *boxed = [NSValue valueWithBytes:&original objCType:@encode(IMP)];
    if (direct) {
        [WXTraceLock lock];
        WXAvatar049Originals[key] = boxed;
        [WXTraceLock unlock];
        method_setImplementation(target, wrapper);
    } else {
        const char *encoding = method_getTypeEncoding(target);
        if (!encoding) return NO;
        [WXTraceLock lock];
        WXAvatar049Originals[key] = boxed;
        [WXTraceLock unlock];
        if (!class_addMethod(cls, selector, wrapper, encoding)) {
            [WXTraceLock lock];
            [WXAvatar049Originals removeObjectForKey:key];
            [WXTraceLock unlock];
            return NO;
        }
    }
    return YES;
}

static NSValue *WXAvatar049BoxIMP(IMP implementation) {
    return [NSValue valueWithBytes:&implementation objCType:@encode(IMP)];
}
static NSArray<NSString *> *WXAvatar049Install(void) {
    IMP loadWrapper = (IMP)WXAvatar049LoadImageFromLocal;
    IMP saveWrapper = (IMP)WXAvatar049SaveUsrImgToLocal;
    NSArray<NSDictionary *> *specs = @[
        @{@"class":@"MMHeadImageCacher",
          @"selector":@"loadImageFromLocal:withCategory:isHD:",
          @"return":@"@", @"args":@[@"@", @"C", @"B"],
          @"wrapper":WXAvatar049BoxIMP(loadWrapper)},
        @{@"class":@"MMHeadImageCacher",
          @"selector":@"saveUsrImgToLocal:withData:forCategory:isHD:forceReload:saveAsTemp:",
          @"return":@"B", @"args":@[@"@", @"@", @"C", @"B", @"B", @"B"],
          @"wrapper":WXAvatar049BoxIMP(saveWrapper)}
    ];
    NSMutableArray<NSString *> *results = [NSMutableArray arrayWithCapacity:specs.count];
    for (NSDictionary *spec in specs) {
        IMP wrapper = NULL;
        [spec[@"wrapper"] getValue:&wrapper];
        BOOL ok = WXAvatar049InstallOne(spec[@"class"], spec[@"selector"],
                                        spec[@"return"], spec[@"args"], wrapper);
        [results addObject:[NSString stringWithFormat:@"%@.%@：%@",
            spec[@"class"], spec[@"selector"],
            ok ? @"观察器已安装/已存在" : @"未安装（类/方法不存在或 ABI 不匹配）"]];
    }
    return results.copy;
}

static const char *WXAvatarSkipTypeQualifiers(const char *type) {
    if (!type) return "";
    while (*type == 'r' || *type == 'n' || *type == 'N' ||
           *type == 'o' || *type == 'O' || *type == 'R' || *type == 'V') type++;
    return type;
}

/// Transparent observer: always calls the original CContact implementation first,
/// returns its exact object unchanged, and records only runtime class metadata.
static id WXAvatarTraceGetContactHeadImage(id receiver, SEL selector) {
    IMP original = WXAvatarTraceOriginalGetContactHeadImage;
    if (!original) return nil;
    id result = ((id (*)(id, SEL))original)(receiver, selector);
    [WXTraceLock lock];
    if (WXAvatarTraceActive) {
        if (WXAvatarTraceRecords.count < WXAvatarTraceMaxRecords) {
            Class receiverClass = object_getClass(receiver);
            Class resultClass = result ? object_getClass(result) : Nil;
            const char *receiverName = receiverClass ? class_getName(receiverClass) : NULL;
            const char *resultName = resultClass ? class_getName(resultClass) : NULL;
            [WXAvatarTraceRecords addObject:[NSString stringWithFormat:
                @"调用 #%lu | 接收对象类=%@ | 返回对象类型=%@",
                (unsigned long)(WXAvatarTraceRecords.count + 1),
                receiverName ? [NSString stringWithUTF8String:receiverName] : @"unknown",
                resultName ? [NSString stringWithUTF8String:resultName] : @"nil"]];
        } else {
            WXAvatarTraceSuppressed++;
        }
    }
    [WXTraceLock unlock];
    return result;
}

static BOOL WXAvatarInstallNaturalCallObserver(NSString **reason) {
    Class contactClass = NSClassFromString(@"CContact");
    if (!contactClass) {
        if (reason) *reason = @"当前进程未发现 CContact 类；未安装观察器。";
        return NO;
    }
    SEL selector = NSSelectorFromString(@"getContactHeadImage");
    unsigned int count = 0;
    Method *methods = class_copyMethodList(contactClass, &count);
    Method target = NULL;
    for (unsigned int i = 0; i < count; i++) {
        if (method_getName(methods[i]) == selector) { target = methods[i]; break; }
    }
    free(methods);
    BOOL declaredDirectly = (target != NULL);
    if (!target) target = class_getInstanceMethod(contactClass, selector);
    if (!target) {
        if (reason) *reason = @"CContact 及其父类均未找到 getContactHeadImage；未安装观察器。";
        return NO;
    }
    if (WXAvatarTraceHookInstalled) return YES;
    if (method_getNumberOfArguments(target) != 2) {
        if (reason) *reason = @"getContactHeadImage 参数数量不符合无参数实例方法；未安装观察器。";
        return NO;
    }
    char *returnType = method_copyReturnType(target);
    char *selfType = method_copyArgumentType(target, 0);
    char *selectorType = method_copyArgumentType(target, 1);
    BOOL signatureOK =
        strcmp(WXAvatarSkipTypeQualifiers(returnType), "@") == 0 &&
        strcmp(WXAvatarSkipTypeQualifiers(selfType), "@") == 0 &&
        strcmp(WXAvatarSkipTypeQualifiers(selectorType), ":") == 0;
    free(returnType); free(selfType); free(selectorType);
    if (!signatureOK) {
        if (reason) *reason = @"getContactHeadImage 的 ABI 与 @16@0:8 不一致；未安装观察器。";
        return NO;
    }
    IMP original = method_getImplementation(target);
    if (!original || original == (IMP)WXAvatarTraceGetContactHeadImage) {
        if (reason) *reason = @"无法取得有效原始 IMP，或观察器已被其他方式替换；未重复安装。";
        return NO;
    }
    WXAvatarTraceOriginalGetContactHeadImage = original;
    if (declaredDirectly) {
        method_setImplementation(target, (IMP)WXAvatarTraceGetContactHeadImage);
        WXAvatarTraceInstallMode = @"CContact 直接实现";
    } else {
        const char *typeEncoding = method_getTypeEncoding(target);
        if (!typeEncoding || !class_addMethod(contactClass, selector, (IMP)WXAvatarTraceGetContactHeadImage, typeEncoding)) {
            WXAvatarTraceOriginalGetContactHeadImage = NULL;
            if (reason) *reason = @"目标方法来自父类，但无法为 CContact 安全添加独立覆盖；未修改父类方法。";
            return NO;
        }
        WXAvatarTraceInstallMode = @"继承方法（仅为 CContact 添加独立覆盖，父类未修改）";
    }
    WXAvatarTraceHookInstalled = YES;
    return YES;
}


static IMP WXAvatarPipelineOriginalFor(SEL selector) {
    NSString *key = NSStringFromSelector(selector);
    [WXTraceLock lock];
    NSValue *boxed = WXAvatarPipelineOriginals[key];
    IMP original = NULL;
    if (boxed) [boxed getValue:&original];
    [WXTraceLock unlock];
    return original;
}
static void WXAvatarPipelineRecord(SEL selector, id receiver, NSString *info) {
    NSString *key = NSStringFromSelector(selector);
    [WXTraceLock lock];
    if (WXAvatarPipelineActive) {
        NSUInteger count = [WXAvatarPipelineCounts[key] unsignedIntegerValue];
        WXAvatarPipelineCounts[key] = @(count + 1);
        if (count < WXAvatarPipelineMaxPerMethod && WXAvatarPipelineRecords.count < WXAvatarPipelineMaxRecords) {
            Class cls = receiver ? object_getClass(receiver) : Nil;
            const char *raw = cls ? class_getName(cls) : NULL;
            [WXAvatarPipelineRecords addObject:[NSString stringWithFormat:@"%@ | 接收对象类=%@ | %@",
                key, raw ? [NSString stringWithUTF8String:raw] : @"unknown", info ?: @"返回信息不可用"]];
        } else WXAvatarPipelineSuppressed++;
    }
    [WXTraceLock unlock];
}
static id WXAvatarPipelineObjectNoArgs(id receiver, SEL selector) {
    IMP original = WXAvatarPipelineOriginalFor(selector);
    if (!original) return nil;
    id result = ((id (*)(id, SEL))original)(receiver, selector);
    Class cls = result ? object_getClass(result) : Nil;
    const char *raw = cls ? class_getName(cls) : NULL;
    WXAvatarPipelineRecord(selector, receiver, [NSString stringWithFormat:@"返回对象类型=%@", raw ? [NSString stringWithUTF8String:raw] : @"nil"]);
    return result;
}
static void WXAvatarPipelineVoidNoArgs(id receiver, SEL selector) {
    IMP original = WXAvatarPipelineOriginalFor(selector);
    if (!original) return;
    ((void (*)(id, SEL))original)(receiver, selector);
    WXAvatarPipelineRecord(selector, receiver, @"返回=void");
}
static int WXAvatarPipelineIntNoArgs(id receiver, SEL selector) {
    IMP original = WXAvatarPipelineOriginalFor(selector);
    if (!original) return 0;
    int result = ((int (*)(id, SEL))original)(receiver, selector);
    WXAvatarPipelineRecord(selector, receiver, @"返回类型=int（不记录数值）");
    return result;
}
static void WXAvatarPipelineVoidObjectArg(id receiver, SEL selector, id argument) {
    IMP original = WXAvatarPipelineOriginalFor(selector);
    if (!original) return;
    ((void (*)(id, SEL, id))original)(receiver, selector, argument);
    WXAvatarPipelineRecord(selector, receiver, @"返回=void；对象参数未读取");
}

static BOOL WXAvatarPipelineInstallOne(Class cls, NSString *name, char expectedReturn,
                                       NSArray<NSString *> *expectedArguments, IMP wrapper) {
    SEL selector = NSSelectorFromString(name);
    unsigned int count = 0;
    Method *directMethods = class_copyMethodList(cls, &count);
    Method target = NULL;
    for (unsigned int i = 0; i < count; i++) if (method_getName(directMethods[i]) == selector) { target = directMethods[i]; break; }
    free(directMethods);
    BOOL direct = target != NULL;
    if (!target) target = class_getInstanceMethod(cls, selector);
    if (!target || method_getNumberOfArguments(target) != expectedArguments.count + 2) return NO;
    char *returnType = method_copyReturnType(target);
    BOOL valid = *WXAvatarSkipTypeQualifiers(returnType) == expectedReturn;
    free(returnType);
    for (NSUInteger i = 0; valid && i < expectedArguments.count; i++) {
        char *type = method_copyArgumentType(target, (unsigned int)i + 2);
        valid = *WXAvatarSkipTypeQualifiers(type) == [expectedArguments[i] UTF8String][0];
        free(type);
    }
    if (!valid) return NO;
    NSString *key = NSStringFromSelector(selector);
    [WXTraceLock lock];
    BOOL exists = WXAvatarPipelineOriginals[key] != nil;
    [WXTraceLock unlock];
    if (exists) return YES;
    IMP original = method_getImplementation(target);
    if (!original || original == wrapper) return NO;
    if (direct) {
        [WXTraceLock lock];
        WXAvatarPipelineOriginals[key] = [NSValue valueWithBytes:&original objCType:@encode(IMP)];
        [WXTraceLock unlock];
        method_setImplementation(target, wrapper);
    } else {
        const char *encoding = method_getTypeEncoding(target);
        if (!encoding || !class_addMethod(cls, selector, wrapper, encoding)) return NO;
        [WXTraceLock lock];
        WXAvatarPipelineOriginals[key] = [NSValue valueWithBytes:&original objCType:@encode(IMP)];
        [WXTraceLock unlock];
    }
    return YES;
}
static NSValue *WXAvatarPipelineBoxIMP(IMP implementation) {
    return [NSValue valueWithBytes:&implementation objCType:@encode(IMP)];
}
static NSArray<NSString *> *WXAvatarPipelineInstall(void) {
    Class cls = NSClassFromString(@"CContact");
    if (!cls) return @[@"CContact：未找到类"];
    IMP objectWrapper = (IMP)WXAvatarPipelineObjectNoArgs;
    IMP objectArgWrapper = (IMP)WXAvatarPipelineVoidObjectArg;
    IMP voidWrapper = (IMP)WXAvatarPipelineVoidNoArgs;
    IMP intWrapper = (IMP)WXAvatarPipelineIntNoArgs;
    NSArray<NSDictionary *> *specs = @[
        @{@"name":@"m_nsHeadImgUrl", @"ret":@"@", @"args":@[], @"wrapper":WXAvatarPipelineBoxIMP(objectWrapper)},
        @{@"name":@"m_nsHeadHDImgUrl", @"ret":@"@", @"args":@[], @"wrapper":WXAvatarPipelineBoxIMP(objectWrapper)},
        @{@"name":@"tryHeadImgUrl:", @"ret":@"v", @"args":@[@"@"], @"wrapper":WXAvatarPipelineBoxIMP(objectArgWrapper)},
        @{@"name":@"saveUserImage", @"ret":@"v", @"args":@[], @"wrapper":WXAvatarPipelineBoxIMP(voidWrapper)},
        @{@"name":@"getImageStatusCode", @"ret":@"i", @"args":@[], @"wrapper":WXAvatarPipelineBoxIMP(intWrapper)}
    ];
    NSMutableArray<NSString *> *results = [NSMutableArray array];
    for (NSDictionary *spec in specs) {
        IMP wrapper = NULL;
        [spec[@"wrapper"] getValue:&wrapper];
        BOOL ok = WXAvatarPipelineInstallOne(cls, spec[@"name"], [spec[@"ret"] UTF8String][0], spec[@"args"], wrapper);
        [results addObject:[NSString stringWithFormat:@"%@：%@", spec[@"name"], ok ? @"观察器已安装/已存在" : @"未安装（方法不存在或 ABI 不匹配）"]];
    }
    return results.copy;
}

@implementation WXRuntime
+ (void)initialize {
    if (self == WXRuntime.class) {
        WXTraceLock = [NSLock new];
        WXTraceOriginals = [NSMutableDictionary dictionary];
        WXTraceRecords = [NSMutableArray array];
        WXTraceMethodCounts = [NSMutableDictionary dictionary];
        WXAvatarTraceRecords = [NSMutableArray array];
        WXAvatarPipelineOriginals = [NSMutableDictionary dictionary];
        WXAvatarPipelineRecords = [NSMutableArray array];
        WXAvatarPipelineCounts = [NSMutableDictionary dictionary];
        WXAvatarPipelineInstallResults = [NSMutableArray array];
        WXAvatar047Originals = [NSMutableDictionary dictionary];
        WXAvatar047Counts = [NSMutableDictionary dictionary];
        WXAvatar047Records = [NSMutableArray array];
        WXAvatar047InstallResults = [NSMutableArray array];
        WXAvatar049Originals = [NSMutableDictionary dictionary];
        WXAvatar049Counts = [NSMutableDictionary dictionary];
        WXAvatar049Records = [NSMutableArray array];
        WXAvatar049InstallResults = [NSMutableArray array];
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


+ (NSString *)startContactAvatarNaturalTrace {
    [WXTraceLock lock];
    if (WXAvatarTraceActive) {
        [WXTraceLock unlock];
        return @"头像自然调用观察已经在运行；请继续操作微信原生通讯录，完成后再停止并复制报告。";
    }
    NSString *reason = nil;
    if (!WXAvatarInstallNaturalCallObserver(&reason)) {
        [WXTraceLock unlock];
        return reason ?: @"头像观察器安装失败；未启动采集。";
    }
    [WXAvatarTraceRecords removeAllObjects];
    WXAvatarTraceSuppressed = 0;
    WXAvatarTraceActive = YES;
    [WXTraceLock unlock];
    return @"已开启 CContact.getContactHeadImage 自然调用观察。现在关闭插件页面，进入微信原生通讯录并上下滚动联系人列表；可打开几位联系人资料页再返回。操作完成后重新打开插件，进入通讯录管理 → 操作 →「停止并复制头像观察报告」。只记录接收对象类和返回对象类型，不读取头像内容或联系人资料。";
}

+ (NSString *)stopContactAvatarNaturalTraceAndReport {
    [WXTraceLock lock];
    WXAvatarTraceActive = NO;
    NSArray<NSString *> *records = [WXAvatarTraceRecords copy];
    NSUInteger suppressed = WXAvatarTraceSuppressed;
    BOOL installed = WXAvatarTraceHookInstalled;
    [WXTraceLock unlock];

    NSMutableString *report = [NSMutableString stringWithFormat:
        @"WXPlugin PATCH044 头像自然调用观察\n状态：已停止（观察 wrapper 仍透明转发原实现；重启微信可彻底清理）\n观察器安装：%@\n安装方式：%@\n目标：CContact.getContactHeadImage\nABI：@16@0:8\n记录数：%lu\n记录上限：%lu\n\n",
        installed ? @"是" : @"否", WXAvatarTraceInstallMode, (unsigned long)records.count, (unsigned long)WXAvatarTraceMaxRecords];
    if (!installed) [report appendString:@"未安装观察器；请检查目标类和方法是否存在。\n"];
    for (NSString *line in records) [report appendFormat:@"%@\n", line];
    if (suppressed) [report appendFormat:@"达到记录上限后省略：%lu 次\n", (unsigned long)suppressed];
    if (records.count == 0) {
        [report appendString:@"未观察到 getContactHeadImage 的自然调用。可能是测试路径未触发该方法，也可能原生头像加载走其他接口；不能据此判断头像不存在。\n"];
    }
    [report appendString:@"\n隐私边界：不记录联系人用户名、昵称、备注、头像 URL、参数值、图片内容或对象 description；不主动调用目标 getter，不下载图片，不修改联系人。"];
    return report;
}


+ (NSString *)startContactAvatarPipelineTrace {
    [WXTraceLock lock];
    BOOL active = WXAvatarPipelineActive;
    [WXTraceLock unlock];
    if (active) return @"头像加载链路观察已经在运行；请继续操作原生通讯录，完成后停止并复制报告。";
    // Do not hold WXTraceLock here: installation helpers use the same lock.
    NSArray<NSString *> *results = WXAvatarPipelineInstall();
    NSUInteger installed = 0;
    for (NSString *line in results) if ([line containsString:@"观察器已安装/已存在"]) installed++;
    if (!installed) return [NSString stringWithFormat:@"未能安装任何 PATCH045 观察器。\n%@", [results componentsJoinedByString:@"\n"]];
    [WXTraceLock lock];
    [WXAvatarPipelineRecords removeAllObjects];
    [WXAvatarPipelineCounts removeAllObjects];
    [WXAvatarPipelineInstallResults removeAllObjects];
    [WXAvatarPipelineInstallResults addObjectsFromArray:results];
    WXAvatarPipelineSuppressed = 0;
    WXAvatarPipelineActive = YES;
    [WXTraceLock unlock];
    return [NSString stringWithFormat:@"PATCH045 头像加载链路观察已开启，安装成功 %lu/5 项。\n请关闭插件页面，进入微信原生通讯录上下滚动列表，并打开几位联系人资料页后返回。完成后重新打开插件，选择“停止并复制头像链路报告”。\n仅记录方法名、接收对象类和返回类型；不记录参数值、头像 URL、联系人信息或图片内容。", (unsigned long)installed];
}
+ (NSString *)stopContactAvatarPipelineTraceAndReport {
    [WXTraceLock lock];
    WXAvatarPipelineActive = NO;
    NSArray<NSString *> *records = [WXAvatarPipelineRecords copy];
    NSDictionary<NSString *, NSNumber *> *counts = [WXAvatarPipelineCounts copy];
    NSArray<NSString *> *installResults = [WXAvatarPipelineInstallResults copy];
    NSUInteger suppressed = WXAvatarPipelineSuppressed;
    NSUInteger installed = WXAvatarPipelineOriginals.count;
    [WXTraceLock unlock];
    NSMutableString *report = [NSMutableString stringWithFormat:
        @"WXPlugin PATCH045 头像加载链路自然调用观察\n状态：已停止（观察 wrapper 仍透明转发原实现；重启微信可彻底清理）\n观察器安装数：%lu/5\n记录数：%lu\n记录上限：%lu\n单方法记录上限：%lu\n\n",
        (unsigned long)installed, (unsigned long)records.count, (unsigned long)WXAvatarPipelineMaxRecords, (unsigned long)WXAvatarPipelineMaxPerMethod];
    [report appendString:@"安装结果：\n"];
    for (NSString *line in installResults) [report appendFormat:@"%@\n", line];
    [report appendString:@"\n各方法自然调用次数（不含参数值）：\n"];
    for (NSString *key in @[@"m_nsHeadImgUrl", @"m_nsHeadHDImgUrl", @"tryHeadImgUrl:", @"saveUserImage", @"getImageStatusCode"])
        [report appendFormat:@"%@：%lu\n", key, (unsigned long)[counts[key] unsignedIntegerValue]];
    [report appendString:@"\n事件记录：\n"];
    for (NSString *line in records) [report appendFormat:@"%@\n", line];
    if (suppressed) [report appendFormat:@"\n达到频率/总量上限后省略：%lu 次\n", (unsigned long)suppressed];
    if (!records.count) [report appendString:@"未观察到上述方法的自然调用。这只说明当前测试路径未触发这些接口，不能据此判断头像不存在。\n"];
    [report appendString:@"\n隐私边界：不读取/记录头像 URL、联系人用户名、昵称、备注、对象参数值、图片内容或对象 description；不主动调用 getter，不下载图片，不修改联系人。"];
    return report;
}


+ (NSString *)startContactAvatarPipelineTrace047 {
    [WXTraceLock lock];
    BOOL active = WXAvatar047Active;
    [WXTraceLock unlock];
    if (active) return @"PATCH047 观察已经在运行；继续正常浏览通讯录，完成后停止并复制报告。";
    NSArray<NSString *> *results = WXAvatar047Install();
    NSUInteger installed = 0;
    for (NSString *line in results) if ([line containsString:@"观察器已安装/已存在"]) installed++;
    if (!installed) return [NSString stringWithFormat:@"PATCH047 未能安装任何观察器。\n%@", [results componentsJoinedByString:@"\n"]];
    [WXTraceLock lock];
    [WXAvatar047Records removeAllObjects];
    [WXAvatar047Counts removeAllObjects];
    [WXAvatar047InstallResults removeAllObjects];
    [WXAvatar047InstallResults addObjectsFromArray:results];
    WXAvatar047Suppressed = 0;
    WXAvatar047Sequence = 0;
    WXAvatar047Active = YES;
    [WXTraceLock unlock];
    return [NSString stringWithFormat:@"PATCH047 头像原生加载链路观察已开启，安装成功 %lu/%lu 项。\n请退出插件页面，进入微信原生通讯录上下滚动，并打开几位联系人资料页；完成后重新打开插件，选择“停止并复制头像链路报告（PATCH047）”。\n只记录调用顺序、方法名、接收对象类及参数对象类型，不读取参数值、头像 URL、联系人信息或图片内容。", (unsigned long)installed, (unsigned long)results.count];
}
+ (NSString *)stopContactAvatarPipelineTrace047AndReport {
    [WXTraceLock lock];
    WXAvatar047Active = NO;
    NSArray<NSString *> *records = [WXAvatar047Records copy];
    NSDictionary<NSString *, NSNumber *> *counts = [WXAvatar047Counts copy];
    NSArray<NSString *> *installResults = [WXAvatar047InstallResults copy];
    NSUInteger suppressed = WXAvatar047Suppressed;
    NSUInteger installed = 0;
    for (NSString *line in installResults) if ([line containsString:@"观察器已安装/已存在"]) installed++;
    [WXTraceLock unlock];

    NSMutableString *report = [NSMutableString stringWithFormat:
        @"WXPlugin PATCH047 头像原生加载链路自然调用观察\n状态：已停止（观察 wrapper 仍透明转发原实现；重启微信可彻底清理）\n观察器安装数：%lu/%lu\n记录数：%lu\n记录上限：%lu\n单方法记录上限：%lu\n\n",
        (unsigned long)installed, (unsigned long)installResults.count, (unsigned long)records.count,
        (unsigned long)WXAvatar047MaxRecords, (unsigned long)WXAvatar047MaxPerMethod];
    [report appendString:@"安装结果：\n"];
    for (NSString *line in installResults) [report appendFormat:@"%@\n", line];
    [report appendString:@"\\n各方法自然调用次数：\\n"];
    for (NSString *line in installResults) {
        NSRange colon = [line rangeOfString:@"："];
        NSString *methodName = colon.location == NSNotFound ? line : [line substringToIndex:colon.location];
        NSString *selectorName = [methodName componentsSeparatedByString:@"."].lastObject ?: methodName;
        [report appendFormat:@"%@：%lu 次\\n", methodName, (unsigned long)[counts[selectorName] unsignedIntegerValue]];
    }
    [report appendString:@"\n事件记录（按自然调用先后排序；不含参数值）：\n"];
    for (NSString *line in records) [report appendFormat:@"%@\n", line];
    if (suppressed) [report appendFormat:@"\n达到单方法/总量上限后省略：%lu 次\n", (unsigned long)suppressed];
    if (!records.count) [report appendString:@"未观察到所选接口的自然调用；这只表示当前测试路径未触发，不能据此判断头像加载链路不存在。\n"];
    [report appendString:@"\n隐私边界：不读取/记录头像 URL、联系人用户名、昵称、备注、对象参数值、图片内容、文件路径或对象 description；不主动调用目标方法，不下载图片，不修改微信行为。"];
    return report;
}


+ (NSString *)startContactAvatarCacheTrace048 {
    [WXTraceLock lock];
    BOOL active = WXAvatar049Active;
    [WXTraceLock unlock];
    if (active) return @"PATCH049 缓存观察已经在运行；继续正常浏览通讯录，完成后停止并复制报告。";

    NSArray<NSString *> *results = WXAvatar049Install();
    NSUInteger installed = 0;
    for (NSString *line in results) if ([line containsString:@"观察器已安装/已存在"]) installed++;
    if (!installed) {
        return [NSString stringWithFormat:@"PATCH049 未能安装任何缓存观察器。\n%@", [results componentsJoinedByString:@"\n"]];
    }

    [WXTraceLock lock];
    [WXAvatar049Records removeAllObjects];
    [WXAvatar049Counts removeAllObjects];
    [WXAvatar049InstallResults removeAllObjects];
    [WXAvatar049InstallResults addObjectsFromArray:results];
    WXAvatar049Suppressed = 0;
    WXAvatar049Sequence = 0;
    WXAvatar049Active = YES;
    [WXTraceLock unlock];

    return [NSString stringWithFormat:
        @"PATCH049 头像缓存读写观察已开启，安装成功 %lu/%lu 项。\n请退出插件页面，正常进入微信原生通讯录滚动，并打开几位联系人资料页；完成后返回插件，选择“停止并复制缓存观察报告（PATCH049）”。\n原实现返回后只记录返回对象的nil/Class，或保存函数BOOL的YES/NO；不读取联系人名、头像 URL、图片数据或参数值。",
        (unsigned long)installed, (unsigned long)results.count];
}

+ (NSString *)stopContactAvatarCacheTrace048AndReport {
    [WXTraceLock lock];
    WXAvatar049Active = NO;
    NSArray<NSString *> *records = [WXAvatar049Records copy];
    NSDictionary<NSString *, NSNumber *> *counts = [WXAvatar049Counts copy];
    NSArray<NSString *> *installResults = [WXAvatar049InstallResults copy];
    NSUInteger suppressed = WXAvatar049Suppressed;
    NSUInteger installed = 0;
    for (NSString *line in installResults) if ([line containsString:@"观察器已安装/已存在"]) installed++;
    [WXTraceLock unlock];

    NSMutableString *report = [NSMutableString stringWithFormat:
        @"WXPlugin PATCH049 头像缓存读写自然调用观察\n状态：已停止（观察 wrapper 仍透明转发原实现；重启微信可彻底清理）\n观察器安装数：%lu/%lu\n记录数：%lu\n记录上限：%lu\n单方法记录上限：%lu\n\n",
        (unsigned long)installed, (unsigned long)installResults.count, (unsigned long)records.count,
        (unsigned long)WXAvatar049MaxRecords, (unsigned long)WXAvatar049MaxPerMethod];
    [report appendString:@"安装结果：\n"];
    for (NSString *line in installResults) [report appendFormat:@"%@\n", line];
    [report appendString:@"\n各方法自然调用次数：\n"];
    for (NSString *line in installResults) {
        NSRange colon = [line rangeOfString:@"："];
        NSString *methodName = colon.location == NSNotFound ? line : [line substringToIndex:colon.location];
        NSString *selectorName = [methodName componentsSeparatedByString:@"."].lastObject ?: methodName;
        [report appendFormat:@"%@：%lu 次\n", methodName, (unsigned long)[counts[selectorName] unsignedIntegerValue]];
    }
    [report appendString:@"\n事件记录（原实现返回后记录；不含参数值或媒体内容）：\n"];
    for (NSString *line in records) [report appendFormat:@"%@\n", line];
    if (suppressed) [report appendFormat:@"\n达到单方法/总量上限后省略：%lu 次\n", (unsigned long)suppressed];
    if (!records.count) [report appendString:@"未观察到缓存读写接口的自然调用；这只表示当前测试路径未触发，不能据此判断缓存接口不存在。\n"];
    [report appendString:@"\n隐私边界：仅记录接收类、方法名、返回对象是否为nil及对象Class，或BOOL的YES/NO；不读取/记录用户名、联系人资料、头像 URL、图片数据、文件路径、对象参数值或对象 description；不主动调用接口、不下载图片、不修改微信行为。"];
    return report;
}

+ (NSArray<NSString *> *)contactAvatarImagePipelineDiagnostics {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    int capacity = objc_getClassList(NULL, 0);
    if (capacity <= 0) return @[@"运行时类列表暂不可用；未执行任何调用或 Hook。"];
    Class *classes = (Class *)calloc((size_t)capacity, sizeof(Class));
    if (!classes) return @[@"无法分配运行时类列表缓冲区；未执行任何调用或 Hook。"];
    int actual = objc_getClassList(classes, capacity);

    NSSet<NSString *> *classTerms = [NSSet setWithArray:@[
        @"image", @"avatar", @"headimg", @"headimage", @"photo",
        @"portrait", @"thumb", @"picture", @"media", @"imageloader",
        @"download", @"resource"
    ]];
    NSSet<NSString *> *methodTerms = [NSSet setWithArray:@[
        @"image", @"avatar", @"head", @"photo", @"thumb", @"portrait",
        @"bitmap", @"decode", @"download", @"fetch", @"load",
        @"cache", @"resource", @"round", @"crop", @"transform",
        @"resize", @"scale", @"contents"
    ]];

    NSMutableArray<NSDictionary *> *candidates = [NSMutableArray array];
    for (int i = 0; i < MIN(actual, capacity); i++) {
        Class cls = classes[i];
        if (!WXTraceClassBelongsToWeChat(cls)) continue;
        const char *rawName = class_getName(cls);
        if (!rawName) continue;
        NSString *className = [NSString stringWithUTF8String:rawName];
        NSString *lower = className.lowercaseString;
        NSInteger priority = 0;
        for (NSString *term in classTerms) {
            if ([lower containsString:term]) {
                priority = 50;
                if ([lower containsString:@"avatar"] || [lower containsString:@"headimg"] ||
                    [lower containsString:@"headimage"]) priority = 100;
                else if ([lower containsString:@"imageloader"] ||
                         [lower containsString:@"imagecache"] ||
                         [lower containsString:@"imagemanager"]) priority = 90;
                else if ([lower containsString:@"image"] || [lower containsString:@"photo"]) priority = 70;
                break;
            }
        }
        if (priority == 0) continue;
        [candidates addObject:@{@"class":[NSValue valueWithPointer:(const void *)cls],
                                @"name":className, @"priority":@(priority)}];
    }
    [candidates sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSComparisonResult rank = [b[@"priority"] compare:a[@"priority"]];
        return rank == NSOrderedSame ? [a[@"name"] compare:b[@"name"]] : rank;
    }];

    NSUInteger emittedClasses = 0, emittedMethods = 0;
    for (NSDictionary *candidate in candidates) {
        if (emittedClasses >= 100 || lines.count >= 1400) break;
        Class cls = (Class)[candidate[@"class"] pointerValue];
        NSString *className = candidate[@"name"];
        [lines addObject:[NSString stringWithFormat:@"候选类：%@ | 优先级=%@", className, candidate[@"priority"]]];
        emittedClasses++;
        for (NSUInteger kind = 0; kind < 2 && lines.count < 1400; kind++) {
            Class methodClass = kind == 0 ? cls : object_getClass(cls);
            unsigned int methodCount = 0;
            Method *methods = class_copyMethodList(methodClass, &methodCount);
            NSMutableArray<NSDictionary *> *methodCandidates = [NSMutableArray array];
            for (unsigned int j = 0; j < methodCount; j++) {
                Method method = methods[j];
                const char *rawSelector = sel_getName(method_getName(method));
                if (!rawSelector) continue;
                NSString *selectorName = [NSString stringWithUTF8String:rawSelector];
                NSString *lower = selectorName.lowercaseString;
                NSInteger priority = 0;
                for (NSString *term in methodTerms) {
                    if ([lower containsString:term]) {
                        priority = 30;
                        if ([lower containsString:@"avatar"] || [lower containsString:@"head"]) priority = 90;
                        else if ([lower containsString:@"download"] || [lower containsString:@"decode"] ||
                                 [lower containsString:@"fetch"]) priority = 80;
                        else if ([lower containsString:@"image"] || [lower containsString:@"photo"]) priority = 70;
                        else if ([lower containsString:@"cache"] || [lower containsString:@"load"]) priority = 50;
                        break;
                    }
                }
                if (!priority) continue;
                [methodCandidates addObject:@{@"method":[NSValue valueWithPointer:(const void *)method],
                                              @"name":selectorName, @"priority":@(priority)}];
            }
            [methodCandidates sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                NSComparisonResult rank = [b[@"priority"] compare:a[@"priority"]];
                return rank == NSOrderedSame ? [a[@"name"] compare:b[@"name"]] : rank;
            }];
            NSUInteger perClass = 0;
            for (NSDictionary *entry in methodCandidates) {
                if (perClass >= 24 || lines.count >= 1400) break;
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
                [lines addObject:[NSString stringWithFormat:@"  %@方法 %@ | ABI=%@ | 返回=%@ | 参数数=%u | 参数类型=[%@]",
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
    [lines insertObject:[NSString stringWithFormat:
        @"WXPlugin PATCH046 头像图片加载接口只读枚举\n微信主程序候选类：%lu；候选方法：%lu；最多100类、每类每种方法24项。仅枚举类名、方法名和 ABI，不调用方法、不安装 Hook。",
        (unsigned long)emittedClasses, (unsigned long)emittedMethods] atIndex:0];
    [lines addObject:@"隐私边界：不读取头像 URL、参数值、联系人资料、图片内容、文件路径或对象 description；不下载图片、不修改微信行为。"];
    [lines addObject:@"说明：这是静态运行时结构清单，不代表这些方法一定在当前通讯录路径中被调用；需结合 PATCH045 的自然调用结果筛选下一轮观察目标。"];
    return lines.copy;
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
