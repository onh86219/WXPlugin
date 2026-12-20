#import "WXMessageOverride.h"

static NSString * const WXMessageOverrideErrorDomain = @"com.wxplugin.message-override";
static NSString * const WXMOArchiveVersion = @"version";
static NSString * const WXMOArchiveRecords = @"records";

static NSError *WXMOError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:WXMessageOverrideErrorDomain code:code
                            userInfo:@{NSLocalizedDescriptionKey: message ?: @"消息显示覆盖操作失败。"}];
}

/// Accept only actual strings before sending NSString selectors to caller-supplied objects.
static NSString *WXMONormalizedIdentifier(id value) {
    if (![value isKindOfClass:NSString.class]) return nil;
    NSString *normalized = [(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return normalized.length > 0 ? normalized : nil;
}

@implementation WXMessageOverrideRevision
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)init { if ((self = [super init])) { _text = @""; _editedAt = NSDate.date; } return self; }
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:self.text forKey:@"text"];
    [coder encodeObject:self.editedAt forKey:@"editedAt"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super init])) {
        _text = [coder decodeObjectOfClass:NSString.class forKey:@"text"] ?: @"";
        _editedAt = [coder decodeObjectOfClass:NSDate.class forKey:@"editedAt"] ?: NSDate.date;
    }
    return self;
}
@end

@implementation WXMessageOverrideRecord
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)init {
    if ((self = [super init])) {
        _conversationID = @""; _messageID = @""; _originalText = @""; _overrideText = @"";
        _capturedAt = NSDate.date; _updatedAt = NSDate.date; _enabled = YES; _revisions = @[];
    }
    return self;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:self.conversationID forKey:@"conversationID"];
    [coder encodeObject:self.messageID forKey:@"messageID"];
    [coder encodeObject:self.originalText forKey:@"originalText"];
    [coder encodeObject:self.overrideText forKey:@"overrideText"];
    [coder encodeObject:self.capturedAt forKey:@"capturedAt"];
    [coder encodeObject:self.updatedAt forKey:@"updatedAt"];
    [coder encodeBool:self.enabled forKey:@"enabled"];
    [coder encodeObject:self.revisions forKey:@"revisions"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super init])) {
        _conversationID = [coder decodeObjectOfClass:NSString.class forKey:@"conversationID"] ?: @"";
        _messageID = [coder decodeObjectOfClass:NSString.class forKey:@"messageID"] ?: @"";
        _originalText = [coder decodeObjectOfClass:NSString.class forKey:@"originalText"] ?: @"";
        _overrideText = [coder decodeObjectOfClass:NSString.class forKey:@"overrideText"] ?: @"";
        _capturedAt = [coder decodeObjectOfClass:NSDate.class forKey:@"capturedAt"] ?: NSDate.date;
        _updatedAt = [coder decodeObjectOfClass:NSDate.class forKey:@"updatedAt"] ?: NSDate.date;
        _enabled = [coder decodeBoolForKey:@"enabled"];
        NSSet *classes = [NSSet setWithObjects:NSArray.class, WXMessageOverrideRevision.class, nil];
        _revisions = [coder decodeObjectOfClasses:classes forKey:@"revisions"] ?: @[];
    }
    return self;
}
@end

@interface WXMessageOverrideStore ()
@property(nonatomic, strong) dispatch_queue_t queue;
@property(nonatomic, copy) NSString *filePath;
@property(nonatomic, copy) NSArray<WXMessageOverrideRecord *> *storedRecords;
@property(nonatomic) WXMessageOverrideStoreStatus storedStatus;
@end

