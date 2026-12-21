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