#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
@interface WXContactOps : NSObject
/// Calls WeChat's existing remark-change request after explicit user confirmation.
/// Return value is the raw uint32_t result; its enum semantics are not yet mapped.
+ (BOOL)requestRemarkChangeForUserName:(NSString *)userName
                                remark:(NSString *)remark
                         userConfirmed:(BOOL)userConfirmed
                            rawResult:(uint32_t * _Nullable)rawResult;
/// Reports whether the target runtime exposes the exact delete selector/signature.
/// This is introspection only; it does not delete anyone.
+ (BOOL)deleteInterfaceAvailable;
@end
NS_ASSUME_NONNULL_END
