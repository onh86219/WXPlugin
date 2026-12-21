#import "WXPluginHomeViewController.h"
#import "WXContactsViewController.h"
#import "WXTaskListViewController.h"
#import "WXTasks.h"
#import "WXFriendAudit.h"
#import "WXLocalPreview.h"
#import "WXLocalChat.h"
#import "WXMessageOverride.h"
#import <objc/runtime.h>
#import <stdlib.h>

@interface WXPluginHomeViewController ()
@property(nonatomic, strong) WXTaskStore *taskStore;
@property(nonatomic, strong) WXFriendAuditStore *friendStore;
@property(nonatomic, strong) WXLocalPreviewStore *localPreviewStore;
@property(nonatomic, strong) WXLocalChatStore *localChatStore;
@property(nonatomic, strong) WXMessageOverrideStore *messageOverrideStore;
@property(nonatomic, copy) NSArray<NSDictionary<NSString *, NSString *> *> *items;
@property(nonatomic, copy) NSString *taskStoreHealthStatus;
@property(nonatomic, assign) BOOL sendDiagRunning;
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
            @{ @"title": @"微信发送链只读检查", @"detail": @"枚举微信主程序发送/上传候选类及方法 ABI；不调用方法、不安装 Hook", @"kind": @"senddiag" }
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
    NSMutableString *report = [NSMutableString stringWithString:
        @"WXPlugin PATCH057 微信发送链候选接口运行时只读检查\n"
         "仅枚举微信主程序镜像中的候选类名、方法名、ABI、属性和成员变量类型；"
         "不调用微信方法、不读取成员变量值/消息正文/联系人/媒体内容、不安装 Hook。\n"
         "用途：定位发送执行、上传和结果回调候选；候选名称不代表已确认可调用。\n\n"];

    int capacity = objc_getClassList(NULL, 0);
    if (capacity <= 0) {
        [report appendString:@"运行时未能取得类列表。\n"];
        return report;
    }
    Class *classes = (Class *)calloc((size_t)capacity, sizeof(Class));
    if (!classes) {
        [report appendString:@"类列表分配失败。\n"];
        return report;
    }
    int actual = objc_getClassList(classes, capacity);
    NSArray<NSString *> *classKeywords = @[@"send", @"message", @"upload", @"file",
        @"image", @"forward", @"media", @"request", @"operation", @"queue"];
    NSArray<NSString *> *methodKeywords = @[@"send", @"message", @"upload", @"file",
        @"image", @"forward", @"media", @"callback", @"success", @"fail", @"error",
        @"progress", @"cancel", @"retry", @"prepare", @"execute", @"start", @"finish",
        @"complete", @"enqueue", @"response", @"result", @"commit", @"dispatch"];
    NSMutableArray<NSDictionary *> *candidates = [NSMutableArray array];
    NSString *mainImage = NSBundle.mainBundle.executablePath.stringByStandardizingPath;

    for (int i = 0; i < actual; i++) {
        Class cls = classes[i];
        const char *imageName = class_getImageName(cls);
        if (!imageName) continue;
        NSString *imagePath = [[NSString stringWithUTF8String:imageName] stringByStandardizingPath];
        // Restrict enumeration to classes compiled into the WeChat executable,
        // excluding UIKit/Foundation and other injected or third-party images.
        if (![imagePath isEqualToString:mainImage] &&
            ![imagePath containsString:@"/WeChat.app/"]) continue;

        NSString *className = NSStringFromClass(cls);
        NSString *lower = className.lowercaseString;
        BOOL matched = NO;
        for (NSString *keyword in classKeywords) {
            if ([lower containsString:keyword]) { matched = YES; break; }
        }
        if (!matched) continue;

        NSInteger score = 0;
        for (NSString *keyword in @[@"send", @"message", @"upload", @"image", @"file", @"forward", @"media"])
            if ([lower containsString:keyword]) score += 10;
        if ([lower containsString:@"request"] || [lower containsString:@"operation"]) score += 2;
        [candidates addObject:@{@"class": cls, @"name": className, @"image": imagePath, @"score": @(score)}];
    }
    free(classes);

    [candidates sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSInteger left = [a[@"score"] integerValue], right = [b[@"score"] integerValue];
        if (left > right) return NSOrderedAscending;
        if (left < right) return NSOrderedDescending;
        return [a[@"name"] compare:b[@"name"]];
    }];

    NSUInteger candidateTotal = candidates.count;
    NSUInteger candidateLimit = MIN((NSUInteger)90, candidateTotal);
    NSUInteger totalMatchedMethods = 0;
    NSUInteger totalPrintedMethods = 0;
    [report appendFormat:@"微信主程序候选类：%lu（最多检查前 %lu 个）\n\n",
        (unsigned long)candidateTotal, (unsigned long)candidateLimit];

    for (NSUInteger index = 0; index < candidateLimit; index++) {
        NSDictionary *entry = candidates[index];
        Class cls = entry[@"class"];
        NSString *className = entry[@"name"];
        [report appendFormat:@"类：%@\n", className];

        unsigned int propertyCount = 0;
        objc_property_t *properties = class_copyPropertyList(cls, &propertyCount);
        NSUInteger propertyPrinted = 0;
        for (unsigned int p = 0; p < propertyCount && propertyPrinted < 12; p++) {
            const char *name = property_getName(properties[p]);
            const char *attrs = property_getAttributes(properties[p]);
            [report appendFormat:@"  property %@ | %s\n",
                name ? [NSString stringWithUTF8String:name] : @"(unknown)", attrs ?: ""];
            propertyPrinted++;
        }
        free(properties);
        if (propertyCount > propertyPrinted)
            [report appendFormat:@"  properties: %u total, %lu shown\n", propertyCount, (unsigned long)propertyPrinted];

        unsigned int ivarCount = 0;
        Ivar *ivars = class_copyIvarList(cls, &ivarCount);
        NSUInteger ivarPrinted = 0;
        for (unsigned int v = 0; v < ivarCount && ivarPrinted < 12; v++) {
            const char *name = ivar_getName(ivars[v]);
            const char *type = ivar_getTypeEncoding(ivars[v]);
            [report appendFormat:@"  ivar %@ | %s\n",
                name ? [NSString stringWithUTF8String:name] : @"(unknown)", type ?: ""];
            ivarPrinted++;
        }
        free(ivars);
        if (ivarCount > ivarPrinted)
            [report appendFormat:@"  ivars: %u total, %lu shown\n", ivarCount, (unsigned long)ivarPrinted];

        for (NSUInteger kind = 0; kind < 2; kind++) {
            Class target = kind == 0 ? cls : object_getClass(cls);
            unsigned int methodCount = 0;
            Method *methods = class_copyMethodList(target, &methodCount);
            NSUInteger classMatched = 0;
            NSUInteger classPrinted = 0;
            for (unsigned int m = 0; m < methodCount; m++) {
                SEL selector = method_getName(methods[m]);
                NSString *selectorName = NSStringFromSelector(selector);
                NSString *selectorLower = selectorName.lowercaseString;
                BOOL methodMatches = NO;
                for (NSString *keyword in methodKeywords) {
                    if ([selectorLower containsString:keyword]) { methodMatches = YES; break; }
                }
                if (!methodMatches) continue;
                classMatched++;
                totalMatchedMethods++;
                if (classPrinted >= 24 || totalPrintedMethods >= 500) continue;
                const char *types = method_getTypeEncoding(methods[m]);
                [report appendFormat:@"  %@ %@ | %s\n",
                    kind == 0 ? @"instance" : @"class", selectorName, types ?: ""];
                classPrinted++;
                totalPrintedMethods++;
            }
            free(methods);
            [report appendFormat:@"  %@ methods: %u total, %lu matched",
                kind == 0 ? @"instance" : @"class", methodCount, (unsigned long)classMatched];
            if (classMatched > classPrinted)
                [report appendFormat:@", %lu shown", (unsigned long)classPrinted];
            [report appendString:@"\n"];
        }
        [report appendString:@"\n"];
        if (report.length > 52000) {
            [report appendString:@"报告达到长度上限，后续候选类已截断。\n"];
            break;
        }
    }
    [report appendFormat:@"候选类总数：%lu | 已检查：%lu | 匹配方法：%lu | 已输出方法：%lu\n",
        (unsigned long)candidateTotal, (unsigned long)candidateLimit,
        (unsigned long)totalMatchedMethods, (unsigned long)totalPrintedMethods];
    [report appendString:@"注意：本报告仅用于静态结构筛选；任何候选接口均须结合调用链证据和 ABI 验证，不能直接调用。\n"];
    return report;
}

