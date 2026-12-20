#import <UIKit/UIKit.h>
#import "WXTasks.h"
NS_ASSUME_NONNULL_BEGIN
@interface WXContactsViewController : UITableViewController
- (instancetype)initWithTaskStore:(WXTaskStore * _Nullable)store;
@end
/// Present from a verified, visible WeChat controller after the user taps the plugin entry.
FOUNDATION_EXPORT void WXPresentContactsFromViewController(UIViewController *presenter);
NS_ASSUME_NONNULL_END
