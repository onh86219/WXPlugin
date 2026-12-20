#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
/// Returns the raw object supplied by WeChat. The concrete collection class
/// has not yet been confirmed on a live 8.0.81 process.
@interface WXContacts : NSObject
+ (nullable id)allContactUserNamesRaw;
+ (nullable id)contactForUserName:(NSString *)userName;
/// Reads only known zero-argument object getters and returns values verified as NSString.
+ (NSDictionary<NSString *, NSString *> *)contactDisplayInfoForUserName:(NSString *)userName;
+ (nullable id)allLabelsRaw;
/// Describes whether the label service and its object-returning selector are available.
+ (NSString *)labelReadCapabilityDiagnostic;
/// Reports runtime availability and Objective-C type encodings without invoking write methods.
+ (NSArray<NSString *> *)tagRuntimeDiagnostics;
/// Read-only runtime inspection of the contact cache and one sample CContact object.
+ (NSArray<NSString *> *)contactRuntimeDiagnostics;
/// Read-only enumeration of avatar-related contact fields and runtime image/avatar APIs.
+ (NSArray<NSString *> *)contactAvatarRuntimeDiagnostics;
/// Fail-closed placeholders: return nil until the concrete object argument contract is verified.
+ (nullable id)labelsForContact:(NSString *)userName;
/// Fail-closed placeholder: does not invoke getContactsForLabel: while label object semantics are unknown.
+ (nullable id)contactsForLabel:(id)label;
@end
NS_ASSUME_NONNULL_END
