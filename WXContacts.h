#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
@interface WXContacts : NSObject
+ (nullable id)allContactUserNamesRaw;
+ (nullable id)contactForUserName:(NSString *)userName;
+ (NSDictionary<NSString *, NSString *> *)contactDisplayInfoForUserName:(NSString *)userName;
+ (nullable id)allLabelsRaw;
+ (nullable id)labelsForContact:(NSString *)userName;
+ (nullable id)contactsForLabel:(id)label;
@end
NS_ASSUME_NONNULL_END
