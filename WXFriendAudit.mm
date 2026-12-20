#import "WXFriendAudit.h"
#import <dispatch/dispatch.h>

static NSString * const WXFriendAuditErrorDomain = @"com.wxplugin.friend-audit";

@implementation WXFriendAuditRecord
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:self.userName forKey:@"userName"];
    [coder encodeObject:self.displayName forKey:@"displayName"];
    [coder encodeObject:self.evidenceNote forKey:@"evidenceNote"];
    [coder encodeObject:self.updatedAt forKey:@"updatedAt"];
    [coder encodeInteger:self.status forKey:@"status"];
    [coder encodeBool:self.excluded forKey:@"excluded"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super init])) {
        _userName = [coder decodeObjectOfClass:NSString.class forKey:@"userName"] ?: @"";
        _displayName = [coder decodeObjectOfClass:NSString.class forKey:@"displayName"] ?: @"";
        _evidenceNote = [coder decodeObjectOfClass:NSString.class forKey:@"evidenceNote"] ?: @"";
        _updatedAt = [coder decodeObjectOfClass:NSDate.class forKey:@"updatedAt"] ?: NSDate.date;
        NSInteger value = [coder decodeIntegerForKey:@"status"];
        _status = (value >= WXFriendAuditStatusUnreviewed && value <= WXFriendAuditStatusPossiblyUnavailable) ? (WXFriendAuditStatus)value : WXFriendAuditStatusUnreviewed;
        _excluded = [coder decodeBoolForKey:@"excluded"];
    }
    return self;
}
@end

@interface WXFriendAuditStore ()
@property(nonatomic, copy) NSString *filePath;
@property(nonatomic, copy) NSArray<WXFriendAuditRecord *> *storedRecords;
@property(nonatomic, strong) dispatch_queue_t ioQueue;
@property(nonatomic) BOOL loadFailed;
@end

@implementation WXFriendAuditStore
+ (instancetype)sharedStore {
    // Retry only when construction could not establish a storage path.
    // A valid-path instance with a corrupt archive must remain cached so its
    // read-only failure state is preserved and is not repeatedly re-created.
    static WXFriendAuditStore *store = nil;
    @synchronized (self) {
        if (store) return store;
        WXFriendAuditStore *candidate = [[self alloc] init];
        if (candidate.filePath.length > 0) store = candidate;
    }
    return store;
}
- (instancetype)init {
    if ((self = [super init])) {
        _ioQueue = dispatch_queue_create("com.wxplugin.friend-audit.store", DISPATCH_QUEUE_SERIAL);
        NSURL *base = [[[NSFileManager defaultManager] URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask] firstObject];
        NSURL *folder = base ? [base URLByAppendingPathComponent:@"WXPlugin" isDirectory:YES] : nil;
        NSError *directoryError = nil;
        if (!folder || ![[NSFileManager defaultManager] createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:&directoryError]) {
            _filePath = @"";
            _storedRecords = @[];
            _loadFailed = YES;
            NSLog(@"[WXPlugin] friend audit directory creation failed: %@", directoryError);
            return self;
        }
        _filePath = [[folder URLByAppendingPathComponent:@"friend-audit.archive"] path];
        _storedRecords = @[];
        [self reload];
    }
    return self;
}

- (WXFriendAuditRecord *)copyRecord:(WXFriendAuditRecord *)source {
    WXFriendAuditRecord *copy = [WXFriendAuditRecord new];
    copy.userName = [source.userName copy] ?: @"";
    copy.displayName = [source.displayName copy] ?: @"";
    copy.evidenceNote = [source.evidenceNote copy] ?: @"";
    copy.updatedAt = [source.updatedAt copy] ?: NSDate.date;
    copy.status = source.status;
    copy.excluded = source.excluded;
    return copy;
}

- (BOOL)isAvailable {
    __block BOOL available = NO;
    dispatch_sync(self.ioQueue, ^{ available = self.filePath.length > 0 && !self.loadFailed; });
    return available;
}