- (void)copySendMessageRuntimeReadOnlyReport {
    if (self.sendDiagRunning) return;
    self.sendDiagRunning = YES;

    // Runtime class enumeration can be expensive in a large host process.
    // Never perform it on the UIKit main thread: iOS may terminate the app
    // for an unresponsive main thread before the report is produced.
    UIAlertController *progress = [UIAlertController alertControllerWithTitle:@"正在检查"
        message:@"正在后台读取微信发送链候选类结构，请稍候……\n请不要退出微信。"
        preferredStyle:UIAlertControllerStyleAlert];
    // This target is built without ARC; use a normal strong Objective-C
    // capture for the short-lived background/main-queue blocks.
    WXPluginHomeViewController *controller = self;
    [self presentViewController:progress animated:YES completion:^{
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            @autoreleasepool {
                NSString *report = [controller sendMessageRuntimeReadOnlyReport];
                dispatch_async(dispatch_get_main_queue(), ^{
                    controller.sendDiagRunning = NO;
                    UIPasteboard.generalPasteboard.string = report ?: @"检查未能生成报告。";
                    [progress dismissViewControllerAnimated:YES completion:^{
                        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"只读检查完成"
                            message:@"发送链候选结构报告已复制到剪贴板。请粘贴发回；本次没有调用微信方法或安装 Hook。"
                            preferredStyle:UIAlertControllerStyleAlert];
                        [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
                        if (controller.viewIfLoaded.window && !controller.presentedViewController) {
                            [controller presentViewController:alert animated:YES completion:nil];
                        }
                    }];
                });
            }
        });
    }];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView; (void)section;
    return self.items.count;
}

- (NSString *)runtimeStatusForKind:(NSString *)kind {
    if ([kind isEqualToString:@"senddiag"]) {
        return @"状态：仅读取微信主程序候选类元数据；不会触发发送、上传或 Hook";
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
