#import "WXPluginHomeViewController.h"
#import "WXContactsViewController.h"
#import "WXTaskListViewController.h"
#import "WXTasks.h"
#import "WXFriendAudit.h"
#import "WXLocalPreview.h"
#import "WXLocalChat.h"
#import "WXMessageOverride.h"
#import "WXTextSendTest.h"
#import "WXNativeSendProbe.h"
#import "WXNativeTextSendTest.h"
#import <objc/runtime.h>
#import <dlfcn.h>
#import <stdint.h>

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
            @{ @"title": @"原生单条文字发送测试", @"detail": @"直接调用 CMessageMgr；不依赖 PJDKHelper；手动确认后发送一次", @"kind": @"nativetextsend" },
            @{ @"title": @"单条文字发送测试（PATCH066 对照）", @"detail": @"手动填写接收者和文字；调用已验证的 PJDKHelper 入口", @"kind": @"textsend" },
            @{ @"title": @"当前账号身份只读验证", @"detail": @"验证 CContactMgr 当前账号 userName；不创建消息、不发送", @"kind": @"senderidentity" },
            @{ @"title": @"微信发送链诊断（定向检查）", @"detail": @"仅检查两个指定发送类和文字方法；不全量扫描、不调用发送方法、不安装 Hook", @"kind": @"senddiag" }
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

static NSString *WXDescribeTargetClassMethod(NSString *className, NSString *selectorName) {
    Class targetClass = objc_getClass(className.UTF8String);
    if (!targetClass) {
        return [NSString stringWithFormat:@"%@：类尚未加载（%@）", className, selectorName];
    }

    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getClassMethod(targetClass, selector);
    if (!method) {
        return [NSString stringWithFormat:@"%@：类已加载，但当前未查到类方法 %@。"
                "可能尚未完成动态注册，不能据此判断二进制中不存在该方法。",
                className, selectorName];
    }

    IMP implementation = method_getImplementation(method);
    const char *typeEncoding = method_getTypeEncoding(method);
    unsigned int argumentCount = method_getNumberOfArguments(method);

    Dl_info imageInfo = {0};
    int imageResolved = dladdr((const void *)implementation, &imageInfo);
    NSString *imagePath = imageResolved && imageInfo.dli_fname
        ? [NSString stringWithUTF8String:imageInfo.dli_fname]
        : @"未解析";
    NSString *imageBase = imageResolved && imageInfo.dli_fbase
        ? [NSString stringWithFormat:@"%p", imageInfo.dli_fbase]
        : @"未解析";
    NSString *imageOffset = @"未解析";
    if (imageResolved && imageInfo.dli_fbase) {
        uintptr_t baseAddress = (uintptr_t)imageInfo.dli_fbase;
        uintptr_t impAddress = (uintptr_t)implementation;
        if (impAddress >= baseAddress) {
            imageOffset = [NSString stringWithFormat:@"0x%llx",
                (unsigned long long)(impAddress - baseAddress)];
        }
    }
    NSString *symbolName = imageResolved && imageInfo.dli_sname
        ? [NSString stringWithUTF8String:imageInfo.dli_sname]
        : @"无符号名";
    NSString *symbolAddress = imageResolved && imageInfo.dli_saddr
        ? [NSString stringWithFormat:@"%p", imageInfo.dli_saddr]
        : @"未解析";

    return [NSString stringWithFormat:
        @"%@\n  selector：%@\n  IMP：%p\n  Type Encoding：%s\n  参数总数（含 self/_cmd）：%u"
         "\n  dladdr：%@\n  镜像路径：%@\n  镜像基址：%@\n  镜像内偏移：%@"
         "\n  符号名：%@\n  符号地址：%@",
        className, selectorName, (void *)implementation,
        typeEncoding ?: "(null)", argumentCount,
        imageResolved ? @"成功" : @"未解析", imagePath, imageBase,
        imageOffset, symbolName, symbolAddress];
}

