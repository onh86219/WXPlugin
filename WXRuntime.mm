#import "WXRuntime.h"
#import <objc/message.h>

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

@implementation WXRuntime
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
