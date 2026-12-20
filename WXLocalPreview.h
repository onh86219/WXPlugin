#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, WXLocalPreviewLoadState) {
    WXLocalPreviewLoadStateNotLoaded = 0,
    WXLocalPreviewLoadStateNotFound,
    WXLocalPreviewLoadStateLoaded,
    WXLocalPreviewLoadStateReadError,
    WXLocalPreviewLoadStateDecodeError,
    WXLocalPreviewLoadStateUnavailable,
};

/// A local-only test record. It is never inserted into WeChat's message database.
@interface WXLocalPreviewRecord : NSObject <NSSecureCoding, NSCopying>
@property(nonatomic, copy) NSString *recordID;
@property(nonatomic, copy) NSString *userName;
@property(nonatomic, copy) NSString *text;
@property(nonatomic, copy) NSDate *createdAt;
@property(nonatomic, copy) NSString *originLabel;
@end

@interface WXLocalPreviewStore : NSObject
+ (instancetype)sharedStore;
@property(nonatomic, copy, readonly) NSArray<WXLocalPreviewRecord *> *records;
@property(nonatomic, assign, readonly) WXLocalPreviewLoadState loadState;
- (BOOL)addRecordForUser:(NSString *)userName text:(NSString *)text error:(NSError **)error;
- (BOOL)removeRecordAtIndex:(NSUInteger)index error:(NSError **)error;
- (BOOL)removeRecordWithID:(NSString *)recordID error:(NSError **)error;
/// Reloads the archive. Existing but unreadable/invalid archives lock writes until a successful reload.
- (void)reload;
@end

@interface WXLocalPreviewViewController : UITableViewController
- (instancetype)initWithStore:(WXLocalPreviewStore *)store;
@end

/// Present from a verified visible host controller after explicit user action.
FOUNDATION_EXPORT void WXPresentLocalPreviewFromViewController(UIViewController *presenter);
NS_ASSUME_NONNULL_END
