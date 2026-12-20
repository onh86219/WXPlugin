#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
@interface WXTagsViewController : UITableViewController
@end
/// Present only from a verified, visible WeChat controller after explicit user action.
FOUNDATION_EXPORT void WXPresentTagsFromViewController(UIViewController *presenter);
NS_ASSUME_NONNULL_END
