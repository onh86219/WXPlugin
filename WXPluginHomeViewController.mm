#import "WXPluginHomeViewController.h"
#import "WXContactsViewController.h"
#import "WXTaskListViewController.h"
#import "WXTasks.h"
#import "WXFriendAudit.h"
#import "WXLocalPreview.h"
#import "WXLocalChat.h"
#import "WXMessageOverride.h"

@interface WXPluginHomeViewController ()
@property(nonatomic, strong) WXTaskStore *taskStore;
@property(nonatomic, strong) WXFriendAuditStore *friendStore;
@property(nonatomic, strong) WXLocalPreviewStore *localPreviewStore;
@property(nonatomic, strong) WXLocalChatStore *localChatStore;
@property(nonatomic, strong) WXMessageOverrideStore *messageOverrideStore;
@property(nonatomic, copy) NSArray<NSDictionary<NSString *, NSString *> *> *items;
@property(nonatomic, copy) NSString *taskStoreHealthStatus;
@end

@implementation WXPluginHomeViewController
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        self.title = @"微信插件";
        _items = @[
            @{ @"title": @"通讯录管理", @"detail": @"联系人搜索、选择和备注管理", @"kind": @"contacts" },
            @{ @"title": @"定时任务", @"detail": @"本地排期、暂停和任务状态", @"kind": @"tasks" },
            @{ @"title": @"好友检测记录", @"detail": @"人工复核，不自动探测或发送", @"kind": @"audit" },
            @{ @"title": @"本地模拟消息", @"detail": @"仅本地测试记录，不写入微信聊天库", @"kind": @"preview" },
            @{ @"title": @"本地聊天", @"detail": @"独立会话、双向本地消息与编辑历史", @"kind": @"localchat" },
            @{ @"title": @"消息显示修改", @"detail": @"原文快照、覆盖记录与还原（尚未接入微信气泡）", @"kind": @"messageoverride" },
            @{ @"title": @"微信发送链诊断（安全模式）", @"detail": @"查看已确认的发送链线索；不扫描运行时类、不调用微信私有方法、不安装 Hook", @"kind": @"senddiag" }
        ];
        _taskStore = [WXTaskStore sharedStore];
        _taskStoreHealthStatus = @"状态：尚未检查任务归档";
        _friendStore = [WXFriendAuditStore sharedStore];
        _localPreviewStore = [WXLocalPreviewStore sharedStore];
        _localChatStore = [WXLocalChatStore sharedStore];
        _messageOverrideStore = [WXMessageOverrideStore sharedStore];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 68.0;
    UILabel *footer = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 74)];
    footer.text = @"V0.44 开发检查点 · 基于 V0.43 源码 · 微信 8.0.81\n部分微信接口尚未完成真机验证；本页面不代表插件已完成注入。";
    footer.numberOfLines = 0;
    footer.textAlignment = NSTextAlignmentCenter;
    footer.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    footer.textColor = UIColor.secondaryLabelColor;
    self.tableView.tableFooterView = footer;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!self.taskStore) {
        self.taskStoreHealthStatus = @"状态：任务存储初始化失败";
    } else {
        NSError *loadError = nil;
        NSArray<WXTaskPlan *> *tasks = [self.taskStore loadTasks:&loadError];
        if (tasks) {
            self.taskStoreHealthStatus = [NSString stringWithFormat:@"状态：任务归档可读取（%lu 条）；到期后人工确认，不会自动发送", (unsigned long)tasks.count];
        } else {
            NSString *reason = loadError.localizedDescription.length ? loadError.localizedDescription : @"未知读取错误";
            self.taskStoreHealthStatus = [NSString stringWithFormat:@"状态：任务归档读取失败，已保护原数据（%@）", reason];
        }
    }
    [self.tableView reloadData];
}

