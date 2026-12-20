#import "WXBatchPlan.h"

static NSUInteger const WXMaxScheduledRecipients = 500;

@implementation WXBatchPlan
+ (BOOL)supportsSecureCoding { return YES; }

+ (NSArray<NSString *> *)uniqueUserNamesFromGroups:(NSArray<NSArray *> *)groups {
    NSMutableOrderedSet<NSString *> *ordered = [NSMutableOrderedSet orderedSet];
    for (id group in groups) {
        if (![group isKindOfClass:NSArray.class]) continue;
        for (id value in (NSArray *)group) {
            if (![value isKindOfClass:NSString.class]) continue;
            NSString *name = [(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (name.length) [ordered addObject:name];
        }
    }
    return ordered.array;
}

+ (BOOL)validateScheduledRecipientCount:(NSUInteger)count error:(NSString **)error {
    if (count == 0) {
        if (error) *error = @"至少选择一位联系人。";
        return NO;
    }
    if (count > WXMaxScheduledRecipients) {
        if (error) *error = [NSString stringWithFormat:@"单个任务最多允许 %lu 位联系人，当前为 %lu 位。", (unsigned long)WXMaxScheduledRecipients, (unsigned long)count];
        return NO;
    }
    if (error) *error = nil;
    return YES;
}

+ (instancetype)planWithUserNames:(NSArray *)userNames operation:(NSString *)operation {
    WXBatchPlan *plan = [WXBatchPlan new];
    NSArray *normalized = [self uniqueUserNamesFromGroups:@[([userNames isKindOfClass:NSArray.class] ? userNames : @[])]];
    plan->_userNames = [normalized copy];
    plan->_operation = [operation isKindOfClass:NSString.class] && operation.length ? [operation copy] : @"未指定操作";
    NSString *error = nil;
    BOOL countOK = [self validateScheduledRecipientCount:normalized.count error:&error];
    if (!normalized.count) error = @"联系人名单为空或包含无效用户名。";
    plan->_valid = countOK;
    plan->_validationError = error;
    return plan;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:self.userNames forKey:@"userNames"];
    [coder encodeObject:self.operation forKey:@"operation"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSArray *names = [coder decodeObjectOfClasses:[NSSet setWithObjects:NSArray.class, NSString.class, nil] forKey:@"userNames"] ?: @[];
    NSString *operation = [coder decodeObjectOfClass:NSString.class forKey:@"operation"] ?: @"未指定操作";
    return [WXBatchPlan planWithUserNames:names operation:operation];
}
@end
