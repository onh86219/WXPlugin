#import "WXContactsViewController.h"
#import "WXContacts.h"
#import "WXContactOps.h"
#import "WXBatchPlan.h"
#import "WXTaskComposerViewController.h"
#import "WXRuntime.h"
#import <objc/runtime.h>

@interface WXContactsViewController () <UISearchResultsUpdating>
@property(nonatomic, copy) NSArray<NSString *> *allUserNames;
@property(nonatomic, copy) NSArray<NSString *> *visibleUserNames;
@property(nonatomic, strong) NSMutableOrderedSet<NSString *> *selectedUserNames;
@property(nonatomic, strong) UISearchController *searchController;
@property(nonatomic, copy) NSString *loadDiagnostic;
@property(nonatomic, strong) NSMutableDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *displayInfoCache;
@property(nonatomic,strong, nullable) WXTaskStore *taskStore;
@end

@implementation WXContactsViewController
- (instancetype)init { return [self initWithTaskStore:nil]; }
- (instancetype)initWithTaskStore:(WXTaskStore * _Nullable)store {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _taskStore = store;
        _allUserNames = @[];
        _visibleUserNames = @[];
        _selectedUserNames = [NSMutableOrderedSet orderedSet];
        _displayInfoCache = [NSMutableDictionary dictionary];
        self.title = @"通讯录管理";
        self.tabBarItem = [[UITabBarItem alloc] initWithTitle:@"通讯录" image:nil tag:0];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"操作" style:UIBarButtonItemStylePlain target:self action:@selector(showBatchActions)];
    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.navigationItem.searchController = self.searchController;
    self.definesPresentationContext = YES;
    self.tableView.allowsMultipleSelection = YES;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 56;
    [self reloadContacts];
}

/// The upstream cache return class is not confirmed on a live process. Adapt only
/// well-understood Foundation containers and otherwise show a diagnostic.
- (NSArray<NSString *> *)normalizedUserNamesFromRawObject:(id)raw {
    NSArray *items = nil;
    if ([raw isKindOfClass:NSArray.class]) items = raw;
    else if ([raw isKindOfClass:NSOrderedSet.class]) items = [raw array];
    else if ([raw isKindOfClass:NSSet.class]) items = [[raw allObjects] sortedArrayUsingSelector:@selector(compare:)];
    else {
        self.loadDiagnostic = raw ? [NSString stringWithFormat:@"微信缓存返回类型尚未适配：%@", NSStringFromClass([raw class])] : @"微信联系人缓存当前不可用。请先进入微信通讯录后重试。";
        return @[];
    }
    NSMutableOrderedSet<NSString *> *names = [NSMutableOrderedSet orderedSet];
    for (id item in items) {
        NSString *name = nil;
        if ([item isKindOfClass:NSString.class]) name = item;
        else {
            // Use the same signature-checked getter path as the contact detail reader.
            NSString *candidate = nil;
            if ([item respondsToSelector:NSSelectorFromString(@"userName")]) {
                NSMethodSignature *sig = [item methodSignatureForSelector:NSSelectorFromString(@"userName")];
                const char *ret = sig.methodReturnType;
                while (ret && (*ret == 'r' || *ret == 'n' || *ret == 'N' || *ret == 'o' || *ret == 'O' || *ret == 'R' || *ret == 'V')) ret++;
                if (sig && sig.numberOfArguments == 2 && ret && *ret == '@') {
                    @try {
                        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig]; inv.target = item; inv.selector = NSSelectorFromString(@"userName"); [inv invoke];
                        __unsafe_unretained id value = nil; [inv getReturnValue:&value];
                        if ([value isKindOfClass:NSString.class]) candidate = value;
                    } @catch (__unused NSException *exception) {}
                }
            }
            name = candidate;
        }
        if (name.length && ![name isEqualToString:@"filehelper"]) [names addObject:name];
    }
    self.loadDiagnostic = names.count ? nil : @"缓存容器已识别，但未取得可显示的用户名。暂不猜测联系人字段。";
    return names.array;
}