- (NSArray<WXFriendAuditRecord *> *)records {
    __block NSArray *snapshot = nil;
    dispatch_sync(self.ioQueue, ^{
        NSMutableArray *copies = [NSMutableArray arrayWithCapacity:self.storedRecords.count];
        for (WXFriendAuditRecord *record in self.storedRecords) [copies addObject:[self copyRecord:record]];
        snapshot = [copies copy];
    });
    return snapshot ?: @[];
}

- (void)reload {
    dispatch_sync(self.ioQueue, ^{
        if (!self.filePath.length) { self.loadFailed = YES; return; }
        NSFileManager *manager = [NSFileManager defaultManager];
        NSError *attributesError = nil;
        NSDictionary *attributes = [manager attributesOfItemAtPath:self.filePath error:&attributesError];
        if (!attributes) {
            BOOL definitelyMissing = [attributesError.domain isEqualToString:NSCocoaErrorDomain] &&
                                     attributesError.code == NSFileNoSuchFileError;
            if (definitelyMissing) {
                self.storedRecords = @[];
                self.loadFailed = NO;
                return;
            }
            self.loadFailed = YES;
            NSLog(@"[WXPlugin] friend audit archive attributes failed; writes locked: %@", attributesError);
            return;
        }
        if ([attributes[NSFileType] isEqualToString:NSFileTypeDirectory]) {
            self.loadFailed = YES;
            NSLog(@"[WXPlugin] friend audit archive path is a directory; writes locked");
            return;
        }
        NSError *readError = nil;
        NSData *data = [NSData dataWithContentsOfFile:self.filePath options:0 error:&readError];
        if (!data.length) {
            self.loadFailed = YES;
            NSLog(@"[WXPlugin] friend audit archive read failed: %@", readError);
            return;
        }
        NSError *decodeError = nil;
        NSSet *classes = [NSSet setWithObjects:NSArray.class, WXFriendAuditRecord.class, NSString.class, NSDate.class, nil];
        id value = [NSKeyedUnarchiver unarchivedObjectOfClasses:classes fromData:data error:&decodeError];
        if (![value isKindOfClass:NSArray.class]) {
            self.loadFailed = YES;
            NSLog(@"[WXPlugin] friend audit archive decode failed: %@", decodeError);
            return;
        }
        NSMutableArray *validated = [NSMutableArray array];
        NSMutableSet *seen = [NSMutableSet set];
        for (id item in value) {
            if (![item isKindOfClass:WXFriendAuditRecord.class]) { self.loadFailed = YES; return; }
            WXFriendAuditRecord *record = item;
            if (![record.userName isKindOfClass:NSString.class] || !record.userName.length || [seen containsObject:record.userName] ||
                ![record.displayName isKindOfClass:NSString.class] || ![record.evidenceNote isKindOfClass:NSString.class] ||
                ![record.updatedAt isKindOfClass:NSDate.class] || record.status < WXFriendAuditStatusUnreviewed || record.status > WXFriendAuditStatusPossiblyUnavailable) {
                self.loadFailed = YES;
                NSLog(@"[WXPlugin] friend audit archive contains invalid or duplicate records; writes locked");
                return;
            }
            [seen addObject:record.userName];
            [validated addObject:[self copyRecord:record]];
        }
        self.storedRecords = [validated copy];
        self.loadFailed = NO;
    });
}

- (BOOL)persistRecords:(NSArray<WXFriendAuditRecord *> *)records error:(NSError **)error {
    if (!self.filePath.length || self.loadFailed) {
        if (error) *error = [NSError errorWithDomain:WXFriendAuditErrorDomain code:3 userInfo:@{NSLocalizedDescriptionKey:@"好友检测归档不可用；为保护原始数据，已禁止写入。"}];
        return NO;
    }
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:records requiringSecureCoding:YES error:error];
    if (!data) return NO;
    return [data writeToFile:self.filePath options:NSDataWritingAtomic error:error];
}

