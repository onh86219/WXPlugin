#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
@interface WXRuntime : NSObject
+ (NSArray<NSString *> *)settingsClassDiagnostics;
/// Read-only inventory of loaded message/chat/file-related classes and method ABIs.
+ (NSArray<NSString *> *)messageSendDiagnostics;
/// Starts a bounded, metadata-only trace for stage: 1=text, 2=image, 3=file, 4=forwarded image, 5=forwarded file.
+ (NSString *)startMessageSendTraceForStage:(NSInteger)stage;
/// Stops collection. Installed wrappers remain inactive and forward to original IMPs.
+ (void)stopMessageSendTrace;
/// Returns a bounded report containing method metadata only.
+ (NSString *)messageSendTraceReport;
/// Observes only natural calls to CContact.getContactHeadImage after transparent forwarding.
+ (NSString *)startContactAvatarNaturalTrace;
/// Stops the observer and returns a bounded metadata-only report.
+ (NSString *)stopContactAvatarNaturalTraceAndReport;
+ (NSString *)startContactAvatarPipelineTrace;
+ (NSString *)stopContactAvatarPipelineTraceAndReport;
/// Read-only inventory of WeChat avatar/image pipeline classes and method ABIs.
+ (NSArray<NSString *> *)contactAvatarImagePipelineDiagnostics;
/// PATCH047: observes selected natural avatar view/download callbacks with exact ABI checks.
+ (NSString *)startContactAvatarPipelineTrace047;
+ (NSString *)stopContactAvatarPipelineTrace047AndReport;
/// PATCH049: observes only the ABI-verified avatar cache read/write calls; metadata only.
+ (NSString *)startContactAvatarCacheTrace049;
+ (NSString *)stopContactAvatarCacheTrace049AndReport;
+ (nullable id)serviceNamed:(NSString *)className;
/// Invokes only object-returning methods whose explicit arguments are objects.
+ (nullable id)invokeObject:(nullable id)target selectorName:(NSString *)selectorName arguments:(NSArray *)arguments;
@end
NS_ASSUME_NONNULL_END