- (void)reloadContacts {
    id raw = [WXContacts allContactUserNamesRaw];
    self.allUserNames = [self normalizedUserNamesFromRawObject:raw];
    [self.displayInfoCache removeAllObjects];
    NSArray<NSString *> *runtimeInfo = [WXContacts contactRuntimeDiagnostics];
    if (runtimeInfo.count) {
        NSString *runtimeText = [runtimeInfo componentsJoinedByString:@"\n"];
        self.loadDiagnostic = self.loadDiagnostic.length ? [self.loadDiagnostic stringByAppendingFormat:@"\n\n%@", runtimeText] : runtimeText;
    }
    self.visibleUserNames = self.allUserNames;
    NSSet<NSString *> *validNames = [NSSet setWithArray:self.allUserNames];
    for (NSString *selected in self.selectedUserNames.array.copy) {
        if (![validNames containsObject:selected]) [self.selectedUserNames removeObject:selected];
    }
    self.tableView.tableFooterView = nil;
    if (self.loadDiagnostic.length) {
        UILabel *footer = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 1)];
        footer.numberOfLines = 0;
        footer.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
        footer.textColor = UIColor.secondaryLabelColor;
        footer.text = self.loadDiagnostic;
        footer.frame = CGRectMake(0, 0, self.tableView.bounds.size.width, [footer sizeThatFits:CGSizeMake(self.tableView.bounds.size.width - 32, CGFLOAT_MAX)].height + 24);
        footer.layoutMargins = UIEdgeInsetsMake(12, 16, 12, 16);
        self.tableView.tableFooterView = footer;
    }
    [self.tableView reloadData];
}

- (NSDictionary<NSString *, NSString *> *)displayInfoForUserName:(NSString *)userName {
    NSDictionary<NSString *, NSString *> *info = self.displayInfoCache[userName];
    if (!info) {
        info = [WXContacts contactDisplayInfoForUserName:userName] ?: @{};
        self.displayInfoCache[userName] = info;
    }
    return info;
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    NSString *query = [searchController.searchBar.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
    if (!query.length) {
        self.visibleUserNames = self.allUserNames;
    } else {
        self.visibleUserNames = [self.allUserNames filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSString *name, NSDictionary *bindings) {
            (void)bindings;
            if ([name localizedCaseInsensitiveContainsString:query]) return YES;
            NSDictionary<NSString *, NSString *> *info = [self displayInfoForUserName:name];
            for (NSString *key in @[@"remark", @"nickname", @"alias"]) {
                NSString *value = info[key];
                if (value.length && [value localizedCaseInsensitiveContainsString:query]) return YES;
            }
            return NO;
        }]];
    }
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX((NSInteger)self.visibleUserNames.count, self.loadDiagnostic.length ? 1 : 0);
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *reuse = @"WXContactRow";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
    if (!self.visibleUserNames.count && self.loadDiagnostic.length) {
        cell.textLabel.text = @"暂时无法显示联系人";
        cell.detailTextLabel.text = self.loadDiagnostic;
        cell.textLabel.textColor = UIColor.secondaryLabelColor;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessoryType = UITableViewCellAccessoryNone;
        return cell;
    }
    NSString *userName = self.visibleUserNames[indexPath.row];
    NSDictionary<NSString *, NSString *> *info = [self displayInfoForUserName:userName];
    NSString *nickname = info[@"nickname"];
    NSString *remark = info[@"remark"];
    cell.textLabel.text = remark.length ? remark : (nickname.length ? nickname : userName);
    if (remark.length && nickname.length && ![remark isEqualToString:nickname]) {
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", nickname, userName];
    } else if (nickname.length || remark.length) {
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", userName, (nickname.length ? nickname : remark)];
    } else {
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · 资料字段尚未确认", userName];
    }
    cell.textLabel.textColor = UIColor.labelColor;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    cell.accessoryType = [self.selectedUserNames containsObject:userName] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.row >= self.visibleUserNames.count) { [tableView deselectRowAtIndexPath:indexPath animated:YES]; return; }
    NSString *name = self.visibleUserNames[indexPath.row];
    if ([self.selectedUserNames containsObject:name]) [self.selectedUserNames removeObject:name];
    else [self.selectedUserNames addObject:name];
    [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
}
- (void)tableView:(UITableView *)tableView didDeselectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.row < self.visibleUserNames.count) [self.selectedUserNames removeObject:self.visibleUserNames[indexPath.row]];
    [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
}