- (BOOL)upsertRecord:(WXFriendAuditRecord *)record error:(NSError **)error {
    @synchronized ([WXFriendAuditStore class]) {
        [self reload];
    if (![record isKindOfClass:WXFriendAuditRecord.class] ||
        ![record.userName isKindOfClass:NSString.class] || !record.userName.length ||
        ![record.displayName isKindOfClass:NSString.class] ||
        ![record.evidenceNote isKindOfClass:NSString.class] ||
        record.status < WXFriendAuditStatusUnreviewed || record.status > WXFriendAuditStatusPossiblyUnavailable) {
        if (error) *error = [NSError errorWithDomain:WXFriendAuditErrorDomain code:1 userInfo:@{NSLocalizedDescriptionKey:@"好友记录字段无效，无法保存。"}];
        return NO;
    }
    __block BOOL success = NO;
    __block NSError *blockError = nil;
    dispatch_sync(self.ioQueue, ^{
        WXFriendAuditRecord *candidate = [self copyRecord:record];
        candidate.updatedAt = NSDate.date;
        NSMutableArray *next = [self.storedRecords mutableCopy];
        NSUInteger index = [next indexOfObjectPassingTest:^BOOL(WXFriendAuditRecord *item, NSUInteger idx, BOOL *stop) { (void)idx; (void)stop; return [item.userName isEqualToString:candidate.userName]; }];
        if (index == NSNotFound) [next addObject:candidate]; else next[index] = candidate;
        if ([self persistRecords:next error:&blockError]) { self.storedRecords = [next copy]; success = YES; }
    });
    if (error && blockError) *error = blockError;
    return success;

    }
}

- (BOOL)setStatus:(WXFriendAuditStatus)status forUserName:(NSString *)userName error:(NSError **)error {
    @synchronized ([WXFriendAuditStore class]) {
        [self reload];
    if (![userName isKindOfClass:NSString.class] || userName.length == 0) {
        if (error) *error = [NSError errorWithDomain:WXFriendAuditErrorDomain code:6 userInfo:@{NSLocalizedDescriptionKey:@"微信用户名不能为空。"}];
        return NO;
    }
    if (status < WXFriendAuditStatusUnreviewed || status > WXFriendAuditStatusPossiblyUnavailable) {
        if (error) *error = [NSError errorWithDomain:WXFriendAuditErrorDomain code:4 userInfo:@{NSLocalizedDescriptionKey:@"无效的复核状态。"}];
        return NO;
    }
    __block BOOL success = NO;
    __block NSError *blockError = nil;
    dispatch_sync(self.ioQueue, ^{
        NSMutableArray *next = [NSMutableArray arrayWithCapacity:self.storedRecords.count];
        BOOL found = NO;
        for (WXFriendAuditRecord *old in self.storedRecords) {
            WXFriendAuditRecord *copy = [self copyRecord:old];
            if ([copy.userName isEqualToString:userName]) { copy.status = status; copy.updatedAt = NSDate.date; found = YES; }
            [next addObject:copy];
        }
        if (!found) { blockError = [NSError errorWithDomain:WXFriendAuditErrorDomain code:5 userInfo:@{NSLocalizedDescriptionKey:@"找不到对应的好友检测记录。"}]; return; }
        if ([self persistRecords:next error:&blockError]) { self.storedRecords = [next copy]; success = YES; }
    });
    if (error && blockError) *error = blockError;
    return success;

    }
}

