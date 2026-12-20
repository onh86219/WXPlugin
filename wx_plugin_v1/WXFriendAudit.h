#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, WXFriendAuditStatus) {
    WXFriendAuditStatusUnreviewed = 0,
    WXFriendAuditStatusAppearsNormal = 1,
    WXFriendAuditStatusNeedsReview = 2,
    WXFriendAuditStatusPossiblyUnavailable = 3,
};

/// A user-reviewed record. Status is an observation, never a definitive
/// statement that someone deleted or blocked the account.
@interface WXFriendAuditRecord : NSObject <NSSecureCoding>
@property(nonatomic, copy) NSString *userName;
@property(nonatomic, copy) NSString *displayName;
@property(nonatomic, copy) NSString *evidenceNote;
@property(nonatomic, copy) NSDate *updatedAt;
@property(nonatomic) WXFriendAuditStatus status;
@property(nonatomic, getter=isExcluded) BOOL excluded;
@end

@interface WXFriendAuditStore : NSObject
+ (instancetype)sharedStore;
@property(nonatomic, copy, readonly) NSArray<WXFriendAuditRecord *> *records;
/// YES when the archive was loaded successfully or does not exist yet. NO means reads/writes are unsafe.
@property(nonatomic, readonly, getter=isAvailable) BOOL available;
- (BOOL)upsertRecord:(WXFriendAuditRecord *)record error:(NSError **)error;
- (BOOL)removeRecordForUserName:(NSString *)userName error:(NSError **)error;
- (BOOL)setStatus:(WXFriendAuditStatus)status forUserName:(NSString *)userName error:(NSError **)error;
- (BOOL)setExcluded:(BOOL)excluded forUserName:(NSString *)userName error:(NSError **)error;
- (void)reload;
@end

@interface WXFriendAuditViewController : UITableViewController
- (instancetype)initWithStore:(WXFriendAuditStore *)store;
@end

NS_ASSUME_NONNULL_END
