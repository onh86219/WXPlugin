#import "WXTags.h"
#import "WXRuntime.h"
#import <objc/message.h>
#import <stdint.h>
#import <CoreFoundation/CoreFoundation.h>
#import <math.h>

@implementation WXTags

+ (id)rawTagIDsForUserName:(NSString *)userName {
    if (userName.length == 0) return nil;
    id mgr = [WXRuntime serviceNamed:@"CContactMgr"];
    return [WXRuntime invokeObject:mgr selectorName:@"getArrContactTagIDWithUserName:" arguments:@[userName]];
}

+ (BOOL)isValidNumericTagID:(id)candidate {
    if (![candidate isKindOfClass:NSNumber.class]) return NO;
    // CFBoolean is an NSNumber subclass; YES/NO must not become tag IDs 1/0.
    if (CFGetTypeID((__bridge CFTypeRef)candidate) == CFBooleanGetTypeID()) return NO;
    if (CFNumberIsFloatType((__bridge CFNumberRef)candidate)) return NO;
    // NSNumber exposes doubleValue (not longDoubleValue). All uint32_t values
    // are represented exactly by IEEE-754 double, so this range check is safe.
    double value = [(NSNumber *)candidate doubleValue];
    return isfinite(value) && value >= 0.0 && value <= (double)UINT32_MAX;
}

+ (NSArray<NSNumber *> *)mergedNumericTagIDs:(NSArray *)existing with:(NSArray *)additional {
    // Treat absent collections as empty. A nil second array previously caused
    // arrayByAddingObjectsFromArray: to raise an exception.
    NSArray *left = [existing isKindOfClass:NSArray.class] ? existing : @[];
    NSArray *right = [additional isKindOfClass:NSArray.class] ? additional : @[];
    NSMutableArray<NSNumber *> *result = [NSMutableArray array];
    NSMutableSet<NSNumber *> *seen = [NSMutableSet set];
    for (id candidate in [left arrayByAddingObjectsFromArray:right]) {
        if (![self isValidNumericTagID:candidate]) continue;
        uint32_t value = (uint32_t)[(NSNumber *)candidate unsignedLongLongValue];
        NSNumber *number = @(value);
        if (![seen containsObject:number]) {
            [seen addObject:number];
            [result addObject:number];
        }
    }
    return result.copy;
}

+ (BOOL)applyTagIDs:(NSArray<NSNumber *> *)tagIDs toContact:(id)contact confirmed:(BOOL)confirmed {
    // Deliberately fail closed. The selector's Objective-C encoding only proves
    // that labelIDList is an object; it does not prove NSArray<NSNumber *> is
    // the required representation. Static analysis found CContact's backing
    // label-ID list is NSString-like, so passing an NSArray here is unsafe.
    (void)tagIDs;
    (void)contact;
    (void)confirmed;
    return NO;
}

+ (BOOL)writeTagIDs:(NSArray<NSNumber *> *)tagIDs forUserName:(NSString *)userName confirmed:(BOOL)confirmed {
    // Fail closed until a live 8.0.81 process confirms the concrete object
    // representation and side effects expected by this relation-write method.
    // The Objective-C type encoding only reports generic object arguments.
    (void)tagIDs;
    (void)userName;
    (void)confirmed;
    return NO;
}
@end
