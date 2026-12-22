#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
@interface WXTextSendTest : NSObject
/// YES means the local void method returned without an Objective-C exception, not server delivery.
+ (BOOL)sendText:(NSString *)messageText toUserName:(NSString *)userName error:(NSError * _Nullable * _Nullable)error;
@end
NS_ASSUME_NONNULL_END