- (void)showBatchActions {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"已选择 %lu 人", (unsigned long)self.selectedUserNames.count] message:@"批量操作仅作用于已选择的联系人。备注请求会显示为‘已提交调用’，不代表微信服务器已确认成功。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak __typeof__(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"全选当前筛选结果" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        for (NSString *name in weakSelf.visibleUserNames) [weakSelf.selectedUserNames addObject:name];
        [weakSelf.tableView reloadData];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"清空选择" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf.selectedUserNames removeAllObjects]; [weakSelf.tableView reloadData];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"批量修改备注" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf promptBatchRemark]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"检查任务名单（仅预览）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf showBatchPlanPreview]; }]];
    if (self.taskStore) [sheet addAction:[UIAlertAction actionWithTitle:@"用所选联系人创建定时任务" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf createTaskFromSelection]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"联系人运行时诊断（只读）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf runContactRuntimeDiagnostics]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"消息发送接口诊断（只读）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf runMessageSendDiagnostics]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"通讯录头像接口诊断（只读）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf runContactAvatarDiagnostics]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"开始头像自然调用观察（只读）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf startContactAvatarNaturalTrace]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"停止并复制头像观察报告" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf stopContactAvatarNaturalTrace]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"开始头像加载链路观察（PATCH045，只读）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf startContactAvatarPipelineTrace]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"停止并复制头像链路报告（PATCH045）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf stopContactAvatarPipelineTrace]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"PATCH046 头像图片加载接口枚举（只读）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf runContactAvatarImagePipelineDiagnostics]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"开始头像原生加载链路观察（PATCH047，只读）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf startContactAvatarPipelineTrace047]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"停止并复制头像链路报告（PATCH047）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf stopContactAvatarPipelineTrace047]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"开始头像缓存读写观察（PATCH049，只读）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf startContactAvatarCacheTrace049]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"停止并复制缓存观察报告（PATCH049）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf stopContactAvatarCacheTrace049]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"查看删除接口状态" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *msg = [WXContactOps deleteInterfaceAvailable] ? @"微信运行时存在目标删除方法，但参数枚举尚未验证，因此暂不执行删除。" : @"当前运行时未发现签名匹配的删除方法。";
        [weakSelf showMessage:msg title:@"删除功能保护"];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) { sheet.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItem; }
    [self presentViewController:sheet animated:YES completion:nil];
}



- (void)startContactAvatarNaturalTrace {
    NSString *message = [WXRuntime startContactAvatarNaturalTrace];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"头像自然调用观察" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)stopContactAvatarNaturalTrace {
    NSString *report = [WXRuntime stopContactAvatarNaturalTraceAndReport];
    UIPasteboard.generalPasteboard.string = report;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"头像观察已停止并复制" message:[NSString stringWithFormat:@"报告共 %lu 行，已复制到剪贴板。请粘贴回 ChatGPT。",(unsigned long)[report componentsSeparatedByString:@"\n"].count] preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}


- (void)startContactAvatarPipelineTrace {
    NSString *message = [WXRuntime startContactAvatarPipelineTrace];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"PATCH045 头像加载链路观察" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)stopContactAvatarPipelineTrace {
    NSString *report = [WXRuntime stopContactAvatarPipelineTraceAndReport];
    UIPasteboard.generalPasteboard.string = report;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"PATCH045 观察已停止并复制" message:[NSString stringWithFormat:@"报告共 %lu 行，已复制到剪贴板。请粘贴回聊天窗口。",(unsigned long)[report componentsSeparatedByString:@"\n"].count] preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}


- (void)runContactAvatarImagePipelineDiagnostics {
    NSArray<NSString *> *lines = [WXRuntime contactAvatarImagePipelineDiagnostics];
    NSString *report = [lines componentsJoinedByString:@"\n"];
    if (!report.length) report = @"诊断没有返回内容。";
    UIPasteboard.generalPasteboard.string = report;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"PATCH046 只读枚举完成"
        message:[NSString stringWithFormat:@"共 %lu 行，报告已复制到剪贴板。请回到聊天窗口粘贴给我。\n\n本次只枚举微信主程序中头像/图片相关类、方法名和 ABI，不调用未知方法、不安装 Hook、不下载图片、不读取联系人资料。", (unsigned long)lines.count]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)startContactAvatarPipelineTrace047 {
    NSString *message = [WXRuntime startContactAvatarPipelineTrace047];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"PATCH047 头像链路观察" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)stopContactAvatarPipelineTrace047 {
    NSString *report = [WXRuntime stopContactAvatarPipelineTrace047AndReport];
    UIPasteboard.generalPasteboard.string = report;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"PATCH047 已停止并复制报告"
        message:[NSString stringWithFormat:@"报告共 %lu 行，已复制到剪贴板。请粘贴回聊天窗口。", (unsigned long)[report componentsSeparatedByString:@"\n"].count]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)startContactAvatarCacheTrace049 {
    NSString *message = [WXRuntime startContactAvatarCacheTrace049];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"PATCH049 头像缓存观察" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)stopContactAvatarCacheTrace049 {
    NSString *report = [WXRuntime stopContactAvatarCacheTrace049AndReport];
    UIPasteboard.generalPasteboard.string = report;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"PATCH049 已停止并复制报告"
        message:[NSString stringWithFormat:@"报告共 %lu 行，已复制到剪贴板。请粘贴回聊天窗口。", (unsigned long)[report componentsSeparatedByString:@"\n"].count]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)runContactRuntimeDiagnostics {
    NSArray<NSString *> *lines = [WXContacts contactRuntimeDiagnostics];
    NSString *report = [lines componentsJoinedByString:@"\n"];
    if (!report.length) report = @"诊断没有返回内容。";
    UIPasteboard.generalPasteboard.string = report;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"只读诊断已完成"
        message:[NSString stringWithFormat:@"诊断结果共 %lu 行，已复制到剪贴板。\n\n请回到聊天窗口粘贴发送给我。\n\n本次只读取运行时结构和经过签名检查的 getter，不修改联系人资料。", (unsigned long)lines.count]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}