- (NSString *)sendMessageRuntimeReadOnlyReport {
    // PATCH060: no Objective-C runtime enumeration in the WeChat host process.
    // The previous broad scan was followed by a device-confirmed crash.
    return
        @"WXPlugin PATCH060 微信发送链诊断（安全模式）\n"
         "本报告不读取或扫描微信运行时类列表、方法、属性或成员变量；"
         "不调用微信私有方法、不读取聊天/联系人/媒体内容、不安装 Hook。\n\n"
         "一、已有诊断线索\n"
         "此前的动态发送链诊断记录曾观察到 CMessage 的 setM_dicMessageInfo:，"
         "其参数为 NSDictionary。该记录只能说明消息数据结构被写入，"
         "不能证明它就是实际发送入口。\n\n"
         "二、目前尚未确认的环节\n"
         "1. 文字消息真正进入发送队列的入口；\n"
         "2. 图片/文件选择后的资源准备与上传流程；\n"
         "3. 发送请求的成功、失败及进度回调；\n"
         "4. 混合任务（文字+图片+文件）的可靠调用顺序。\n\n"
         "三、下一步定位原则\n"
         "只依据已有调用记录和源码中可验证的固定调用点逐步收窄；"
         "不恢复大范围 Hook，不做全量运行时枚举，"
         "不猜测或直接调用未经验证的私有 API。\n\n"
         "安全状态：本按钮仅生成上述静态诊断说明，不执行微信运行时检查。\n";
}

- (void)copySendMessageRuntimeReadOnlyReport {
    NSString *report = [self sendMessageRuntimeReadOnlyReport];
    UIPasteboard.generalPasteboard.string = report ?: @"诊断说明生成失败。";

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"安全诊断说明已复制"
        message:@"已复制当前确认的发送链线索和未解决环节。本次不会扫描微信运行时，也不会触发发送或上传。"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView; (void)section;
    return self.items.count;
}