@implementation WXMessageOverrideStore
+ (instancetype)sharedStore {
    // Avoid permanently caching an unusable path when Application Support is
    // temporarily unavailable; subsequent callers may retry construction.
    static WXMessageOverrideStore *store = nil;
    @synchronized (self) {
        if (store) return store;
        NSURL *base = [[[NSFileManager defaultManager] URLsForDirectory:NSApplicationSupportDirectory
                                                               inDomains:NSUserDomainMask] firstObject];
        if (!base) {
            NSLog(@"[WXPlugin] message override store unavailable: Application Support URL is nil");
            return nil;
        }
        NSURL *folder = [base URLByAppendingPathComponent:@"WXPlugin" isDirectory:YES];
        NSString *path = [[folder URLByAppendingPathComponent:@"message-overrides.archive"] path];
        if (path.length == 0) return nil;
        WXMessageOverrideStore *candidate = [[self alloc] initWithStoragePath:path];
        if (candidate.filePath.length > 0) store = candidate;
    }
    return store;
}
- (instancetype)initWithStoragePath:(NSString *)path {
    if ((self = [super init])) {
        _queue = dispatch_queue_create("com.wxplugin.message-override.store", DISPATCH_QUEUE_SERIAL);
        _filePath = [path copy] ?: @"";
        _storedRecords = @[];
        _storedStatus = WXMessageOverrideStoreStatusNotFound;
        [self reload];
    }
    return self;
}
- (NSArray<WXMessageOverrideRecord *> *)records {
    __block NSArray *snapshot = nil;
    dispatch_sync(self.queue, ^{
        NSMutableArray *copies = [NSMutableArray arrayWithCapacity:self.storedRecords.count];
        for (WXMessageOverrideRecord *old in self.storedRecords) {
            WXMessageOverrideRecord *copy = [WXMessageOverrideRecord new];
            copy.conversationID = old.conversationID; copy.messageID = old.messageID;
            copy.originalText = old.originalText; copy.overrideText = old.overrideText;
            copy.capturedAt = old.capturedAt; copy.updatedAt = old.updatedAt; copy.enabled = old.enabled;
            NSMutableArray *revisionCopies = [NSMutableArray arrayWithCapacity:old.revisions.count];
            for (WXMessageOverrideRevision *oldRevision in old.revisions) {
                WXMessageOverrideRevision *revision = [WXMessageOverrideRevision new];
                revision.text = oldRevision.text; revision.editedAt = oldRevision.editedAt;
                [revisionCopies addObject:revision];
            }
            copy.revisions = [revisionCopies copy];
            [copies addObject:copy];
        }
        snapshot = [copies copy];
    });
    return snapshot ?: @[];
}
- (WXMessageOverrideStoreStatus)status {
    __block WXMessageOverrideStoreStatus value;
    dispatch_sync(self.queue, ^{ value = self.storedStatus; });
    return value;
}
- (void)reload {
    dispatch_sync(self.queue, ^{
        if (self.filePath.length == 0) { self.storedStatus = WXMessageOverrideStoreStatusReadError; return; }
        NSFileManager *fm = NSFileManager.defaultManager;
        NSError *attributesError = nil;
        NSDictionary *attributes = [fm attributesOfItemAtPath:self.filePath error:&attributesError];
        if (!attributes) {
            BOOL definitelyMissing = [attributesError.domain isEqualToString:NSCocoaErrorDomain] &&
                                     attributesError.code == NSFileNoSuchFileError;
            if (definitelyMissing) {
                self.storedRecords = @[];
                self.storedStatus = WXMessageOverrideStoreStatusNotFound;
                return;
            }
            self.storedStatus = WXMessageOverrideStoreStatusReadError;
            NSLog(@"[WXPlugin] message override archive attributes could not be read: %@", attributesError);
            return;
        }
        if ([attributes[NSFileType] isEqualToString:NSFileTypeDirectory]) {
            self.storedStatus = WXMessageOverrideStoreStatusReadError;
            NSLog(@"[WXPlugin] message override archive path is a directory; writes are blocked");
            return;
        }
        NSError *readError = nil;
        NSData *data = [NSData dataWithContentsOfFile:self.filePath options:0 error:&readError];
        if (!data) {
            self.storedStatus = WXMessageOverrideStoreStatusReadError;
            NSLog(@"[WXPlugin] message override read failed: %@", readError);
            return;
        }
        NSSet *classes = [NSSet setWithObjects:NSDictionary.class, NSArray.class, NSNumber.class, NSString.class,
                          NSDate.class, WXMessageOverrideRecord.class, WXMessageOverrideRevision.class, nil];
        NSError *decodeError = nil;
        id root = [NSKeyedUnarchiver unarchivedObjectOfClasses:classes fromData:data error:&decodeError];
        if (![root isKindOfClass:NSDictionary.class] || ![root[WXMOArchiveVersion] isKindOfClass:NSNumber.class] ||
            [root[WXMOArchiveVersion] integerValue] != 1 || ![root[WXMOArchiveRecords] isKindOfClass:NSArray.class]) {
            self.storedStatus = WXMessageOverrideStoreStatusDecodeError;
            NSLog(@"[WXPlugin] message override decode failed: %@", decodeError);
            return;
        }
        NSMutableArray *valid = [NSMutableArray array];
        NSMutableSet *identityKeys = [NSMutableSet set];
        for (id item in root[WXMOArchiveRecords]) {
            if (![item isKindOfClass:WXMessageOverrideRecord.class]) {
                self.storedStatus = WXMessageOverrideStoreStatusDecodeError;
                return;
            }
            WXMessageOverrideRecord *record = item;
            // Validate every decoded field's runtime class before sending selectors such as -length.
            // Secure-coding class whitelists restrict classes, but do not guarantee field-level types.
            if (![record.conversationID isKindOfClass:NSString.class] || record.conversationID.length == 0 ||
                ![record.messageID isKindOfClass:NSString.class] || record.messageID.length == 0 ||
                ![record.originalText isKindOfClass:NSString.class] || record.originalText.length == 0 ||
                ![record.overrideText isKindOfClass:NSString.class] || record.overrideText.length == 0 ||
                ![record.capturedAt isKindOfClass:NSDate.class] ||
                ![record.updatedAt isKindOfClass:NSDate.class] ||
                ![record.revisions isKindOfClass:NSArray.class]) {
                self.storedStatus = WXMessageOverrideStoreStatusDecodeError;
                NSLog(@"[WXPlugin] message override archive contains invalid record fields");
                return;
            }
            for (id revisionObject in record.revisions) {
                if (![revisionObject isKindOfClass:WXMessageOverrideRevision.class] ||
                    ![((WXMessageOverrideRevision *)revisionObject).text isKindOfClass:NSString.class] ||
                    ![((WXMessageOverrideRevision *)revisionObject).editedAt isKindOfClass:NSDate.class]) {
                    self.storedStatus = WXMessageOverrideStoreStatusDecodeError;
                    NSLog(@"[WXPlugin] message override archive contains an invalid revision");
                    return;
                }
            }
            NSArray *identityKey = @[record.conversationID, record.messageID];
            if ([identityKeys containsObject:identityKey]) {
                self.storedStatus = WXMessageOverrideStoreStatusDecodeError;
                return;
            }
            [identityKeys addObject:identityKey];
            [valid addObject:record];
        }
        self.storedRecords = [valid copy];
        self.storedStatus = WXMessageOverrideStoreStatusLoaded;
    });
}
- (NSMutableArray<WXMessageOverrideRecord *> *)mutableRecordCopiesLocked {
    NSMutableArray *copies = [NSMutableArray arrayWithCapacity:self.storedRecords.count];
    for (WXMessageOverrideRecord *old in self.storedRecords) {
        WXMessageOverrideRecord *copy = [WXMessageOverrideRecord new];
        copy.conversationID = old.conversationID; copy.messageID = old.messageID;
        copy.originalText = old.originalText; copy.overrideText = old.overrideText;
        copy.capturedAt = old.capturedAt; copy.updatedAt = old.updatedAt;
        copy.enabled = old.enabled;
        NSMutableArray *revisionCopies = [NSMutableArray arrayWithCapacity:old.revisions.count];
        for (WXMessageOverrideRevision *oldRevision in old.revisions) {
            WXMessageOverrideRevision *revision = [WXMessageOverrideRevision new];
            revision.text = oldRevision.text; revision.editedAt = oldRevision.editedAt;
            [revisionCopies addObject:revision];
        }
        copy.revisions = [revisionCopies copy];
        [copies addObject:copy];
    }
    return copies;
}
- (BOOL)persistLocked:(NSArray<WXMessageOverrideRecord *> *)records error:(NSError **)error {
    // Only first-use and successfully loaded states are writable. This is
    // intentionally an allow-list so future/unknown states fail closed.
    if (self.storedStatus != WXMessageOverrideStoreStatusNotFound &&
        self.storedStatus != WXMessageOverrideStoreStatusLoaded) {
        if (error) *error = WXMOError(1, @"覆盖记录存储状态未通过健康检查，已禁止写入以保护原文件。");
        return NO;
    }
    NSDictionary *root = @{WXMOArchiveVersion:@1, WXMOArchiveRecords:records ?: @[]};
    NSError *archiveError = nil;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:root requiringSecureCoding:YES error:&archiveError];
    if (!data) { if (error) *error = archiveError ?: WXMOError(2, @"无法编码覆盖记录。"); return NO; }
    NSString *directory = [self.filePath stringByDeletingLastPathComponent];
    NSError *directoryError = nil;
    if (![[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:&directoryError]) {
        if (error) *error = directoryError;
        return NO;
    }
    NSError *writeError = nil;
    if (![data writeToFile:self.filePath options:NSDataWritingAtomic error:&writeError]) { if (error) *error = writeError; return NO; }
    self.storedRecords = [records copy] ?: @[];
    self.storedStatus = WXMessageOverrideStoreStatusLoaded;
    return YES;
}
- (BOOL)saveOverrideForConversationID:(NSString *)conversationID messageID:(NSString *)messageID originalText:(NSString *)originalText overrideText:(NSString *)overrideText error:(NSError **)error {
    @synchronized ([WXMessageOverrideStore class]) {
        [self reload];
    // Validate dynamic Objective-C inputs before invoking any NSString selector.
    NSString *cid = WXMONormalizedIdentifier(conversationID);
    NSString *mid = WXMONormalizedIdentifier(messageID);
    if (!cid || !mid ||
        ![originalText isKindOfClass:NSString.class] ||
        ![overrideText isKindOfClass:NSString.class] ||
        ((NSString *)originalText).length == 0 ||
        ((NSString *)overrideText).length == 0) {
        if (error) *error = WXMOError(3, @"会话标识、消息标识、原文快照和覆盖文本必须是有效的非空字符串。");
        return NO;
    }
    __block BOOL success = NO;
    __block NSError *blockError = nil;
    dispatch_sync(self.queue, ^{
        NSMutableArray *next = [self mutableRecordCopiesLocked];
        NSUInteger found = NSNotFound;
        for (NSUInteger i = 0; i < next.count; i++) {
            WXMessageOverrideRecord *record = next[i];
            if ([record.conversationID isEqualToString:cid] && [record.messageID isEqualToString:mid]) { found = i; break; }
        }
        WXMessageOverrideRecord *record = nil;
        if (found == NSNotFound) {
            record = [WXMessageOverrideRecord new];
            record.conversationID = cid; record.messageID = mid;
            record.originalText = [originalText copy]; record.capturedAt = NSDate.date;
            [next insertObject:record atIndex:0];
        } else {
            record = next[found];
            // Do not silently replace the original snapshot on later edits.
            if (![record.originalText isEqualToString:originalText]) {
                blockError = WXMOError(4, @"原文快照与首次记录不一致，拒绝覆盖，避免绑定到错误消息。");
                return;
            }
            WXMessageOverrideRevision *revision = [WXMessageOverrideRevision new];
            revision.text = record.overrideText; revision.editedAt = NSDate.date;
            record.revisions = [record.revisions arrayByAddingObject:revision];
        }
        record.overrideText = [overrideText copy]; record.updatedAt = NSDate.date; record.enabled = YES;
        success = [self persistLocked:next error:&blockError];
    });
    if (!success && error) *error = blockError;
    return success;

    }
}
- (BOOL)setOverrideEnabled:(BOOL)enabled conversationID:(NSString *)conversationID messageID:(NSString *)messageID error:(NSError **)error {
    @synchronized ([WXMessageOverrideStore class]) {
        [self reload];
    NSString *cid = WXMONormalizedIdentifier(conversationID);
    NSString *mid = WXMONormalizedIdentifier(messageID);
    if (!cid || !mid) {
        if (error) *error = WXMOError(7, @"会话标识和消息标识必须是有效的非空字符串。");
        return NO;
    }
    __block BOOL success = NO;
    __block NSError *blockError = nil;
    dispatch_sync(self.queue, ^{
        if (self.storedStatus != WXMessageOverrideStoreStatusLoaded &&
            self.storedStatus != WXMessageOverrideStoreStatusNotFound) {
            blockError = WXMOError(1, @"覆盖记录存储状态未通过健康检查，已禁止操作以保护原文件。");
            return;
        }
        NSMutableArray *next = [self mutableRecordCopiesLocked];
        for (WXMessageOverrideRecord *record in next) {
            if ([record.conversationID isEqualToString:cid] && [record.messageID isEqualToString:mid]) {
                // An idempotent request is successful but must not rewrite the archive or timestamp.
                if (record.enabled == enabled) {
                    success = YES;
                    return;
                }
                record.enabled = enabled;
                record.updatedAt = NSDate.date;
                success = [self persistLocked:next error:&blockError];
                return;
            }
        }
        if (error) *error = WXMOError(5, @"找不到对应的消息覆盖记录。");
    });
    if (!success && error) *error = blockError;
    return success;

    }
}
- (BOOL)restoreOriginalForConversationID:(NSString *)conversationID messageID:(NSString *)messageID error:(NSError **)error {
    @synchronized ([WXMessageOverrideStore class]) {
        [self reload];
    NSString *cid = WXMONormalizedIdentifier(conversationID);
    NSString *mid = WXMONormalizedIdentifier(messageID);
    if (!cid || !mid) {
        if (error) *error = WXMOError(7, @"会话标识和消息标识必须是有效的非空字符串。");
        return NO;
    }
    __block BOOL success = NO;
    __block NSError *blockError = nil;
    dispatch_sync(self.queue, ^{
        if (self.storedStatus != WXMessageOverrideStoreStatusLoaded &&
            self.storedStatus != WXMessageOverrideStoreStatusNotFound) {
            blockError = WXMOError(1, @"覆盖记录存储状态未通过健康检查，已禁止操作以保护原文件。");
            return;
        }
        NSMutableArray *next = [self mutableRecordCopiesLocked];
        BOOL found = NO;
        for (WXMessageOverrideRecord *record in next) {
            if ([record.conversationID isEqualToString:cid] && [record.messageID isEqualToString:mid]) {
                found = YES;
                BOOL textNeedsRestore = ![record.overrideText isEqualToString:record.originalText];
                BOOL enabledNeedsRestore = record.enabled;
                // Already restored: report a successful no-op without adding history or writing.
                if (!textNeedsRestore && !enabledNeedsRestore) {
                    success = YES;
                    return;
                }
                // Preserve the previous override only when the displayed text actually changes.
                if (textNeedsRestore) {
                    WXMessageOverrideRevision *revision = [WXMessageOverrideRevision new];
                    revision.text = record.overrideText;
                    revision.editedAt = NSDate.date;
                    record.revisions = [record.revisions arrayByAddingObject:revision];
                }
                record.overrideText = record.originalText;
                record.enabled = NO;
                record.updatedAt = NSDate.date;
                break;
            }
        }
        if (!found) { blockError = WXMOError(6, @"找不到对应的消息覆盖记录。"); return; }
        success = [self persistLocked:next error:&blockError];
    });
    if (!success && error) *error = blockError;
    return success;

    }
}
@end