- (void)runContactAvatarDiagnostics {
    NSArray<NSString *> *lines = [WXContacts contactAvatarRuntimeDiagnostics];
    NSString *report = [lines componentsJoinedByString:@"\n"];
    UIPasteboard.generalPasteboard.string = report;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"通讯录头像只读诊断完成"
        message:[NSString stringWithFormat:@"共 %lu 行，报告已复制到剪贴板。请回到聊天窗口粘贴给我。\n\n本次不读取头像内容、不调用未知 getter、不下载图片、不修改微信数据。",(unsigned long)lines.count]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)runMessageSendDiagnostics {
    NSArray<NSString *> *lines = [WXRuntime messageSendDiagnostics];
    NSString *report = [lines componentsJoinedByString:@"\n"];
    if (!report.length) report = @"诊断没有返回内容。";
    UIPasteboard.generalPasteboard.string = report;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"消息接口只读诊断完成"
        message:[NSString stringWithFormat:@"共 %lu 行，已复制到剪贴板。\n\n请回到聊天窗口粘贴给我。\n\n本次只枚举已加载类的方法签名，不会发送消息、上传文件或读取联系人/聊天内容。", (unsigned long)lines.count]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showBatchPlanPreview {
    WXBatchPlan *plan = [WXBatchPlan planWithUserNames:self.selectedUserNames.array operation:@"任务名单预览"];
    if (!plan.isValid) {
        [self showMessage:plan.validationError ?: @"名单校验失败。" title:@"不能用于任务"];
        return;
    }
    NSArray<NSString *> *sample = [plan.userNames subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)10, plan.userNames.count))];
    NSString *message = [NSString stringWithFormat:@"名单校验通过：%lu 位唯一联系人。\n单任务上限：500 位。\n\n前 %lu 位用户名：\n%@\n\n当前仅生成预览，尚未创建或保存定时任务。", (unsigned long)plan.userNames.count, (unsigned long)sample.count, [sample componentsJoinedByString:@"\n"]];
    [self showMessage:message title:@"任务名单预览"];
}


- (void)createTaskFromSelection {
    WXBatchPlan *plan=[WXBatchPlan planWithUserNames:self.selectedUserNames.array operation:@"定时任务"];
    if (!plan.isValid || plan.userNames.count==0 || plan.userNames.count>500) { [self showMessage:plan.validationError ?: @"请先选择1–500位联系人。" title:@"无法创建任务"]; return; }
    WXTaskComposerViewController *composer=[[WXTaskComposerViewController alloc] initWithTaskStore:self.taskStore userNames:plan.userNames];
    UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:composer]; nav.modalPresentationStyle=UIModalPresentationFormSheet;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)promptBatchRemark {
    if (!self.selectedUserNames.count) { [self showMessage:@"请先选择联系人。" title:@"没有选择联系人"]; return; }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"批量修改备注" message:[NSString stringWithFormat:@"将对 %lu 位联系人提交相同备注修改请求。", (unsigned long)self.selectedUserNames.count] preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.placeholder = @"输入新备注"; field.clearButtonMode = UITextFieldViewModeWhileEditing; }];
    __weak __typeof__(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"确认提交" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        NSString *remark = alert.textFields.firstObject.text ?: @"";
        if (!remark.length) { [weakSelf showMessage:@"备注不能为空。" title:@"未提交"]; return; }
        NSArray<NSString *> *batch = weakSelf.selectedUserNames.array;
        NSUInteger invoked = 0, unavailable = 0;
        for (NSString *userName in batch) {
            uint32_t raw = 0;
            if ([WXContactOps requestRemarkChangeForUserName:userName remark:remark userConfirmed:YES rawResult:&raw]) invoked++;
            else unavailable++;
        }
        [weakSelf showMessage:[NSString stringWithFormat:@"已调用：%lu\n未能调用：%lu\n\n‘已调用’不等于服务器已确认成功。请返回微信通讯录核对实际备注。", (unsigned long)invoked, (unsigned long)unavailable] title:@"提交结果（非最终成功状态）"];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)showMessage:(NSString *)message title:(NSString *)title {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end

void WXPresentContactsFromViewController(UIViewController *presenter) {
    if (!presenter || !presenter.viewIfLoaded.window) return;
    WXTaskStore *taskStore = [WXTaskStore sharedStore];
    WXContactsViewController *list = [[WXContactsViewController alloc] initWithTaskStore:taskStore];
    if (!list) return;
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:list];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [presenter presentViewController:navigation animated:YES completion:nil];
}
