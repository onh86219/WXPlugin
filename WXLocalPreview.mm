#import "WXLocalPreview.h"

static NSString * const WXLocalPreviewErrorDomain = @"com.wxplugin.local-preview";

static NSError *WXLocalPreviewMakeError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:WXLocalPreviewErrorDomain code:code
                            userInfo:@{NSLocalizedDescriptionKey: message ?: @"本地记录操作失败。"}];
}

@implementation WXLocalPreviewRecord
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)init {
    if ((self = [super init])) {
        _recordID = NSUUID.UUID.UUIDString;
        _userName = @"";
        _text = @"";
        _createdAt = NSDate.date;
        _originLabel = @"本地模拟/测试（非微信真实消息）";
    }
    return self;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:self.recordID forKey:@"recordID"];
    [coder encodeObject:self.userName forKey:@"user"];
    [coder encodeObject:self.text forKey:@"text"];
    [coder encodeObject:self.createdAt forKey:@"date"];
    [coder encodeObject:self.originLabel forKey:@"origin"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [super init])) {
        NSString *recordID = [coder decodeObjectOfClass:NSString.class forKey:@"recordID"];
        // Older V0.27 archives did not contain recordID. Assign an ID during one-time migration.
        _recordID = recordID.length ? [recordID copy] : NSUUID.UUID.UUIDString;
        _userName = [[coder decodeObjectOfClass:NSString.class forKey:@"user"] copy];
        _text = [[coder decodeObjectOfClass:NSString.class forKey:@"text"] copy];
        _createdAt = [[coder decodeObjectOfClass:NSDate.class forKey:@"date"] copy];
        _originLabel = [[coder decodeObjectOfClass:NSString.class forKey:@"origin"] copy];
    }
    return self;
}
- (id)copyWithZone:(NSZone *)zone {
    WXLocalPreviewRecord *copy = [[[self class] allocWithZone:zone] init];
    copy.recordID = self.recordID;
    copy.userName = self.userName;
    copy.text = self.text;
    copy.createdAt = self.createdAt;
    copy.originLabel = self.originLabel;
    return copy;
}
@end

@interface WXLocalPreviewStore ()
@property(nonatomic, strong) dispatch_queue_t queue;
@property(nonatomic, copy) NSString *filePath;
@property(nonatomic, copy) NSArray<WXLocalPreviewRecord *> *storedRecords;
@property(nonatomic, assign) WXLocalPreviewLoadState storedLoadState;
@property(nonatomic, strong, nullable) NSError *storedLoadError;
@end

@implementation WXLocalPreviewStore
+ (instancetype)sharedStore {
    // Cache only instances with a usable storage path. If directory creation
    // failed transiently, a later request is allowed to retry initialization.
    static WXLocalPreviewStore *store = nil;
    @synchronized (self) {
        if (store) return store;
        WXLocalPreviewStore *candidate = [[self alloc] init];
        if (candidate.filePath.length > 0) store = candidate;
    }
    return store;
}
- (instancetype)init {
    if ((self = [super init])) {
        _queue = dispatch_queue_create("com.wxplugin.local-preview.store", DISPATCH_QUEUE_SERIAL);
        _storedRecords = @[];
        _storedLoadState = WXLocalPreviewLoadStateNotLoaded;

        NSFileManager *fileManager = [NSFileManager defaultManager];
        NSURL *base = [[fileManager URLsForDirectory:NSApplicationSupportDirectory
                                           inDomains:NSUserDomainMask] firstObject];
        NSURL *directory = base ? [base URLByAppendingPathComponent:@"WXPlugin" isDirectory:YES] : nil;
        NSError *directoryError = nil;
        BOOL directoryOK = directory && [fileManager createDirectoryAtURL:directory
                                                   withIntermediateDirectories:YES
                                                                    attributes:nil
                                                                         error:&directoryError];
        if (!directoryOK) {
            // Keep the path empty so sharedStore does not cache this unavailable
            // instance; a later call can retry after a transient filesystem error.
            _filePath = @"";
            _storedLoadState = WXLocalPreviewLoadStateUnavailable;
            _storedLoadError = directoryError ?: WXLocalPreviewMakeError(10, @"无法定位或创建本地记录目录。");
            return self;
        }
        _filePath = [[directory URLByAppendingPathComponent:@"local-preview.archive"] path];
        if (_filePath.length == 0) {
            _storedLoadState = WXLocalPreviewLoadStateUnavailable;
            _storedLoadError = WXLocalPreviewMakeError(10, @"本地记录文件路径不可用。");
            return self;
        }
        [self reload];
    }
    return self;
}

