#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
/// A side-effect-free batch plan. It never calls WeChat mutation APIs.
@interface WXBatchPlan : NSObject <NSSecureCoding>
@property (nonatomic, copy, readonly) NSArray<NSString *> *userNames;
@property (nonatomic, copy, readonly) NSString *operation;
@property (nonatomic, assign, readonly, getter=isValid) BOOL valid;
@property (nonatomic, copy, readonly, nullable) NSString *validationError;
+ (instancetype)planWithUserNames:(NSArray *)userNames
                        operation:(NSString *)operation;
/// Combines selected users from multiple tag result sets, preserving first-seen order.
+ (NSArray<NSString *> *)uniqueUserNamesFromGroups:(NSArray<NSArray *> *)groups;
/// Enforces the product limit for a scheduled task.
+ (BOOL)validateScheduledRecipientCount:(NSUInteger)count error:(NSString * _Nullable * _Nullable)error;
@end
NS_ASSUME_NONNULL_END