- (NSString *)runtimeStatusForKind:(NSString *)kind {
    if ([kind isEqualToString:@"senddiag"]) {
        return @"状态：安全模式；不扫描微信运行时，不调用私有方法或安装 Hook";
    }
    if ([kind isEqualToString:@"contacts"]) {
        return @"状态：微信联系人接口待 8.0.81 真机验证；不会执行未经验证的删除操作";
    }
    if ([kind isEqualToString:@"tasks"]) {
        return self.taskStoreHealthStatus ?: @"状态：尚未检查任务归档";
    }
    if ([kind isEqualToString:@"audit"]) {
        return self.friendStore.isAvailable ? @"状态：本地人工复核记录可用；不代表自动检测结果" : @"状态：记录存储不可用，写入已保护";
    }
    if ([kind isEqualToString:@"preview"]) {
        if (!self.localPreviewStore) return @"状态：本地测试记录存储不可用";
        switch (self.localPreviewStore.loadState) {
            case WXLocalPreviewLoadStateNotFound:
            case WXLocalPreviewLoadStateLoaded:
                return @"状态：本地测试记录存储可用；不会写入微信聊天";
            case WXLocalPreviewLoadStateNotLoaded:
                return @"状态：尚未完成加载";
            case WXLocalPreviewLoadStateReadError:
            case WXLocalPreviewLoadStateDecodeError:
            case WXLocalPreviewLoadStateUnavailable:
                return @"状态：存储异常；为保护原数据已限制写入";
        }
        return @"状态：未知存储状态";
    }
    if ([kind isEqualToString:@"localchat"]) {
        if (!self.localChatStore) return @"状态：本地聊天存储不可用";
        WXLocalChatStoreStatus status = self.localChatStore.status;
        if (status == WXLocalChatStoreStatusLoaded || status == WXLocalChatStoreStatusNotFound)
            return @"状态：独立本地聊天存储可用；不进入微信真实聊天";
        return @"状态：本地聊天存储异常；写入应保持锁定";
    }
    if ([kind isEqualToString:@"messageoverride"]) {
        if (!self.messageOverrideStore) return @"状态：覆盖记录存储不可用";
        WXMessageOverrideStoreStatus status = self.messageOverrideStore.status;
        if (status == WXMessageOverrideStoreStatusLoaded || status == WXMessageOverrideStoreStatusNotFound)
            return @"状态：本地覆盖记录可用；尚未接入微信真实消息气泡";
        return @"状态：覆盖记录存储异常；尚未接入微信消息显示";
    }
    return @"状态：未知";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *reuse = @"WXPluginHomeCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
    NSDictionary *item = self.items[indexPath.row];
    cell.textLabel.text = item[@"title"];
    NSString *kind = item[@"kind"];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@\n%@", item[@"detail"], [self runtimeStatusForKind:kind]];
    cell.detailTextLabel.numberOfLines = 3;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)showStoreUnavailable:(NSString *)module {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"模块暂不可用"
        message:[NSString stringWithFormat:@"%@的数据存储尚未就绪。请稍后重试；不要删除或重置原有数据。", module]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *kind = self.items[indexPath.row][@"kind"];
    UIViewController *controller = nil;
    if ([kind isEqualToString:@"senddiag"]) { [self copySendMessageRuntimeReadOnlyReport]; return; }
    if ([kind isEqualToString:@"contacts"]) controller = [[WXContactsViewController alloc] initWithTaskStore:self.taskStore];
    else if ([kind isEqualToString:@"tasks"]) { if (!self.taskStore) { [self showStoreUnavailable:@"定时任务"]; return; } controller = [[WXTaskListViewController alloc] initWithTaskStore:self.taskStore]; }
    else if ([kind isEqualToString:@"audit"]) { if (!self.friendStore) { [self showStoreUnavailable:@"好友检测记录"]; return; } controller = [[WXFriendAuditViewController alloc] initWithStore:self.friendStore]; }
    else if ([kind isEqualToString:@"preview"]) { if (!self.localPreviewStore) { [self showStoreUnavailable:@"本地模拟消息"]; return; } controller = [[WXLocalPreviewViewController alloc] initWithStore:self.localPreviewStore]; }
    else if ([kind isEqualToString:@"localchat"]) { if (!self.localChatStore) { [self showStoreUnavailable:@"本地聊天"]; return; } controller = [[WXLocalChatListViewController alloc] initWithStore:self.localChatStore]; }
    else if ([kind isEqualToString:@"messageoverride"]) { if (!self.messageOverrideStore) { [self showStoreUnavailable:@"消息显示修改"]; return; } controller = [[WXMessageOverrideViewController alloc] initWithStore:self.messageOverrideStore]; }
    if (controller) [self.navigationController pushViewController:controller animated:YES];
}
@end

static void WXPresentPluginHomeOnMainThread(UIViewController *presenter) {
    // Revalidate at presentation time: the host may have navigated away while
    // an explicit entry action was being dispatched to the main queue.
    if (!presenter || !presenter.isViewLoaded || !presenter.view.window ||
        presenter.isBeingDismissed || presenter.isMovingFromParentViewController) return;

    UIViewController *presented = presenter.presentedViewController;
    if (presented) {
        // Avoid stacking duplicate plugin homes. Do not dismiss or replace an
        // unrelated host modal because it may contain user-entered data.
        if ([presented isKindOfClass:UINavigationController.class] &&
            [((UINavigationController *)presented).viewControllers.firstObject isKindOfClass:WXPluginHomeViewController.class]) {
            return;
        }
        return;
    }

    WXPluginHomeViewController *home = [WXPluginHomeViewController new];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:home];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [presenter presentViewController:navigation animated:YES completion:nil];
}

void WXPresentPluginHomeFromViewController(UIViewController *presenter) {
    if (!presenter) return;
    if (NSThread.isMainThread) {
        WXPresentPluginHomeOnMainThread(presenter);
        return;
    }
    __weak UIViewController *weakPresenter = presenter;
    dispatch_async(dispatch_get_main_queue(), ^{
        WXPresentPluginHomeOnMainThread(weakPresenter);
    });
}