- (NSArray<WXLocalPreviewRecord *> *)records {
    __block NSArray *snapshot = nil;
    dispatch_sync(self.queue, ^{
        NSMutableArray *copies = [NSMutableArray arrayWithCapacity:self.storedRecords.count];
        for (WXLocalPreviewRecord *record in self.storedRecords) [copies addObject:[record copy]];
        snapshot = [copies copy];
    });
    return snapshot ?: @[];
}

- (WXLocalPreviewLoadState)loadState {
    __block WXLocalPreviewLoadState state;
    dispatch_sync(self.queue, ^{ state = self.storedLoadState; });
    return state;
}

- (void)reload {
    dispatch_sync(self.queue, ^{
        if (self.filePath.length == 0) {
            self.storedLoadState = WXLocalPreviewLoadStateUnavailable;
            self.storedLoadError = WXLocalPreviewMakeError(10, @"本地记录路径不可用。");
            return;
        }

        NSFileManager *fm = NSFileManager.defaultManager;
        NSError *attributesError = nil;
        NSDictionary *attributes = [fm attributesOfItemAtPath:self.filePath error:&attributesError];
        if (!attributes) {
            BOOL definitelyMissing = [attributesError.domain isEqualToString:NSCocoaErrorDomain] &&
                                     attributesError.code == NSFileNoSuchFileError;
            if (!definitelyMissing) {
                self.storedLoadState = WXLocalPreviewLoadStateReadError;
                self.storedLoadError = attributesError ?: WXLocalPreviewMakeError(11, @"无法检查本地记录文件状态。");
                return;
            }
            NSError *parentError = nil;
            NSDictionary *parentAttributes = [fm attributesOfItemAtPath:[self.filePath stringByDeletingLastPathComponent]
                                                                   error:&parentError];
            if (!parentAttributes) {
                self.storedLoadState = WXLocalPreviewLoadStateReadError;
                self.storedLoadError = parentError ?: WXLocalPreviewMakeError(11, @"无法检查本地记录目录状态。");
                return;
            }
            self.storedRecords = @[];
            self.storedLoadState = WXLocalPreviewLoadStateNotFound;
            self.storedLoadError = nil;
            return;
        }
        if ([attributes[NSFileType] isEqualToString:NSFileTypeDirectory]) {
            self.storedLoadState = WXLocalPreviewLoadStateReadError;
            self.storedLoadError = WXLocalPreviewMakeError(11, @"本地记录文件路径指向目录，已锁定写入。");
            return;
        }

        NSError *readError = nil;
        NSData *data = [NSData dataWithContentsOfFile:self.filePath options:0 error:&readError];
        if (!data) {
            self.storedLoadState = WXLocalPreviewLoadStateReadError;
            self.storedLoadError = readError ?: WXLocalPreviewMakeError(11, @"本地记录文件读取失败。");
            NSLog(@"[WXPlugin] local preview archive read failed: %@", self.storedLoadError);
            return;
        }

        NSSet *classes = [NSSet setWithObjects:NSArray.class, WXLocalPreviewRecord.class,
                          NSString.class, NSDate.class, nil];
        NSError *decodeError = nil;
        id decoded = [NSKeyedUnarchiver unarchivedObjectOfClasses:classes fromData:data error:&decodeError];
        if (![decoded isKindOfClass:NSArray.class]) {
            self.storedLoadState = WXLocalPreviewLoadStateDecodeError;
            self.storedLoadError = decodeError ?: WXLocalPreviewMakeError(12, @"本地记录归档格式无效。");
            NSLog(@"[WXPlugin] local preview archive decode failed: %@", self.storedLoadError);
            return;
        }

        NSMutableArray<WXLocalPreviewRecord *> *validated = [NSMutableArray array];
        NSMutableSet<NSString *> *seenIDs = [NSMutableSet set];
        for (id item in (NSArray *)decoded) {
            if (![item isKindOfClass:WXLocalPreviewRecord.class]) {
                self.storedLoadState = WXLocalPreviewLoadStateDecodeError;
                self.storedLoadError = WXLocalPreviewMakeError(13, @"本地记录中包含未知对象，已停止加载以保护原文件。");
                return;
            }
            WXLocalPreviewRecord *record = item;
            BOOL fieldsValid = [record.recordID isKindOfClass:NSString.class] && record.recordID.length > 0 &&
                [record.userName isKindOfClass:NSString.class] && record.userName.length > 0 &&
                [record.text isKindOfClass:NSString.class] && record.text.length > 0 &&
                [record.createdAt isKindOfClass:NSDate.class] &&
                [record.originLabel isKindOfClass:NSString.class] && record.originLabel.length > 0;
            if (!fieldsValid || [seenIDs containsObject:record.recordID]) {
                self.storedLoadState = WXLocalPreviewLoadStateDecodeError;
                self.storedLoadError = WXLocalPreviewMakeError(14, @"本地记录字段无效或记录 ID 重复，已停止加载以保护原文件。");
                return;
            }
            [seenIDs addObject:record.recordID];
            [validated addObject:[record copy]];
        }

        self.storedRecords = [validated copy];
        self.storedLoadState = WXLocalPreviewLoadStateLoaded;
        self.storedLoadError = nil;
    });
}