- (NSString *)sendMessageRuntimeReadOnlyReport {
    // PATCH065: resolve image metadata for only the two named class methods.
    // No global class/method enumeration, private WeChat method invocation, or Hook.
    NSString *pjHelper = WXDescribeTargetClassMethod(
        @"PJHelper", @"sendMsgWithLocalText:WithToUserName:WithTime:");
    NSString *pjdkHelper = WXDescribeTargetClassMethod(
        @"PJDKHelper", @"sendMsg:toContactUsrName:uiMsgType:");

    return [NSString stringWithFormat:
        @"WXPlugin PATCH065 微信文字发送链镜像定位诊断\n"
         "本报告只查询 PJHelper / PJDKHelper 两个指定类及两个指定类方法。\n"
         "不枚举全局类列表或其他类的方法；只对上述两个 IMP 调用 dladdr 读取镜像信息；不调用发送方法，不读取聊天内容，不安装 Hook。\n\n"
         "一、PJHelper 定时文字入口\n%@\n\n"
         "二、PJDKHelper 文字发送入口\n%@\n\n"
         "三、镜像定位说明\n"
          "镜像内偏移 = IMP 地址 - 镜像加载基址，可用于定位对应 Mach-O 镜像中的实现位置。\n"
          "若 dladdr 未解析，路径、基址或偏移会显示未解析，不得将其当作 0。\n"
          "符号名可能为空；这不影响已解析的镜像路径和偏移。\n\n"
          "四、结果解释\n"
         "若显示 IMP 和 Type Encoding，说明当前运行时可查到该类方法；"
         "这仍不代表消息已发送或服务端已确认。镜像定位也不等于已完成静态反汇编。\n"
         "若类未加载或方法未查到，可能是插件未加载、类尚未初始化或动态注册尚未发生；"
         "不能据此认定发送实现不存在。\n"
         "本诊断不会触发发送、上传或定时任务。\\n\\n"
         "五、PATCH067 原生服务只读探测\\n%@",
        pjHelper, pjdkHelper, [WXNativeSendProbe readOnlyReport]];
}
- (void)copySenderIdentityReadOnlyReport {
    NSString *report = [WXNativeSendProbe senderIdentityReadOnlyReport];
    UIPasteboard.generalPasteboard.string = report ?: @"当前账号身份诊断生成失败。";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"当前账号身份只读报告已复制"
        message:@"报告仅包含当前账号内部 userName 和方法 ABI 结果；不会创建消息或触发发送。请粘贴报告供下一步分析。"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)copySendMessageRuntimeReadOnlyReport {
    NSString *report = [self sendMessageRuntimeReadOnlyReport];
    UIPasteboard.generalPasteboard.string = report ?: @"诊断说明生成失败。";

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"定向运行时诊断已复制"
        message:@"只查询两个指定类方法并读取其 IMP 的镜像信息；不会调用发送、上传或安装 Hook。"
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showNativeTextSendTestInput {
    UIAlertController *input = [UIAlertController alertControllerWithTitle:@"原生单条文字发送测试"
        message:@"此测试不调用 PJDKHelper/Mikoto。它会通过 MMServiceCenter 取得 CMessageMgr，构造一条 CMessageWrap 并调用 AddMsg:MsgWrap:。仅测试一位接收者、一条文字，不自动重试。"
        preferredStyle:UIAlertControllerStyleAlert];
    [input addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"接收者微信用户名";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [input addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"测试文字内容";
        field.autocorrectionType = UITextAutocorrectionTypeDefault;
    }];
    [input addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [input addAction:[UIAlertAction actionWithTitle:@"下一步确认" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSString *rawUserName = input.textFields.firstObject.text ?: @"";
        NSString *userName = [rawUserName stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSString *messageText = input.textFields.count > 1 ? (input.textFields[1].text ?: @"") : @"";
        if (userName.length == 0 || messageText.length == 0) {
            UIAlertController *invalid = [UIAlertController alertControllerWithTitle:@"信息不完整"
                message:@"接收者微信用户名和测试文字都不能为空。" preferredStyle:UIAlertControllerStyleAlert];
            [invalid addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:invalid animated:YES completion:nil];
            return;
        }
        [self confirmNativeTextSendToUserName:userName text:messageText];
    }]];
    [self presentViewController:input animated:YES completion:nil];
}

- (void)confirmNativeTextSendToUserName:(NSString *)userName text:(NSString *)messageText {
    NSString *summary = [NSString stringWithFormat:
        @"发送路径：MMServiceCenter → CMessageMgr → AddMsg:MsgWrap:\n接收者用户名：%@\n\n发送内容：%@\n\n消息类型为文字（1）。将直接构造 CMessageWrap，不调用 PJDKHelper。只有点击“原生发送一次”才会调用。AddMsg 返回 void，本地调用结束不代表服务器已确认送达。",
        userName, messageText];
    UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"最后确认：原生发送一次"
        message:summary preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [confirm addAction:[UIAlertAction actionWithTitle:@"原生发送一次" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        NSError *sendError = nil;
        BOOL invoked = [WXNativeTextSendTest sendText:messageText toUserName:userName error:&sendError];
        NSString *title = invoked ? @"已调用微信原生 AddMsg 接口" : @"原生发送未完成";
        NSString *detail = invoked
            ? @"CMessageMgr 的 AddMsg:MsgWrap: 已本地返回。它没有可用于确认服务端送达的返回值，请到目标微信账号核对是否实际收到；不要仅凭此提示判断发送成功。"
            : (sendError.localizedDescription ?: @"原生接口不可用，未能完成调用。若提示结果未知，请先核对接收端，不要立即重试。");
        UIAlertController *result = [UIAlertController alertControllerWithTitle:title
            message:detail preferredStyle:UIAlertControllerStyleAlert];
        [result addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:result animated:YES completion:nil];
    }]];
    [self presentViewController:confirm animated:YES completion:nil];
}

- (void)showTextSendTestInput {
    UIAlertController *input = [UIAlertController alertControllerWithTitle:@"单条文字发送测试"
        message:@"请输入接收者的微信用户名（例如 wxid...），以及一条测试文字。不会批量发送或自动重试。"
        preferredStyle:UIAlertControllerStyleAlert];
    [input addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"接收者微信用户名";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [input addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"测试文字内容";
        field.autocorrectionType = UITextAutocorrectionTypeDefault;
    }];
    [input addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [input addAction:[UIAlertAction actionWithTitle:@"下一步确认" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSString *rawUserName = input.textFields.firstObject.text ?: @"";
        NSString *userName = [rawUserName stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        NSString *messageText = input.textFields.count > 1 ? (input.textFields[1].text ?: @"") : @"";
        if (userName.length == 0 || messageText.length == 0) {
            UIAlertController *invalid = [UIAlertController alertControllerWithTitle:@"信息不完整"
                message:@"接收者微信用户名和测试文字都不能为空。" preferredStyle:UIAlertControllerStyleAlert];
            [invalid addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
            [self presentViewController:invalid animated:YES completion:nil];
            return;
        }
        [self confirmTextSendToUserName:userName text:messageText];
    }]];
    [self presentViewController:input animated:YES completion:nil];
}

- (void)confirmTextSendToUserName:(NSString *)userName text:(NSString *)messageText {
    NSString *summary = [NSString stringWithFormat:
        @"接收者用户名：%@\n\n发送内容：%@\n\n将调用 PJDKHelper 的现有文字发送入口（消息类型 1）。只有点击下方“发送一次”才会调用。该方法返回 void，调用本身不代表服务器已确认送达。",
        userName, messageText];
    UIAlertController *confirm = [UIAlertController alertControllerWithTitle:@"请最后确认接收者和内容"
        message:summary preferredStyle:UIAlertControllerStyleAlert];
    [confirm addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [confirm addAction:[UIAlertAction actionWithTitle:@"发送一次" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        NSError *sendError = nil;
        BOOL invoked = [WXTextSendTest sendText:messageText toUserName:userName error:&sendError];
        NSString *title = invoked ? @"已调用本地发送入口" : @"发送入口调用失败";
        NSString *detail = invoked
            ? @"PJDKHelper 文字发送方法已被调用。该方法没有可用于确认服务端结果的返回值，请到目标微信会话核对是否实际收到；不要仅凭此提示判断发送成功。"
            : (sendError.localizedDescription ?: @"发送入口不可用，未执行调用。");
        UIAlertController *result = [UIAlertController alertControllerWithTitle:title
            message:detail preferredStyle:UIAlertControllerStyleAlert];
        [result addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:result animated:YES completion:nil];
    }]];
    [self presentViewController:confirm animated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView; (void)section;
    return self.items.count;
}

- (NSString *)runtimeStatusForKind:(NSString *)kind {
    if ([kind isEqualToString:@"nativetextsend"]) {
        return @"状态：原生 CMessageMgr 单条手动实验；发送前二次确认";
    }
    if ([kind isEqualToString:@"textsend"]) {
        return @"状态：PATCH066 对照入口；发送前需要二次确认，不自动重试";
    }
    if ([kind isEqualToString:@"senddiag"]) {
        return @"状态：定向只读检查；仅查询两个指定类和文字方法";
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
    if ([kind isEqualToString:@"nativetextsend"]) { [self showNativeTextSendTestInput]; return; }
    if ([kind isEqualToString:@"textsend"]) { [self showTextSendTestInput]; return; }
    if ([kind isEqualToString:@"senderidentity"]) { [self copySenderIdentityReadOnlyReport]; return; }\n    if ([kind isEqualToString:@"senddiag"]) { [self copySendMessageRuntimeReadOnlyReport]; return; }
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
