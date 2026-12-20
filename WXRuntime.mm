#import "WXRuntime.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import <stdlib.h>

static const char *WXSkipTypeQualifiers(const char *type) {
    if (!type) return "";
    while (*type == 'r' || *type == 'n' || *type == 'N' ||
           *type == 'o' || *type == 'O' || *type == 'R' || *type == 'V') {
        type++;
    }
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

@implementation WXRuntime

+ (NSArray<NSString *> *)settingsClassDiagnostics {
    // Diagnostic only: enumerate already-loaded Objective-C classes and their
    // instance method signatures. Never invoke candidate WeChat methods here.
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
        if (![lowerName containsString:@"setting"] &&
            ![lowerName containsString:@"config"]) continue;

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
            free(types);
            emittedMethods++;
        }
        free(methods);
        if (emittedMethods == 0) [lines addObject:@"  未发现该类直接声明的实例方法。"];
    }
    free(classes);

    if (matchedClasses == 0) {
        [lines addObject:@"未发现类名包含 Setting 或 Config 的已加载类；这不代表微信没有设置页，相关类可能尚未加载或命名不同。"];
    } else if (matchedClasses == 80) {
        [lines addObject:@"候选类达到 80 个上限，结果已截断。"];
    }
    [lines insertObject:@"只枚举已加载类及其直接声明的实例方法；不会调用方法、安装 Hook 或修改微信行为。" atIndex:0];
    return [lines copy];
}

+ (NSArray<NSString *> *)messageSendDiagnostics {
    // Strictly read-only inventory: no candidate method is invoked and no
    // message/contact content, usernames, paths, or runtime object values are read.
    int capacity = objc_getClassList(NULL, 0);
    if (capacity <= 0) return @[@"运行时类列表暂不可用。"];
    Class *classes = (Class *)calloc((size_t)capacity, sizeof(Class));
    if (!classes) return @[@"无法分配运行时诊断缓冲区。"];

    int actual = objc_getClassList(classes, capacity);
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    NSUInteger matchedClasses = 0;
    NSUInteger emittedMethods = 0;
    const NSUInteger classLimit = 160;
    const NSUInteger methodLimit = 24;
    const NSUInteger lineLimit = 1400;
    NSSet<NSString *> *classTerms = [NSSet setWithArray:@[@"message", @"msg", @"chat", @"send", @"media", @"file", @"upload", @"session", @"conversation"]];
    NSSet<NSString *> *methodTerms = [NSSet setWithArray:@[@"send", @"addmsg", @"message", @"upload", @"attach", @"file", @"forward", @"enqueue", @"prepare", @"transfer"]];

    for (int i = 0; i < MIN(actual, capacity) && matchedClasses < classLimit && lines.count < lineLimit; i++) {
        Class cls = classes[i];
        const char *rawName = class_getName(cls);
        if (!rawName) continue;
        NSString *className = [NSString stringWithUTF8String:rawName];
        NSString *lowerClass = className.lowercaseString;
        BOOL classMatches = NO;
        for (NSString *term in classTerms) {
            if ([lowerClass containsString:term]) { classMatches = YES; break; }
        }
        if (!classMatches) continue;

        matchedClasses++;
        [lines addObject:[NSString stringWithFormat:@"类：%@", className]];
        // Include both instance and class methods, but report signatures only.
        for (NSUInteger kind = 0; kind < 2 && lines.count < lineLimit; kind++) {
            Class methodClass = kind == 0 ? cls : object_getClass(cls);
            unsigned int count = 0;
            Method *methods = class_copyMethodList(methodClass, &count);
            NSUInteger classMethodCount = 0;
            for (unsigned int j = 0; j < count && classMethodCount < methodLimit && lines.count < lineLimit; j++) {
                SEL selector = method_getName(methods[j]);
                const char *rawSelector = sel_getName(selector);
                if (!rawSelector) continue;
                NSString *selectorName = [NSString stringWithUTF8String:rawSelector];
                NSString *lowerSelector = selectorName.lowercaseString;
                BOOL methodMatches = NO;
                for (NSString *term in methodTerms) {
                    if ([lowerSelector containsString:term]) { methodMatches = YES; break; }
                }
                if (!methodMatches) continue;
                const char *encoding = method_getTypeEncoding(methods[j]);
                [lines addObject:[NSString stringWithFormat:@"  %@方法 %@ | ABI=%@",
                    kind == 0 ? @"实例" : @"类",
                    selectorName,
                    encoding ? [NSString stringWithUTF8String:encoding] : @"?"]];
                classMethodCount++;
                emittedMethods++;
            }
            free(methods);
        }
    }
    free(classes);
    [lines insertObject:[NSString stringWithFormat:
        @"只读诊断完成：匹配类 %lu 个、匹配方法 %lu 个。只枚举已加载类的类名、方法名和 Objective-C ABI；不会调用方法、创建消息、上传文件或读取任何联系人/消息内容。结果受 %lu 类、每类每种方法 %lu 条及总行数 %lu 的上限约束。",
        (unsigned long)matchedClasses, (unsigned long)emittedMethods,
        (unsigned long)classLimit, (unsigned long)methodLimit, (unsigned long)lineLimit] atIndex:0];
    return [lines copy];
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
        // A Class argument is encoded as '#'; do not pass it through the generic
        // object bridge, which intentionally accepts only '@' arguments.
        if (!serviceClass || !WXMethodReturnsObjectWithArgumentTypes(center, getServiceSel, @[@"#"])) return nil;
        return ((id (*)(id, SEL, Class))objc_msgSend)(center, getServiceSel, serviceClass);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

+ (id)invokeObject:(id)target selectorName:(NSString *)selectorName arguments:(NSArray *)arguments {
    if (!target || !selectorName.length || ![arguments isKindOfClass:NSArray.class]) return nil;
    SEL selector = NSSelectorFromString(selectorName);
    if (![target respondsToSelector:selector]) return nil;
    NSMethodSignature *sig = [target methodSignatureForSelector:selector];
    if (!sig || sig.numberOfArguments != arguments.count + 2) return nil;

    const char *returnType = WXSkipTypeQualifiers(sig.methodReturnType);
    if (*returnType != '@') return nil;

    for (NSUInteger i = 0; i < arguments.count; i++) {
        const char *argType = WXSkipTypeQualifiers([sig getArgumentTypeAtIndex:i + 2]);
        if (*argType != '@') return nil;
    }

    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
    inv.target = target;
    inv.selector = selector;
    for (NSUInteger i = 0; i < arguments.count; i++) {
        id value = arguments[i] == NSNull.null ? nil : arguments[i];
        [inv setArgument:&value atIndex:i + 2];
    }
    [inv retainArguments];
    @try {
        [inv invoke];
        __unsafe_unretained id result = nil;
        [inv getReturnValue:&result];
        return result;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}
@end
