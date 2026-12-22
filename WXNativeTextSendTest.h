#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
@interface WXNativeTextSendTest : NSObject
/// Calls WeChat's native CMessageMgr AddMsg path once.
/// YES means only that the local void method returned without an Objective-C exception.
+ (BOOL)sendText:(NSString *)messageText
      toUserName:(NSString *)userName
           error:(NSError * _Nullable * _Nullable)error;
@end
NS_ASSUME_NONNULL_END
