#import "WXTaskListViewController.h"
#import "WXTaskComposerViewController.h"

@interface WXTaskListViewController ()
@property(nonatomic, strong) WXTaskStore *store;
@property(nonatomic, copy) NSArray<WXTaskPlan *> *tasks;
@property(nonatomic, strong) NSDateFormatter *dateFormatter;
@end

@implementation WXTaskListViewController
- (instancetype)initWithTaskStore:(WXTaskStore *)store {
    if (!store) return nil;
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _store = store;
        _dateFormatter = [NSDateFormatter new];
        _dateFormatter.locale = [NSLocale currentLocale];
        _dateFormatter.dateStyle = NSDateFormatterMediumStyle;
        _dateFormatter.timeStyle = NSDateFormatterShortStyle;
        self.title = @"定时任务";
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"任务" image:nil tag:1];
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(reloadTasks)];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 88;
    [self reloadTasks];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self reloadTasks]; }
- (void)reloadTasks {
    // This is a foreground-only local review transition. It never sends messages
    // and does not claim that a task has executed; overdue items become reviewable
    // when the user opens or refreshes the task list.
    NSError *dueError = nil;
    [self.store markDueTasksForReviewAtDate:NSDate.date error:&dueError];
    NSError *error = dueError;
    NSArray<WXTaskPlan *> *loaded = error ? nil : [self.store loadTasks:&error];
    if (loaded) self.tasks = loaded;
    [self.tableView reloadData];
    if (error) [self showError:error.localizedDescription];
}
- (NSString *)stateText:(WXTaskState)state {
    switch (state) {
        case WXTaskStateDraft: return @"草稿";
        case WXTaskStateScheduled: return @"已排期";
        case WXTaskStatePaused: return @"已暂停";
        case WXTaskStateReadyForReview: return @"待人工确认";
        case WXTaskStateRunning: return @"本地处理中";
        case WXTaskStateSucceeded: return @"本地流程完成";
        case WXTaskStateFailed: return @"本地流程失败";
        case WXTaskStateCancelled: return @"已取消";
    }
    return @"未知";
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.tasks.count; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *reuse = @"WXTaskCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
    WXTaskPlan *task = self.tasks[indexPath.row];
    NSString *fireDateText = task.plannedFireDate ? [self.dateFormatter stringFromDate:task.plannedFireDate] : @"尚未排期";
    cell.textLabel.text = task.taskName.length ? task.taskName : @"历史任务（请编辑名称）";
    NSUInteger textCount=0, imageCount=0, fileCount=0;
    for (WXTaskMessageItem *item in task.messageItems) {
        if (item.type==WXTaskMessageItemTypeText) textCount++;
        else if (item.type==WXTaskMessageItemTypeImage) imageCount++;
        else if (item.type==WXTaskMessageItemTypeFile) fileCount++;
    }
    NSUInteger uncertainSendCount = 0;
    for (WXTaskOccurrence *occurrence in task.occurrences) {
        for (WXTaskSendRecord *record in occurrence.sendRecords) {
            if (record.state == WXTaskSendRecordStateSending ||
                record.state == WXTaskSendRecordStateUncertain) uncertainSendCount++;
        }
    }
    NSString *statusNote = uncertainSendCount > 0
        ? [NSString stringWithFormat:@"发送结果待核实 %lu 项；核对微信记录前不要重发", (unsigned long)uncertainSendCount]
        : (task.lastError ?: @"仅本地排期，不代表消息已发送");
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@\n%lu 位联系人 · 内容 %lu 项（文字%lu/图片%lu/文件%lu） · 本地记录 %lu 次 · %@", [self stateText:task.state], fireDateText,
        (unsigned long)task.userNames.count, (unsigned long)task.messageItems.count,
        (unsigned long)textCount, (unsigned long)imageCount, (unsigned long)fileCount,
        (unsigned long)task.occurrences.count, statusNote];
    cell.detailTextLabel.numberOfLines = 2;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    WXTaskPlan *task = self.tasks[indexPath.row];
    NSString *fireDateText = task.plannedFireDate ? [self.dateFormatter stringFromDate:task.plannedFireDate] : @"尚未排期";
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"任务操作" message:[NSString stringWithFormat:@"%@\n%@\n\n此页面只管理本地任务，不会自动发送消息。", [self stateText:task.state], fireDateText] preferredStyle:UIAlertControllerStyleActionSheet];
    __weak __typeof__(self) weakSelf = self;
    if (task.state == WXTaskStateScheduled || task.state == WXTaskStatePaused) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"修改任务" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf editTask:task]; }]];
    }
    if (task.state == WXTaskStateScheduled) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"暂停" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf changeTask:task toState:WXTaskStatePaused]; }]];
    } else if (task.state == WXTaskStatePaused) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"恢复排期" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf changeTask:task toState:WXTaskStateScheduled]; }]];
    } else if (task.state == WXTaskStateReadyForReview) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"开始本地处理" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf changeTask:task toState:WXTaskStateRunning]; }]];
    } else if (task.state == WXTaskStateRunning) {
        [sheet addAction:[UIAlertAction actionWithTitle:(task.repeatMode == WXScheduleRepeatOnce ? @"标记本地流程完成" : @"完成本次并排期下一次") style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf completeLocalOccurrence:task]; }]];
        [sheet addAction:[UIAlertAction actionWithTitle:@"标记本地流程失败" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) { [weakSelf changeTask:task toState:WXTaskStateFailed]; }]];
    }
    if (task.state == WXTaskStateDraft || task.state == WXTaskStateScheduled || task.state == WXTaskStatePaused || task.state == WXTaskStateReadyForReview || task.state == WXTaskStateFailed) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"取消任务" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) { [weakSelf changeTask:task toState:WXTaskStateCancelled]; }]];
    }
    if (task.state != WXTaskStateRunning && task.state != WXTaskStateReadyForReview) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"删除任务" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) { [weakSelf deleteTask:task atIndexPath:indexPath]; }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
        sheet.popoverPresentationController.sourceView = self.view;
        sheet.popoverPresentationController.sourceRect = [self.tableView rectForRowAtIndexPath:indexPath];
    }
    [self presentViewController:sheet animated:YES completion:nil];
}
- (void)editTask:(WXTaskPlan *)task {
    if (!task || (task.state!=WXTaskStateScheduled && task.state!=WXTaskStatePaused)) return;
    WXTaskComposerViewController *composer=[[WXTaskComposerViewController alloc] initWithTaskStore:self.store editingTask:task];
    [self.navigationController pushViewController:composer animated:YES];
}
- (void)deleteTask:(WXTaskPlan *)task atIndexPath:(NSIndexPath *)indexPath {
    NSError *error=nil;
    if (![self.store deleteTaskWithIdentifier:task.identifier error:&error]) {
        [self showError:error.localizedDescription ?: @"删除失败，任务数据未更改。"];
        return;
    }
    NSMutableArray *updated=[self.tasks mutableCopy];
    if (indexPath.row<updated.count) [updated removeObjectAtIndex:indexPath.row];
    self.tasks=[updated copy];
    [self.tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    (void)tableView;
    WXTaskPlan *task=self.tasks[indexPath.row];
    __weak WXTaskListViewController *weakSelf=self;
    UIContextualAction *deleteAction=[UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"删除" handler:^(__kindof UIContextualAction *action, UIView *sourceView, void (^completionHandler)(BOOL)) {
        (void)action; (void)sourceView;
        NSError *error=nil;
        if (![weakSelf.store deleteTaskWithIdentifier:task.identifier error:&error]) {
            [weakSelf showError:error.localizedDescription ?: @"删除失败，任务数据未更改。"];
            completionHandler(NO);
            return;
        }
        NSMutableArray *updated=[weakSelf.tasks mutableCopy];
        if (indexPath.row<updated.count) [updated removeObjectAtIndex:indexPath.row];
        weakSelf.tasks=[updated copy];
        completionHandler(YES);
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[deleteAction]];
}
- (void)completeLocalOccurrence:(WXTaskPlan *)task {
    NSError *error = nil;
    NSCalendar *calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    if (![self.store completeOccurrenceForTask:task.identifier atDate:NSDate.date calendar:calendar error:&error]) {
        [self showError:error.localizedDescription ?: @"本地流程完成失败，任务计划未改变。"];
        return;
    }
    [self reloadTasks];
}
- (void)changeTask:(WXTaskPlan *)task toState:(WXTaskState)state {
    NSError *error = nil;
    if (![self.store setState:state forTask:task.identifier error:&error]) {
        [self showError:error.localizedDescription ?: @"任务状态更新失败"];
        return;
    }
    [self reloadTasks];
}
- (void)showError:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"操作未完成" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end

void WXPresentTaskListFromViewController(UIViewController *presenter, WXTaskStore *store) {
    if (!presenter || !store || !presenter.viewIfLoaded.window) return;
    WXTaskListViewController *list = [[WXTaskListViewController alloc] initWithTaskStore:store];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:list];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [presenter presentViewController:navigation animated:YES completion:nil];
}