- (BOOL)setExcluded:(BOOL)excluded forUserName:(NSString *)userName error:(NSError **)error {
    @synchronized ([WXFriendAuditStore class]) {
        [self reload];
    if (![userName isKindOfClass:NSString.class] || userName.length == 0) {
        if (error) *error = [NSError errorWithDomain:WXFriendAuditErrorDomain code:6 userInfo:@{NSLocalizedDescriptionKey:@"微信用户名不能为空。"}];
        return NO;
    }
    __block BOOL success = NO;
    __block NSError *blockError = nil;
    dispatch_sync(self.ioQueue, ^{
        NSMutableArray *next = [NSMutableArray arrayWithCapacity:self.storedRecords.count];
        BOOL found = NO;
        for (WXFriendAuditRecord *old in self.storedRecords) {
            WXFriendAuditRecord *copy = [self copyRecord:old];
            if ([copy.userName isEqualToString:userName]) { copy.excluded = excluded; copy.updatedAt = NSDate.date; found = YES; }
            [next addObject:copy];
        }
        if (!found) { blockError = [NSError errorWithDomain:WXFriendAuditErrorDomain code:5 userInfo:@{NSLocalizedDescriptionKey:@"找不到对应的好友检测记录。"}]; return; }
        if ([self persistRecords:next error:&blockError]) { self.storedRecords = [next copy]; success = YES; }
    });
    if (error && blockError) *error = blockError;
    return success;

    }
}

- (BOOL)removeRecordForUserName:(NSString *)userName error:(NSError **)error {
    @synchronized ([WXFriendAuditStore class]) {
        [self reload];
    if (![userName isKindOfClass:NSString.class] || userName.length == 0) {
        if (error) *error = [NSError errorWithDomain:WXFriendAuditErrorDomain code:6
            userInfo:@{NSLocalizedDescriptionKey:@"微信用户名不能为空。"}];
        return NO;
    }
    __block BOOL success = NO;
    __block NSError *blockError = nil;
    dispatch_sync(self.ioQueue, ^{
        NSMutableArray *next = [NSMutableArray array];
        BOOL found = NO;
        for (WXFriendAuditRecord *item in self.storedRecords) {
            if ([item.userName isEqualToString:userName]) { found = YES; continue; }
            [next addObject:[self copyRecord:item]];
        }
        if (!found) {
            blockError = [NSError errorWithDomain:WXFriendAuditErrorDomain code:5
                userInfo:@{NSLocalizedDescriptionKey:@"找不到对应的好友检测记录。"}];
            return;
        }
        if ([self persistRecords:next error:&blockError]) { self.storedRecords = [next copy]; success = YES; }
    });
    if (error && blockError) *error = blockError;
    return success;

    }
}
@end

@interface WXFriendAuditViewController ()
@property(nonatomic, strong) WXFriendAuditStore *store;
@property(nonatomic, copy) NSArray<WXFriendAuditRecord *> *visibleRecords;
@end

