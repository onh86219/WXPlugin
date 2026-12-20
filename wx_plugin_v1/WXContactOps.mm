#import "WXContactOps.h"
#import "WXRuntime.h"
#import <objc/runtime.h>

@implementation WXContactOps
+ (BOOL)requestRemarkChangeForUserName:(NSString *)userName
                                remark:(NSString *)remark
                         userConfirmed:(BOOL)userConfirmed
                            rawResult:(uint32_t *)rawResult {
    if (rawResult) *rawResult = 0;
    if (!userConfirmed || userName.length == 0 || !remark) return NO;

    id mgr = [WXRuntime serviceNamed:@"CContactMgr"];
    SEL sel = NSSelectorFromString(@"startModifyContactUserName:remark:");
    if (!mgr || ![mgr respondsToSelector:sel]) return NO;

    NSMethodSignature *sig = [mgr methodSignatureForSelector:sel];
    if (!sig || sig.numberOfArguments != 4) return NO;
    const char *ret = sig.methodReturnType;
    while (*ret == 'r' || *ret == 'n' || *ret == 'N' || *ret == 'o' || *ret == 'O' || *ret == 'R' || *ret == 'V') ret++;
    if (*ret != 'I') return NO; // verified encoding: I32@0:8@16@24
    for (NSUInteger i = 2; i < 4; i++) {
        const char *arg = [sig getArgumentTypeAtIndex:i];
        while (*arg == 'r' || *arg == 'n' || *arg == 'N' || *arg == 'o' || *arg == 'O' || *arg == 'R' || *arg == 'V') arg++;
        if (*arg != '@') return NO;
    }

    NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
    inv.target = mgr;
    inv.selector = sel;
    id u = userName;
    id r = remark;
    [inv setArgument:&u atIndex:2];
    [inv setArgument:&r atIndex:3];
    [inv retainArguments];
    [inv invoke];
    uint32_t result = 0;
    [inv getReturnValue:&result];
    if (rawResult) *rawResult = result;
    return YES; // invocation completed; this is not proof the server accepted the change.
}

+ (BOOL)deleteInterfaceAvailable {
    id mgr = [WXRuntime serviceNamed:@"CContactMgr"];
    SEL sel = NSSelectorFromString(@"deleteContact:listType:andScene:sync:local:");
    if (!mgr || ![mgr respondsToSelector:sel]) return NO;
    NSMethodSignature *sig = [mgr methodSignatureForSelector:sel];
    if (!sig || sig.numberOfArguments != 7) return NO;
    const char *ret = sig.methodReturnType;
    while (*ret == 'r' || *ret == 'n' || *ret == 'N' || *ret == 'o' || *ret == 'O' || *ret == 'R' || *ret == 'V') ret++;
    return *ret == 'B'; // BOOL; enum meanings for listType/scene remain unverified.
}
@end