- (BOOL)persistRecords:(NSArray<WXLocalPreviewRecord *> *)records error:(NSError **)error {
    // Only a confirmed first-use state or a successfully loaded archive may
    // be mutated. An unknown future enum value must fail closed as well.
    if (self.storedLoadState != WXLocalPreviewLoadStateNotFound &&
        self.storedLoadState != WXLocalPreviewLoadStateLoaded) {
        if (error) *error = self.storedLoadError ?: WXLocalPreviewMakeError(15, @"存储状态异常，已锁定写入以保护原始数据。");
        return NO;
    }

    NSError *archiveError = nil;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:records
                                        requiringSecureCoding:YES
                                                        error:&archiveError];
    if (!data) {
        if (error) *error = archiveError ?: WXLocalPreviewMakeError(16, @"本地记录编码失败。");
        return NO;
    }
    NSError *writeError = nil;
    BOOL ok = [data writeToFile:self.filePath options:NSDataWritingAtomic error:&writeError];
    if (!ok) {
        if (error) *error = writeError ?: WXLocalPreviewMakeError(17, @"本地记录写入失败。");
        return NO;
    }

    NSMutableArray *copies = [NSMutableArray arrayWithCapacity:records.count];
    for (WXLocalPreviewRecord *record in records) [copies addObject:[record copy]];
    self.storedRecords = [copies copy];
    self.storedLoadState = WXLocalPreviewLoadStateLoaded;
    self.storedLoadError = nil;
    return YES;
}

