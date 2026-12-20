#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
@interface WXRuntime : NSObject
+ (NSArray<NSString *> *)settingsClassDiagnostics;
+ (nullable id)serviceNamed:(NSString *)className;
/// Invokes only object-returning methods whose explicit arguments are objects.
/// Primitive/bool/struct methods must get dedicated typed wrappers.
+ (nullable id)invokeObject:(nullable id)target selectorName:(NSString *)selectorName arguments:(NSArray *)arguments;
@end
NS_ASSUME_NONNULL_END