@interface WXMessageOverrideViewController ()
@property(nonatomic, strong) WXMessageOverrideStore *store;
@end

@implementation WXMessageOverrideViewController
- (NSString *)storageStatusText {
    switch (self.store.status) {
        case WXMessageOverrideStoreStatusLoaded: return @"正常";
        case WXMessageOverrideStoreStatusNotFound: return @"首次使用，尚无本地数据";
        case WXMessageOverrideStoreStatusReadError: return @"读取失败，已禁止写入";
        case WXMessageOverrideStoreStatusDecodeError: return @"归档损坏，已禁止写入并保留原文件";
        default: return @"未知状态";
    }
}
- (void)presentStoreError:(NSError *)error title:(NSString *)title {
    if (!error || !self.viewIfLoaded.window) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title ?: @"操作失败"
                                                                   message:error.localizedDescription ?: @"本地存储操作未完成。"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (instancetype)initWithStore:(WXMessageOverrideStore *)store {
    if (!store) return nil;
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) { _store = store; self.title = @"消息显示修改"; }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addTestRecord)];
    self.tableView.rowHeight = UITableViewAutomaticDimension; self.tableView.estimatedRowHeight = 92;
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self.tableView reloadData]; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section == 0 ? 1 : self.store.records.count; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { return section == 1 ? @"覆盖记录（测试数据）" : nil; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"WXMessageOverrideCell"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"WXMessageOverrideCell"];
    cell.textLabel.numberOfLines = 0; cell.detailTextLabel.numberOfLines = 0; cell.selectionStyle = UITableViewCellSelectionStyleNone;
    if (indexPath.section == 0) {
        cell.textLabel.text = @"显示层覆盖管理 · 尚未接入微信聊天气泡";
        cell.detailTextLabel.text = [NSString stringWithFormat:@"存储状态：%@。记录只保存在插件独立文件中；当前界面不会读取或修改微信真实消息。", [self storageStatusText]];
        cell.accessoryType = UITableViewCellAccessoryNone;
    } else {
        WXMessageOverrideRecord *record = self.store.records[indexPath.row];
        cell.textLabel.text = [NSString stringWithFormat:@"会话：%@\n消息：%@ · %@", record.conversationID, record.messageID, record.enabled ? @"覆盖启用" : @"覆盖停用"];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"原文快照：%@\n显示文本：%@\n修订次数：%lu", record.originalText, record.overrideText, (unsigned long)record.revisions.count];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}