- (BOOL)addRecordForUser:(NSString *)userName text:(NSString *)text error:(NSError **)error {
    @synchronized ([WXLocalPreviewStore class]) {
        [self reload];
    NSString *user = [userName isKindOfClass:NSString.class]
        ? [userName stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @"";
    NSString *body = [text isKindOfClass:NSString.class]
        ? [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @"";
    if (user.length == 0 || body.length == 0) {
        if (error) *error = WXLocalPreviewMakeError(1, @"联系人标识和测试内容不能为空。");
        return NO;
    }
    __block BOOL success = NO;
    __block NSError *blockError = nil;
    dispatch_sync(self.queue, ^{
        WXLocalPreviewRecord *record = [WXLocalPreviewRecord new];
        record.userName = user;
        record.text = body;
        record.createdAt = NSDate.date;
        NSMutableArray *next = [NSMutableArray arrayWithCapacity:self.storedRecords.count + 1];
        [next addObject:record];
        [next addObjectsFromArray:self.storedRecords];
        success = [self persistRecords:next error:&blockError];
    });
    if (!success && error) *error = blockError;
    return success;

    }
}

- (BOOL)removeRecordAtIndex:(NSUInteger)index error:(NSError **)error {
    NSArray<WXLocalPreviewRecord *> *snapshot = self.records;
    if (index >= snapshot.count) {
        if (error) *error = WXLocalPreviewMakeError(2, @"记录位置已变化，请刷新后重试。");
        return NO;
    }
    return [self removeRecordWithID:snapshot[index].recordID error:error];
}

- (BOOL)removeRecordWithID:(NSString *)recordID error:(NSError **)error {
    if (![recordID isKindOfClass:NSString.class] || recordID.length == 0) {
        if (error) *error = WXLocalPreviewMakeError(2, @"记录标识无效，请刷新后重试。");
        return NO;
    }
    @synchronized ([WXLocalPreviewStore class]) {
        [self reload];
        __block BOOL success = NO;
        __block NSError *blockError = nil;
        dispatch_sync(self.queue, ^{
            NSMutableArray *next = [self.storedRecords mutableCopy];
            NSUInteger index = [next indexOfObjectPassingTest:^BOOL(WXLocalPreviewRecord *item, NSUInteger idx, BOOL *stop) {
                (void)idx; (void)stop;
                return [item.recordID isEqualToString:recordID];
            }];
            if (index == NSNotFound) {
                blockError = WXLocalPreviewMakeError(2, @"该记录已不存在，请刷新后重试。");
                return;
            }
            [next removeObjectAtIndex:index];
            success = [self persistRecords:next error:&blockError];
        });
        if (!success && error) *error = blockError;
        return success;
    }
}

@end

@interface WXLocalPreviewViewController ()
@property(nonatomic, strong) WXLocalPreviewStore *store;
@end

@implementation WXLocalPreviewViewController
- (instancetype)initWithStore:(WXLocalPreviewStore *)store {
    if (!store) return nil;
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _store = store;
        self.title = @"本地模拟消息";
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                                                                                           target:self action:@selector(addRecord)];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 88;
    [self.tableView reloadData];
}
- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.store reload];
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 1 : self.store.records.count;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"WXLocalPreviewCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.numberOfLines = 0;
    if (indexPath.section == 0) {
        cell.textLabel.text = @"仅保存在本插件本地的测试记录";
        switch (self.store.loadState) {
            case WXLocalPreviewLoadStateReadError:
                cell.detailTextLabel.text = @"本地记录读取失败，已锁定写入以保护原文件。"; break;
            case WXLocalPreviewLoadStateDecodeError:
                cell.detailTextLabel.text = @"本地记录格式异常，已锁定写入以保护原文件。"; break;
            case WXLocalPreviewLoadStateUnavailable:
                cell.detailTextLabel.text = @"本地存储不可用，当前不能保存记录。"; break;
            default:
                cell.detailTextLabel.text = @"不会发送给微信服务器，不会写入微信聊天数据库，也不代表真实发送状态。每条记录均带有本地模拟标记。"; break;
        }
        cell.imageView.image = [UIImage systemImageNamed:@"info.circle"];
    } else {
        NSArray<WXLocalPreviewRecord *> *records = self.store.records;
        if (indexPath.row >= records.count) { cell.textLabel.text = @"记录已变化，请刷新"; cell.detailTextLabel.text = nil; return cell; }
        WXLocalPreviewRecord *record = records[indexPath.row];
        NSDateFormatter *formatter = [NSDateFormatter new];
        formatter.dateStyle = NSDateFormatterShortStyle;
        formatter.timeStyle = NSDateFormatterShortStyle;
        cell.textLabel.text = [NSString stringWithFormat:@"%@  ·  %@", record.userName, [formatter stringFromDate:record.createdAt]];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"【本地模拟/测试】\n%@\n%@", record.text, record.originLabel];
        cell.imageView.image = [UIImage systemImageNamed:@"text.bubble"];
    }
    return cell;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 1 ? @"本地测试记录" : nil;
}
- (void)addRecord {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"添加本地测试记录"
                                                                   message:@"仅保存到本插件，不会发送或写入微信聊天记录。"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.placeholder = @"联系人用户名或备注"; field.autocapitalizationType = UITextAutocapitalizationTypeNone; }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.placeholder = @"测试内容"; }];
    __weak __typeof__(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"仅保存本地" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSError *error = nil;
        BOOL ok = [weakSelf.store addRecordForUser:alert.textFields[0].text ?: @""
                                              text:alert.textFields[1].text ?: @"" error:&error];
        if (!ok) {
            UIAlertController *failure = [UIAlertController alertControllerWithTitle:@"保存失败"
                                                                              message:error.localizedDescription ?: @"未知错误"
                                                                       preferredStyle:UIAlertControllerStyleAlert];
            [failure addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
            [weakSelf presentViewController:failure animated:YES completion:nil];
        }
        [weakSelf.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 1 && self.store.loadState == WXLocalPreviewLoadStateLoaded;
}
- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete || indexPath.section != 1) return;
    NSArray<WXLocalPreviewRecord *> *records = self.store.records;
    if (indexPath.row >= records.count) { [self.tableView reloadData]; return; }
    NSString *recordID = records[indexPath.row].recordID;
    NSError *error = nil;
    if (![self.store removeRecordWithID:recordID error:&error]) {
        NSLog(@"[WXPlugin] local preview delete failed: %@", error);
    }
    [self.tableView reloadData];
}
@end

void WXPresentLocalPreviewFromViewController(UIViewController *presenter) {
    if (!presenter || !presenter.viewIfLoaded.window) return;
    WXLocalPreviewStore *store = [WXLocalPreviewStore sharedStore];
    if (!store) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"本地模拟消息不可用" message:@"本地存储尚未就绪，请稍后重试。原有数据不会被重置。" preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
        [presenter presentViewController:alert animated:YES completion:nil];
        return;
    }
    WXLocalPreviewViewController *controller = [[WXLocalPreviewViewController alloc] initWithStore:store];
    if (!controller) return;
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:controller];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [presenter presentViewController:navigation animated:YES completion:nil];
}
