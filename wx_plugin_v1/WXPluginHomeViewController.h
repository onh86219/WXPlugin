#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
/// Unified plugin navigation. Present only from a verified, visible WeChat controller
/// after an explicit user action; this class does not discover or hijack host windows.
@interface WXPluginHomeViewController : UITableViewController
@end

FOUNDATION_EXPORT void WXPresentPluginHomeFromViewController(UIViewController *presenter);
NS_ASSUME_NONNULL_END
