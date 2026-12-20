#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
@interface WXTags : NSObject
/// Returns the original object from CContactMgr; its concrete class is not assumed.
+ (nullable id)rawTagIDsForUserName:(NSString *)userName;
/// Pure helper: merges two arrays of numeric tag IDs, preserving order and removing duplicates.
+ (NSArray<NSNumber *> *)mergedNumericTagIDs:(NSArray *)existing with:(NSArray *)additional;
/// Explicit write wrapper. Caller must obtain user confirmation and supply a verified CContact object.
+ (BOOL)applyTagIDs:(NSArray<NSNumber *> *)tagIDs toContact:(id)contact confirmed:(BOOL)confirmed;
/// Explicit relation-write wrapper. Caller must obtain user confirmation.
+ (BOOL)writeTagIDs:(NSArray<NSNumber *> *)tagIDs forUserName:(NSString *)userName confirmed:(BOOL)confirmed;
@end
NS_ASSUME_NONNULL_END
