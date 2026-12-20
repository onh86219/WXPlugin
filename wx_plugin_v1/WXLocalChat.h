#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, WXLocalChatDirection) {
    WXLocalChatDirectionIncoming = 0,
    WXLocalChatDirectionOutgoing = 1,
};

typedef NS_ENUM(NSInteger, WXLocalChatStoreStatus) {
    WXLocalChatStoreStatusLoaded = 0,
    WXLocalChatStoreStatusNotFound,
    WXLocalChatStoreStatusReadError,
    WXLocalChatStoreStatusDecodeError,
};

/// Every object in this module is plugin-local test data, never a WeChat message.
@interface WXLocalChatRevision : NSObject <NSSecureCoding>
@property(nonatomic, copy) NSString *text;
@property(nonatomic, copy) NSDate *editedAt;
@end

@interface WXLocalChatMessage : NSObject <NSSecureCoding>
@property(nonatomic, copy) NSString *messageID;
@property(nonatomic, copy) NSString *text;
@property(nonatomic, copy) NSDate *createdAt;
@property(nonatomic) WXLocalChatDirection direction;
@property(nonatomic) BOOL deleted;
@property(nonatomic, copy) NSArray<WXLocalChatRevision *> *revisions;
@end

@interface WXLocalChatConversation : NSObject <NSSecureCoding>
@property(nonatomic, copy) NSString *conversationID;
@property(nonatomic, copy) NSString *userName;
@property(nonatomic) BOOL enabled;
@property(nonatomic, copy) NSArray<WXLocalChatMessage *> *messages;
@end

@interface WXLocalChatStore : NSObject
/// Process-wide store for the canonical plugin-local archive; prevents duplicate in-process stores for this file.
+ (instancetype)sharedStore;
@property(nonatomic, readonly) WXLocalChatStoreStatus status;
@property(nonatomic, readonly, getter=isGloballyEnabled) BOOL globallyEnabled;
@property(nonatomic, copy, readonly) NSArray<WXLocalChatConversation *> *conversations;
- (instancetype)initWithStoragePath:(NSString *)path;
- (BOOL)addConversationForUser:(NSString *)userName error:(NSError **)error;
- (BOOL)addMessageForConversationID:(NSString *)conversationID text:(NSString *)text direction:(WXLocalChatDirection)direction error:(NSError **)error;
- (BOOL)editMessageID:(NSString *)messageID conversationID:(NSString *)conversationID newText:(NSString *)newText error:(NSError **)error;
- (BOOL)setMessageID:(NSString *)messageID conversationID:(NSString *)conversationID deleted:(BOOL)deleted error:(NSError **)error;
- (BOOL)setConversationID:(NSString *)conversationID enabled:(BOOL)enabled error:(NSError **)error;
- (BOOL)setGloballyEnabled:(BOOL)enabled error:(NSError **)error;
- (void)reload;
@end

@interface WXLocalChatListViewController : UITableViewController
- (instancetype)initWithStore:(WXLocalChatStore *)store;
@end

FOUNDATION_EXPORT void WXPresentLocalChatFromViewController(UIViewController *presenter);
NS_ASSUME_NONNULL_END
