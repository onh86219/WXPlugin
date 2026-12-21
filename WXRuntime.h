#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
@interface WXRuntime : NSObject
+ (nullable id)serviceNamed:(NSString *)className;
/// Invokes only object-returning methods whose explicit arguments are objects.
+ (nullable id)invokeObject:(nullable id)target selectorName:(NSString *)selectorName arguments:(NSArray *)arguments;
@end
NS_ASSUME_NONNULL_END