- (void)addTestRecord {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"添加覆盖测试记录" message:@"必须填写稳定会话 ID、稳定消息 ID、原文快照和显示文本。此操作不会连接微信消息。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.placeholder = @"会话 ID"; }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.placeholder = @"消息 ID"; }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.placeholder = @"原文快照"; }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.placeholder = @"希望显示的文本"; }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak __typeof__(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"保存测试记录" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSArray<UITextField *> *fields = alert.textFields;
        NSError *error = nil;
        [weakSelf.store saveOverrideForConversationID:fields[0].text messageID:fields[1].text originalText:fields[2].text overrideText:fields[3].text error:&error];
        [weakSelf.tableView reloadData];
        if (error) { UIAlertController *failure = [UIAlertController alertControllerWithTitle:@"保存失败" message:error.localizedDescription preferredStyle:UIAlertControllerStyleAlert]; [failure addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]]; [weakSelf presentViewController:failure animated:YES completion:nil]; }
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1) return;
    WXMessageOverrideRecord *record = self.store.records[indexPath.row];
    NSMutableString *history = [NSMutableString stringWithString:@"原文快照不会被修改。\n修订历史："];
    if (!record.revisions.count) [history appendString:@"无"];
    for (WXMessageOverrideRevision *revision in record.revisions) [history appendFormat:@"\n%@：%@", [NSDateFormatter localizedStringFromDate:revision.editedAt dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle], revision.text];
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"覆盖记录" message:history preferredStyle:UIAlertControllerStyleActionSheet];
    __weak __typeof__(self) weakSelf = self;
    [menu addAction:[UIAlertAction actionWithTitle:@"编辑显示文本" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        UIAlertController *editor = [UIAlertController alertControllerWithTitle:@"编辑覆盖文本" message:@"原文快照保持不变；本次修改会追加修订历史。" preferredStyle:UIAlertControllerStyleAlert];
        [editor addTextFieldWithConfigurationHandler:^(UITextField *field) { field.text = record.overrideText; }];
        [editor addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        [editor addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *saveAction) {
            NSError *error = nil;
            [weakSelf.store saveOverrideForConversationID:record.conversationID messageID:record.messageID originalText:record.originalText overrideText:editor.textFields.firstObject.text error:&error];
            [weakSelf.tableView reloadData];
            if (error) [weakSelf presentStoreError:error title:@"编辑覆盖文本失败"];
        }]];
        [weakSelf presentViewController:editor animated:YES completion:nil];
    }]];
    [menu addAction:[UIAlertAction actionWithTitle:record.enabled ? @"停用覆盖" : @"启用覆盖" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) { NSError *error=nil; [weakSelf.store setOverrideEnabled:!record.enabled conversationID:record.conversationID messageID:record.messageID error:&error]; [weakSelf.tableView reloadData]; if(error) [weakSelf presentStoreError:error title:@"修改覆盖状态失败"]; }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"还原原文（保留修订记录）" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) { NSError *error=nil; [weakSelf.store restoreOriginalForConversationID:record.conversationID messageID:record.messageID error:&error]; [weakSelf.tableView reloadData]; if(error) [weakSelf presentStoreError:error title:@"还原原文失败"]; }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    menu.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItem;
    [self presentViewController:menu animated:YES completion:nil];
}
@end