@implementation WXFriendAuditViewController
- (instancetype)initWithStore:(WXFriendAuditStore *)store {
    if (!store) return nil;
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) { _store = store; _visibleRecords = store.records; self.title = @"好友检测记录"; }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"添加记录" style:UIBarButtonItemStylePlain target:self action:@selector(addRecord)];
    self.tableView.rowHeight = UITableViewAutomaticDimension; self.tableView.estimatedRowHeight = 72;
    self.tableView.tableHeaderView = [self warningHeader];
    self.navigationItem.rightBarButtonItem.enabled = self.store.isAvailable;
}
- (UIView *)warningHeader {
    BOOL available = self.store.isAvailable;
    NSString *storageText = available ? @"本地记录存储正常。" : @"本地记录读取失败或存储路径不可用；为保护原始数据，当前已禁止写入。请检查存储空间或权限后重启插件。";
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), available ? 96 : 132)];
    label.text = [NSString stringWithFormat:@"%@\n检测结果仅供人工复核。单次消息失败、网络异常或缓存缺失均不能证明对方已删除或拉黑你。本页面不自动发送探测消息。", storageText];
    label.numberOfLines = 0; label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote]; label.textColor = UIColor.secondaryLabelColor;
    label.backgroundColor = UIColor.secondarySystemGroupedBackgroundColor; label.layoutMargins = UIEdgeInsetsMake(12, 16, 12, 16);
    return label;
}
- (NSString *)statusText:(WXFriendAuditStatus)status {
    switch (status) {
        case WXFriendAuditStatusAppearsNormal: return @"目前看起来正常（人工标记）";
        case WXFriendAuditStatusNeedsReview: return @"待复核";
        case WXFriendAuditStatusPossiblyUnavailable: return @"可能不可用（不代表已删除/拉黑）";
        default: return @"未检查";
    }
}
- (void)reloadRows {
    self.visibleRecords = self.store.records;
    self.navigationItem.rightBarButtonItem.enabled = self.store.isAvailable;
    self.tableView.tableHeaderView = [self warningHeader];
    [self.tableView reloadData];
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { (void)tableView; (void)section; return self.visibleRecords.count; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *reuse = @"WXFriendAuditRow"; UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:reuse];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuse];
    WXFriendAuditRecord *record = self.visibleRecords[indexPath.row];
    cell.textLabel.text = record.displayName.length ? record.displayName : record.userName;
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@%@\n%@", [self statusText:record.status], record.excluded ? @" · 已从检测名单剔除" : @"", record.evidenceNote ?: @""];
    cell.detailTextLabel.numberOfLines = 0; cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES]; WXFriendAuditRecord *record = self.visibleRecords[indexPath.row];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:record.userName message:@"请选择人工复核状态。此处不会执行微信好友探测或删除操作。" preferredStyle:UIAlertControllerStyleActionSheet];
    __weak __typeof__(self) weakSelf = self;
    NSArray *titles = @[@"未检查", @"目前看起来正常", @"待复核", @"可能不可用（非确定结论）"];
    for (NSInteger i = 0; i < titles.count; i++) [sheet addAction:[UIAlertAction actionWithTitle:titles[i] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { NSError *error = nil; if (![weakSelf.store setStatus:(WXFriendAuditStatus)i forUserName:record.userName error:&error]) [weakSelf showError:error]; [weakSelf reloadRows]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:record.excluded ? @"恢复到检测名单" : @"从检测名单剔除" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { NSError *error = nil; if (![weakSelf.store setExcluded:!record.excluded forUserName:record.userName error:&error]) [weakSelf showError:error]; [weakSelf reloadRows]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"删除本地记录" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) { NSError *error = nil; if (![weakSelf.store removeRecordForUserName:record.userName error:&error]) [weakSelf showError:error]; [weakSelf reloadRows]; }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) { sheet.popoverPresentationController.sourceView = self.view; sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1); }
    [self presentViewController:sheet animated:YES completion:nil];
}
- (void)addRecord {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"添加好友检测记录" message:@"仅建立本地复核条目，不会自动检测或发送消息。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *f) { f.placeholder = @"微信用户名（必填）"; f.autocapitalizationType = UITextAutocapitalizationTypeNone; }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *f) { f.placeholder = @"显示名称（可选）"; }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *f) { f.placeholder = @"证据/备注（可选）"; }];
    __weak __typeof__(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSString *user = [alert.textFields[0].text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!user.length) { [weakSelf showError:[NSError errorWithDomain:WXFriendAuditErrorDomain code:2 userInfo:@{NSLocalizedDescriptionKey:@"微信用户名不能为空。"}]]; return; }
        WXFriendAuditRecord *record = [WXFriendAuditRecord new]; record.userName = user; record.displayName = alert.textFields[1].text ?: @""; record.evidenceNote = alert.textFields[2].text ?: @""; record.status = WXFriendAuditStatusUnreviewed;
        NSError *error = nil; if (![weakSelf.store upsertRecord:record error:&error]) [weakSelf showError:error]; [weakSelf reloadRows];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)showError:(NSError *)error { UIAlertController *a = [UIAlertController alertControllerWithTitle:@"保存失败" message:error.localizedDescription preferredStyle:UIAlertControllerStyleAlert]; [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]]; [self presentViewController:a animated:YES completion:nil]; }
@end
