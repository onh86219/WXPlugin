#import <UIKit/UIKit.h>
#import "WXTasks.h"
NS_ASSUME_NONNULL_BEGIN
@interface WXTaskComposerViewController : UIViewController
- (instancetype)initWithTaskStore:(WXTaskStore *)store userNames:(NSArray<NSString *> *)userNames;
- (instancetype)initWithTaskStore:(WXTaskStore *)store editingTask:(WXTaskPlan *)task;
@end
NS_ASSUME_NONNULL_END
