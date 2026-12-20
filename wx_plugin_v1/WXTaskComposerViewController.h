#import <UIKit/UIKit.h>
#import "WXTasks.h"
NS_ASSUME_NONNULL_BEGIN
@interface WXTaskComposerViewController : UIViewController
- (instancetype)initWithTaskStore:(WXTaskStore *)store userNames:(NSArray<NSString *> *)userNames;
@end
NS_ASSUME_NONNULL_END
