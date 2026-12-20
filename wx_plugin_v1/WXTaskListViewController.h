#import <UIKit/UIKit.h>
#import "WXTasks.h"

NS_ASSUME_NONNULL_BEGIN
/// Local task-management UI. It only edits local task state; it does not send messages.
@interface WXTaskListViewController : UITableViewController
- (instancetype)initWithTaskStore:(WXTaskStore *)store;
@end

/// Presents the task list from an already-validated host view controller.
/// The caller must choose a safe, user-initiated WeChat entry point.
FOUNDATION_EXPORT void WXPresentTaskListFromViewController(UIViewController *presenter,
                                                           WXTaskStore *store);
NS_ASSUME_NONNULL_END
