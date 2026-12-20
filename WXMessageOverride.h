#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, WXMessageOverrideStoreStatus) {
    WXMessageOverrideStoreStatusLoaded = 0,
    WXMessageOverrideStoreStatusNotFound,
    WXMessageOverrideStoreStatusReadError,
    WXMessageOverrideStoreStatusDecodeError,
};

/// A revision stores the previous display override. Original WeChat text is stored separately and never mutated.
@interface WXMessageOverrideRevision : NSObject <NSSecureCoding>
@property(nonatomic, copy) NSString *text;
@property(nonatomic, copy) NSDate *editedAt;
@end

/// This record is only metadata until a verified WeChat UI adapter supplies stable identifiers.
@interface WXMessageOverrideRecord : NSObject <NSSecureCoding>
@property(nonatomic, copy) NSString *conversationID;
@property(nonatomic, copy) NSString *messageID;
@property(nonatomic, copy) NSString *originalText;
@property(nonatomic, copy) NSString *overrideText;
@property(nonatomic, copy) NSDate *capturedAt;
@property(nonatomic, copy) NSDate *updatedAt;
@property(nonatomic) BOOL enabled;
@property(nonatomic, copy) NSArray<WXMessageOverrideRevision *> *revisions;
@end

@interface WXMessageOverrideStore : NSObject
/// Process-wide store for the canonical plugin-local archive; prevents duplicate in-process stores for this file.
+ (instancetype)sharedStore;
@property(nonatomic, readonly) WXMessageOverrideStoreStatus status;
@property(nonatomic, copy, readonly) NSArray<WXMessageOverrideRecord *> *records;
- (instancetype)initWithStoragePath:(NSString *)path;
/// Requires both stable identifiers and an explicit original-text snapshot. No fuzzy matching is performed.
- (BOOL)saveOverrideForConversationID:(NSString *)conversationID messageID:(NSString *)messageID originalText:(NSString *)originalText overrideText:(NSString *)overrideText error:(NSError **)error;
- (BOOL)setOverrideEnabled:(BOOL)enabled conversationID:(NSString *)conversationID messageID:(NSString *)messageID error:(NSError **)error;
/// Disables the override and switches the stored display text back to the original snapshot; history is retained.
- (BOOL)restoreOriginalForConversationID:(NSString *)conversationID messageID:(NSString *)messageID error:(NSError **)error;
- (void)reload;
@end

/// Management/testing UI. It does not hook or alter the WeChat chat bubble.
@interface WXMessageOverrideViewController : UITableViewController
- (instancetype)initWithStore:(WXMessageOverrideStore *)store;
@end

NS_ASSUME_NONNULL_END
