#import "WXContactsViewController.h"
#import "WXContacts.h"
#import "WXContactOps.h"
#import "WXBatchPlan.h"
#import "WXTaskComposerViewController.h"
#import <objc/runtime.h>
#import <string.h>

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
/// PATCH055: create the avatar using the verified native factory, with strict ABI checks.
/// Each visible row owns its own view; reused rows discard the previous view.
/// No contact fields are read and no hooks or contact mutations are performed.
- (UIView *)nativeAvatarViewForUserName:(NSString *)userName {
    if (![userName isKindOfClass:NSString.class] || userName.length == 0) return nil;
    Class helper = NSClassFromString(@"MMHeadImageHelper");
    SEL selector = NSSelectorFromString(@"getContactHeadImageViewWithUsrName:headImgUrl:bAutoUpdate:bRoundCorner:");
    if (!helper || ![helper respondsToSelector:selector]) return nil;

    NSMethodSignature *signature = [helper methodSignatureForSelector:selector];
    if (!signature || signature.numberOfArguments != 6) return nil;
    const char *returnType = signature.methodReturnType;
    const char *arg2 = [signature getArgumentTypeAtIndex:2];
    const char *arg3 = [signature getArgumentTypeAtIndex:3];
    const char *arg4 = [signature getArgumentTypeAtIndex:4];
    const char *arg5 = [signature getArgumentTypeAtIndex:5];
    while (returnType && strchr("rnNoORV", *returnType)) returnType++;
    while (arg2 && strchr("rnNoORV", *arg2)) arg2++;
    while (arg3 && strchr("rnNoORV", *arg3)) arg3++;
    while (arg4 && strchr("rnNoORV", *arg4)) arg4++;
    while (arg5 && strchr("rnNoORV", *arg5)) arg5++;
    if (!returnType || *returnType != '@' || !arg2 || *arg2 != '@' ||
        !arg3 || *arg3 != '@' || !arg4 || *arg4 != 'B' || !arg5 || *arg5 != 'B') return nil;

    id urlArgument = nil;
    BOOL autoUpdate = YES;
    BOOL roundCorner = YES;
    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
    invocation.target = helper;
    invocation.selector = selector;
    [invocation setArgument:&userName atIndex:2];
    [invocation setArgument:&urlArgument atIndex:3];
    [invocation setArgument:&autoUpdate atIndex:4];
    [invocation setArgument:&roundCorner atIndex:5];
    [invocation retainArguments];
    @try {
        [invocation invoke];
        __unsafe_unretained id rawView = nil;
        [invocation getReturnValue:&rawView];
        id result = rawView;
        return [result isKindOfClass:UIView.class] ? (UIView *)result : nil;
    } @catch (__unused NSException *exception) {
        return nil;
    }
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

    // Remove the prior occupant's avatar before configuring a reused row.
    static const NSInteger avatarTag = 55055;
    for (UIView *subview in cell.contentView.subviews.copy) {
        if (subview.tag == avatarTag) [subview removeFromSuperview];
    }
    UIView *avatarView = [self nativeAvatarViewForUserName:userName];
    if (avatarView) {
        avatarView.tag = avatarTag;
        avatarView.translatesAutoresizingMaskIntoConstraints = NO;
        avatarView.clipsToBounds = YES;
        [cell.contentView addSubview:avatarView];
        // Reserve a native-sized leading slot for the avatar while preserving
        // the existing title/subtitle style and trailing selection checkmark.
        cell.indentationWidth = 52.0;
        cell.indentationLevel = 1;
        [NSLayoutConstraint activateConstraints:@[
            [avatarView.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:12.0],
            [avatarView.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
            [avatarView.widthAnchor constraintEqualToConstant:40.0],
            [avatarView.heightAnchor constraintEqualToConstant:40.0]
        ]];
    } else {
        cell.indentationLevel = 0;
    }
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

- (NSString *)avatarRuntimeReadOnlyReport {
    // PATCH052: inspect runtime metadata only. Never invoke private WeChat methods,
    // read contact values, install hooks, or mutate the host app.
    NSArray<NSString *> *classNames = @[@"MMHeadImageCacher", @"MMHeadImageView", @"MMHeadImageMgr", @"MMHeadImageHelper", @"CContact", @"CBaseContact"];
    NSArray<NSString *> *keywords = @[@"head", @"image", @"avatar", @"userimg", @"contact"];
    NSMutableString *report = [NSMutableString stringWithString:@"WXPlugin PATCH052 头像接口只读运行时检查\n仅枚举类名、父类、方法名和 ABI；不调用方法、不读取联系人字段值、不安装 Hook。\n\n"];
    NSUInteger total = 0;
    for (NSString *name in classNames) {
        Class cls = NSClassFromString(name);
        if (!cls) {
            [report appendFormat:@"%@：运行时不存在\n\n", name];
            continue;
        }
        Class parent = class_getSuperclass(cls);
        [report appendFormat:@"%@ | superclass=%@\n", name, parent ? NSStringFromClass(parent) : @"(none)"];
        for (NSUInteger kind = 0; kind < 2; kind++) {
            Class target = kind == 0 ? cls : object_getClass(cls);
            unsigned int count = 0;
            Method *methods = class_copyMethodList(target, &count);
            NSUInteger shown = 0;
            for (unsigned int i = 0; i < count && shown < 24; i++) {
                SEL sel = method_getName(methods[i]);
                NSString *selector = NSStringFromSelector(sel);
                NSString *lower = selector.lowercaseString;
                BOOL matches = NO;
                for (NSString *keyword in keywords) {
                    if ([lower containsString:keyword]) { matches = YES; break; }
                }
                if (!matches) continue;
                [report appendFormat:@"  %@ %@ | %@\n", kind == 0 ? @"instance" : @"class", selector, [NSString stringWithUTF8String:method_getTypeEncoding(methods[i]) ?: ""]];
                shown++; total++;
            }
            free(methods);
            if (shown == 0) [report appendFormat:@"  %@ methods: no matching selector\n", kind == 0 ? @"instance" : @"class"];
        }
        [report appendString:@"\n"];
    }
    [report appendFormat:@"匹配方法总数（受限显示）：%lu\n", (unsigned long)total];
    return report;
}

- (void)copyAvatarRuntimeReadOnlyReport {
    NSString *report = [self avatarRuntimeReadOnlyReport];
    UIPasteboard.generalPasteboard.string = report;
    [self showMessage:@"只读检查完成，报告已复制。请把报告粘贴发给我。没有调用任何微信私有方法。" title:@"PATCH052 检查完成"];
}

/// PATCH053: validate the native avatar factory against the exact runtime ABI.
/// This is an explicit, user-triggered, one-contact smoke test. It creates but
/// does not display or attach the returned view, and never installs a hook.
- (void)validateNativeAvatarFactoryForFirstContact {
    NSString *userName = self.visibleUserNames.firstObject;
    if (![userName isKindOfClass:NSString.class] || userName.length == 0) {
        [self showMessage:@"当前列表没有可用于验证的联系人。请先进入通讯录并确保列表已加载。" title:@"PATCH053 未执行"];
        return;
    }

    Class helper = NSClassFromString(@"MMHeadImageHelper");
    SEL selector = NSSelectorFromString(@"getContactHeadImageViewWithUsrName:headImgUrl:bAutoUpdate:bRoundCorner:");
    if (!helper || ![helper respondsToSelector:selector]) {
        [self showMessage:@"运行时未找到微信原生头像工厂方法，未执行调用。" title:@"PATCH053 接口不可用"];
        return;
    }

    NSMethodSignature *signature = [helper methodSignatureForSelector:selector];
    if (!signature || signature.numberOfArguments != 6) {
        [self showMessage:@"头像工厂方法参数数量与已记录 ABI 不一致，已拒绝调用。" title:@"PATCH053 ABI 校验失败"];
        return;
    }

    const char *returnType = signature.methodReturnType;
    while (returnType && (*returnType == 'r' || *returnType == 'n' || *returnType == 'N' ||
           *returnType == 'o' || *returnType == 'O' || *returnType == 'R' || *returnType == 'V')) returnType++;
    const char *arg2 = [signature getArgumentTypeAtIndex:2];
    const char *arg3 = [signature getArgumentTypeAtIndex:3];
    const char *arg4 = [signature getArgumentTypeAtIndex:4];
    const char *arg5 = [signature getArgumentTypeAtIndex:5];
    while (arg2 && (*arg2 == 'r' || *arg2 == 'n' || *arg2 == 'N' || *arg2 == 'o' || *arg2 == 'O' || *arg2 == 'R' || *arg2 == 'V')) arg2++;
    while (arg3 && (*arg3 == 'r' || *arg3 == 'n' || *arg3 == 'N' || *arg3 == 'o' || *arg3 == 'O' || *arg3 == 'R' || *arg3 == 'V')) arg3++;
    while (arg4 && (*arg4 == 'r' || *arg4 == 'n' || *arg4 == 'N' || *arg4 == 'o' || *arg4 == 'O' || *arg4 == 'R' || *arg4 == 'V')) arg4++;
    while (arg5 && (*arg5 == 'r' || *arg5 == 'n' || *arg5 == 'N' || *arg5 == 'o' || *arg5 == 'O' || *arg5 == 'R' || *arg5 == 'V')) arg5++;
    if (!returnType || *returnType != '@' || !arg2 || *arg2 != '@' ||
        !arg3 || *arg3 != '@' || !arg4 || *arg4 != 'B' || !arg5 || *arg5 != 'B') {
        [self showMessage:@"头像工厂 ABI 不符合已记录的 @、@、BOOL、BOOL 参数结构，已拒绝调用。" title:@"PATCH053 ABI 校验失败"];
        return;
    }

    // URL is deliberately nil: do not read or guess an unverified contact URL field.
    // Disable automatic update for this smoke test; request the native round style.
    id urlArgument = nil;
    BOOL autoUpdate = NO;
    BOOL roundCorner = YES;
    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
    invocation.target = helper;
    invocation.selector = selector;
    [invocation setArgument:&userName atIndex:2];
    [invocation setArgument:&urlArgument atIndex:3];
    [invocation setArgument:&autoUpdate atIndex:4];
    [invocation setArgument:&roundCorner atIndex:5];
    [invocation retainArguments];

    @try {
        [invocation invoke];
        __unsafe_unretained id rawView = nil;
        [invocation getReturnValue:&rawView];
        id createdView = rawView;
        if (!createdView) {
            [self showMessage:@"微信头像工厂方法已调用，但返回 nil。未修改联系人或界面。" title:@"PATCH053 验证结果"];
            return;
        }
        BOOL isUIKitView = [createdView isKindOfClass:UIView.class];
        NSString *className = NSStringFromClass([createdView class]);
        NSString *message = [NSString stringWithFormat:@"单联系人原生头像工厂调用完成。\n联系人：当前列表首位（用户名未复制）\n返回类型：%@\n是否为 UIView：%@\n自动更新参数：NO\n头像 URL 参数：nil\n圆角参数：YES\n\n本次仅创建并检查返回对象，没有显示、挂载或保存头像视图，也没有修改联系人。", className ?: @"(unknown)", isUIKitView ? @"是" : @"否"];
        [self showMessage:message title:@"PATCH053 验证结果"];
    } @catch (NSException *exception) {
        [self showMessage:[NSString stringWithFormat:@"原生头像工厂调用抛出异常：%@。本次没有修改联系人或界面。", exception.name ?: @"未知异常"] title:@"PATCH053 调用异常"];
    }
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
    [sheet addAction:[UIAlertAction actionWithTitle:@"头像接口只读检查（不调用）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf copyAvatarRuntimeReadOnlyReport]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"头像工厂单联系人验证（仅创建、不显示）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf validateNativeAvatarFactoryForFirstContact]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"单联系人头像显示验证（自动加载）" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { [weakSelf previewNativeAvatarForFirstContact]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"查看删除接口状态" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *msg = [WXContactOps deleteInterfaceAvailable] ? @"微信运行时存在目标删除方法，但参数枚举尚未验证，因此暂不执行删除。" : @"当前运行时未发现签名匹配的删除方法。";
        [weakSelf showMessage:msg title:@"删除功能保护"];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) { sheet.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItem; }
    [self presentViewController:sheet animated:YES completion:nil];
}



- (void)closeAvatarPreview:(id)sender {
    (void)sender;
    [self dismissViewControllerAnimated:YES completion:nil];
}

/// PATCH054: explicitly requested, single-contact native avatar preview.
/// The URL remains nil; WeChat's own view factory is asked to auto-update by username.
/// This never changes the contacts table or installs hooks.
- (void)previewNativeAvatarForFirstContact {
    NSString *userName = self.visibleUserNames.firstObject;
    if (![userName isKindOfClass:NSString.class] || userName.length == 0) {
        [self showMessage:@"当前列表没有可用于验证的联系人。请先确保通讯录列表已加载。" title:@"PATCH054 未执行"];
        return;
    }

    Class helper = NSClassFromString(@"MMHeadImageHelper");
    SEL selector = NSSelectorFromString(@"getContactHeadImageViewWithUsrName:headImgUrl:bAutoUpdate:bRoundCorner:");
    if (!helper || ![helper respondsToSelector:selector]) {
        [self showMessage:@"运行时未找到微信原生头像工厂方法，未执行调用。" title:@"PATCH054 接口不可用"];
        return;
    }

    NSMethodSignature *signature = [helper methodSignatureForSelector:selector];
    if (!signature || signature.numberOfArguments != 6) {
        [self showMessage:@"头像工厂方法参数数量与已记录 ABI 不一致，已拒绝调用。" title:@"PATCH054 ABI 校验失败"];
        return;
    }

    const char *returnType = signature.methodReturnType;
    const char *arg2 = [signature getArgumentTypeAtIndex:2];
    const char *arg3 = [signature getArgumentTypeAtIndex:3];
    const char *arg4 = [signature getArgumentTypeAtIndex:4];
    const char *arg5 = [signature getArgumentTypeAtIndex:5];
    while (returnType && strchr("rnNoORV", *returnType)) returnType++;
    while (arg2 && strchr("rnNoORV", *arg2)) arg2++;
    while (arg3 && strchr("rnNoORV", *arg3)) arg3++;
    while (arg4 && strchr("rnNoORV", *arg4)) arg4++;
    while (arg5 && strchr("rnNoORV", *arg5)) arg5++;
    if (!returnType || *returnType != '@' || !arg2 || *arg2 != '@' ||
        !arg3 || *arg3 != '@' || !arg4 || *arg4 != 'B' || !arg5 || *arg5 != 'B') {
        [self showMessage:@"头像工厂 ABI 与已记录的对象、对象、BOOL、BOOL 结构不一致，已拒绝调用。" title:@"PATCH054 ABI 校验失败"];
        return;
    }

    id urlArgument = nil;       // Do not read or guess an unverified contact URL field.
    BOOL autoUpdate = YES;      // Ask the native view to resolve/load the avatar for this username.
    BOOL roundCorner = YES;
    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
    invocation.target = helper;
    invocation.selector = selector;
    [invocation setArgument:&userName atIndex:2];
    [invocation setArgument:&urlArgument atIndex:3];
    [invocation setArgument:&autoUpdate atIndex:4];
    [invocation setArgument:&roundCorner atIndex:5];
    [invocation retainArguments];

    @try {
        [invocation invoke];
        __unsafe_unretained id rawView = nil;
        [invocation getReturnValue:&rawView];
        id createdObject = rawView;
        if (![createdObject isKindOfClass:UIView.class]) {
            [self showMessage:createdObject
                ? [NSString stringWithFormat:@"原生头像工厂返回了非 UIView 对象：%@。未显示任何内容。", NSStringFromClass([createdObject class])]
                : @"原生头像工厂返回 nil。未修改联系人或通讯录列表。"
                title:@"PATCH054 创建结果"];
            return;
        }

        UIView *avatarView = (UIView *)createdObject;
        UIViewController *preview = [UIViewController new];
        preview.title = @"单联系人头像预览";
        preview.view.backgroundColor = UIColor.systemBackgroundColor;
        preview.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose
                                                                                                 target:self
                                                                                                 action:@selector(closeAvatarPreview:)];
        UILabel *hint = [UILabel new];
        hint.translatesAutoresizingMaskIntoConstraints = NO;
        hint.numberOfLines = 0;
        hint.textAlignment = NSTextAlignmentCenter;
        hint.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
        hint.textColor = UIColor.secondaryLabelColor;
        hint.text = @"仅验证当前列表首位联系人。头像由微信原生视图按用户名尝试自动加载；本次不读取头像 URL、不修改联系人，也不改变通讯录列表。";
        avatarView.translatesAutoresizingMaskIntoConstraints = NO;
        avatarView.clipsToBounds = YES;
        [preview.view addSubview:avatarView];
        [preview.view addSubview:hint];
        [NSLayoutConstraint activateConstraints:@[
            [avatarView.centerXAnchor constraintEqualToAnchor:preview.view.centerXAnchor],
            [avatarView.centerYAnchor constraintEqualToAnchor:preview.view.centerYAnchor constant:-36.0],
            [avatarView.widthAnchor constraintEqualToConstant:112.0],
            [avatarView.heightAnchor constraintEqualToConstant:112.0],
            [hint.topAnchor constraintEqualToAnchor:avatarView.bottomAnchor constant:24.0],
            [hint.leadingAnchor constraintEqualToAnchor:preview.view.leadingAnchor constant:28.0],
            [hint.trailingAnchor constraintEqualToAnchor:preview.view.trailingAnchor constant:-28.0]
        ]];

        UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:preview];
        navigation.modalPresentationStyle = UIModalPresentationFormSheet;
        [self presentViewController:navigation animated:YES completion:nil];
    } @catch (NSException *exception) {
        [self showMessage:[NSString stringWithFormat:@"原生头像预览调用出现异常：%@。请关闭通讯录页面后重开微信，再反馈结果。", exception.name ?: @"未知异常"]
                    title:@"PATCH054 调用异常"];
    }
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
