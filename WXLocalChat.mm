#import "WXLocalChat.h"

static NSString * const WXLocalChatErrorDomain = @"com.wxplugin.local-chat";
static NSString * const WXLocalChatArchiveVersionKey = @"version";
static NSString * const WXLocalChatArchiveEnabledKey = @"enabled";
static NSString * const WXLocalChatArchiveConversationsKey = @"conversations";

static NSError *WXLocalChatError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:WXLocalChatErrorDomain code:code
                           userInfo:@{NSLocalizedDescriptionKey: message ?: @"本地聊天操作失败。"}];
}

@implementation WXLocalChatRevision
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)init { if ((self = [super init])) { _text = @""; _editedAt = NSDate.date; } return self; }
- (void)encodeWithCoder:(NSCoder *)c { [c encodeObject:self.text forKey:@"text"]; [c encodeObject:self.editedAt forKey:@"date"]; }
- (instancetype)initWithCoder:(NSCoder *)c {
    if ((self = [super init])) { _text = [c decodeObjectOfClass:NSString.class forKey:@"text"] ?: @""; _editedAt = [c decodeObjectOfClass:NSDate.class forKey:@"date"] ?: NSDate.date; }
    return self;
}
@end

@implementation WXLocalChatMessage
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)init {
    if ((self = [super init])) { _messageID = NSUUID.UUID.UUIDString; _text = @""; _createdAt = NSDate.date; _direction = WXLocalChatDirectionIncoming; _deleted = NO; _revisions = @[]; }
    return self;
}
- (void)encodeWithCoder:(NSCoder *)c {
    [c encodeObject:self.messageID forKey:@"id"]; [c encodeObject:self.text forKey:@"text"];
    [c encodeObject:self.createdAt forKey:@"date"]; [c encodeInteger:self.direction forKey:@"direction"];
    [c encodeBool:self.deleted forKey:@"deleted"]; [c encodeObject:self.revisions forKey:@"revisions"];
}
- (instancetype)initWithCoder:(NSCoder *)c {
    if ((self = [super init])) {
        _messageID = [c decodeObjectOfClass:NSString.class forKey:@"id"] ?: @"";
        _text = [c decodeObjectOfClass:NSString.class forKey:@"text"] ?: @"";
        _createdAt = [c decodeObjectOfClass:NSDate.class forKey:@"date"] ?: NSDate.date;
        NSInteger d = [c decodeIntegerForKey:@"direction"];
        _direction = (d == WXLocalChatDirectionOutgoing) ? WXLocalChatDirectionOutgoing : WXLocalChatDirectionIncoming;
        _deleted = [c decodeBoolForKey:@"deleted"];
        NSSet *classes = [NSSet setWithObjects:NSArray.class, WXLocalChatRevision.class, nil];
        _revisions = [c decodeObjectOfClasses:classes forKey:@"revisions"] ?: @[];
    }
    return self;
}
@end

@implementation WXLocalChatConversation
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)init { if ((self = [super init])) { _conversationID = NSUUID.UUID.UUIDString; _userName = @""; _enabled = YES; _messages = @[]; } return self; }
- (void)encodeWithCoder:(NSCoder *)c { [c encodeObject:self.conversationID forKey:@"id"]; [c encodeObject:self.userName forKey:@"user"]; [c encodeBool:self.enabled forKey:@"enabled"]; [c encodeObject:self.messages forKey:@"messages"]; }
- (instancetype)initWithCoder:(NSCoder *)c {
    if ((self = [super init])) {
        _conversationID = [c decodeObjectOfClass:NSString.class forKey:@"id"] ?: @"";
        _userName = [c decodeObjectOfClass:NSString.class forKey:@"user"] ?: @"";
        _enabled = [c decodeBoolForKey:@"enabled"];
        NSSet *classes = [NSSet setWithObjects:NSArray.class, WXLocalChatMessage.class, WXLocalChatRevision.class, nil];
        _messages = [c decodeObjectOfClasses:classes forKey:@"messages"] ?: @[];
    }
    return self;
}
@end

@interface WXLocalChatStore ()
@property(nonatomic, strong) dispatch_queue_t queue;
@property(nonatomic, copy) NSString *filePath;
@property(nonatomic, copy) NSArray<WXLocalChatConversation *> *storedConversations;
@property(nonatomic) BOOL storedGloballyEnabled;
@property(nonatomic) WXLocalChatStoreStatus storedStatus;
@end

@implementation WXLocalChatStore
+ (instancetype)sharedStore {
    // Do not permanently cache an instance when Application Support cannot be
    // resolved. A later call may retry after a transient filesystem failure.
    static WXLocalChatStore *store = nil;
    @synchronized (self) {
        if (store) return store;
        NSURL *base = [[[NSFileManager defaultManager] URLsForDirectory:NSApplicationSupportDirectory
                                                               inDomains:NSUserDomainMask] firstObject];
        if (!base) {
            NSLog(@"[WXPlugin] local chat store unavailable: Application Support URL is nil");
            return nil;
        }
        NSURL *folder = [base URLByAppendingPathComponent:@"WXPlugin" isDirectory:YES];
        NSString *path = [[folder URLByAppendingPathComponent:@"local-chat.archive"] path];
        if (path.length == 0) return nil;
        WXLocalChatStore *candidate = [[self alloc] initWithStoragePath:path];
        if (candidate.filePath.length > 0) store = candidate;
    }
    return store;
}
- (instancetype)initWithStoragePath:(NSString *)path {
    if ((self = [super init])) {
        _queue = dispatch_queue_create("com.wxplugin.local-chat.store", DISPATCH_QUEUE_SERIAL);
        _filePath = [path copy] ?: @"";
        _storedConversations = @[];
        _storedGloballyEnabled = YES;
        _storedStatus = WXLocalChatStoreStatusNotFound;
        [self reload];
    }
    return self;
}
- (WXLocalChatConversation *)copyConversation:(WXLocalChatConversation *)old {
    WXLocalChatConversation *copy = [WXLocalChatConversation new];
    copy.conversationID = old.conversationID;
    copy.userName = old.userName;
    copy.enabled = old.enabled;
    NSMutableArray *messages = [NSMutableArray arrayWithCapacity:old.messages.count];
    for (WXLocalChatMessage *oldMessage in old.messages) {
        WXLocalChatMessage *message = [WXLocalChatMessage new];
        message.messageID = oldMessage.messageID;
        message.text = oldMessage.text;
        message.createdAt = oldMessage.createdAt;
        message.direction = oldMessage.direction;
        message.deleted = oldMessage.deleted;
        NSMutableArray *revisions = [NSMutableArray arrayWithCapacity:oldMessage.revisions.count];
        for (WXLocalChatRevision *oldRevision in oldMessage.revisions) {
            WXLocalChatRevision *revision = [WXLocalChatRevision new];
            revision.text = oldRevision.text;
            revision.editedAt = oldRevision.editedAt;
            [revisions addObject:revision];
        }
        message.revisions = [revisions copy];
        [messages addObject:message];
    }
    copy.messages = [messages copy];
    return copy;
}
- (NSArray<WXLocalChatConversation *> *)conversations {
    __block NSArray *value;
    dispatch_sync(self.queue, ^{
        NSMutableArray *copies = [NSMutableArray arrayWithCapacity:self.storedConversations.count];
        for (WXLocalChatConversation *item in self.storedConversations) [copies addObject:[self copyConversation:item]];
        value = [copies copy];
    });
    return value ?: @[];
}
- (BOOL)isGloballyEnabled { __block BOOL value; dispatch_sync(self.queue, ^{ value = self.storedGloballyEnabled; }); return value; }
- (WXLocalChatStoreStatus)status { __block WXLocalChatStoreStatus value; dispatch_sync(self.queue, ^{ value = self.storedStatus; }); return value; }
- (void)reload {
    dispatch_sync(self.queue, ^{
        NSFileManager *fm = NSFileManager.defaultManager;
        if (self.filePath.length == 0) {
            self.storedStatus = WXLocalChatStoreStatusReadError;
            NSLog(@"[WXPlugin] local chat storage path is empty; writes are blocked");
            return;
        }
        NSError *attributesError = nil;
        NSDictionary *attributes = [fm attributesOfItemAtPath:self.filePath error:&attributesError];
        if (!attributes) {
            BOOL definitelyMissing = [attributesError.domain isEqualToString:NSCocoaErrorDomain] &&
                                     attributesError.code == NSFileNoSuchFileError;
            if (definitelyMissing) {
                self.storedConversations = @[];
                self.storedGloballyEnabled = YES;
                self.storedStatus = WXLocalChatStoreStatusNotFound;
                return;
            }
            self.storedStatus = WXLocalChatStoreStatusReadError;
            NSLog(@"[WXPlugin] local chat archive attributes could not be read: %@", attributesError);
            return;
        }
        if ([attributes[NSFileType] isEqualToString:NSFileTypeDirectory]) {
            self.storedStatus = WXLocalChatStoreStatusReadError;
            NSLog(@"[WXPlugin] local chat archive path is a directory; writes are blocked");
            return;
        }
        NSError *readError = nil;
        NSData *data = [NSData dataWithContentsOfFile:self.filePath options:0 error:&readError];
        if (!data) { self.storedStatus = WXLocalChatStoreStatusReadError; NSLog(@"[WXPlugin] local chat read failed: %@", readError); return; }
        NSSet *classes = [NSSet setWithObjects:NSDictionary.class, NSArray.class, NSNumber.class, NSString.class, NSDate.class,
                          WXLocalChatConversation.class, WXLocalChatMessage.class, WXLocalChatRevision.class, nil];
        NSError *decodeError = nil;
        id root = [NSKeyedUnarchiver unarchivedObjectOfClasses:classes fromData:data error:&decodeError];
        if (![root isKindOfClass:NSDictionary.class] || ![root[WXLocalChatArchiveVersionKey] isKindOfClass:NSNumber.class] ||
            [root[WXLocalChatArchiveVersionKey] integerValue] != 1 || ![root[WXLocalChatArchiveConversationsKey] isKindOfClass:NSArray.class]) {
            self.storedStatus = WXLocalChatStoreStatusDecodeError; NSLog(@"[WXPlugin] local chat decode failed: %@", decodeError); return;
        }
        NSMutableArray *valid = [NSMutableArray array];
        NSMutableSet *conversationIDs = [NSMutableSet set];
        NSMutableSet *userNames = [NSMutableSet set];
        for (id item in root[WXLocalChatArchiveConversationsKey]) {
            if (![item isKindOfClass:WXLocalChatConversation.class]) {
                self.storedStatus = WXLocalChatStoreStatusDecodeError;
                NSLog(@"[WXPlugin] local chat archive contains an invalid conversation object");
                return;
            }
            WXLocalChatConversation *conversation = item;
            if (![conversation.conversationID isKindOfClass:NSString.class] || !conversation.conversationID.length ||
                ![conversation.userName isKindOfClass:NSString.class] || !conversation.userName.length ||
                ![conversation.messages isKindOfClass:NSArray.class] ||
                [conversationIDs containsObject:conversation.conversationID] || [userNames containsObject:conversation.userName]) {
                self.storedStatus = WXLocalChatStoreStatusDecodeError;
                NSLog(@"[WXPlugin] local chat archive contains invalid or duplicate conversation identity");
                return;
            }
            [conversationIDs addObject:conversation.conversationID];
            [userNames addObject:conversation.userName];
            NSMutableSet *messageIDs = [NSMutableSet set];
            for (id messageObject in conversation.messages) {
                if (![messageObject isKindOfClass:WXLocalChatMessage.class]) {
                    self.storedStatus = WXLocalChatStoreStatusDecodeError;
                    NSLog(@"[WXPlugin] local chat archive contains an invalid message object");
                    return;
                }
                WXLocalChatMessage *message = messageObject;
                if (![message.messageID isKindOfClass:NSString.class] || !message.messageID.length ||
                    ![message.text isKindOfClass:NSString.class] || !message.text.length ||
                    ![message.createdAt isKindOfClass:NSDate.class] ||
                    (message.direction != WXLocalChatDirectionIncoming && message.direction != WXLocalChatDirectionOutgoing) ||
                    ![message.revisions isKindOfClass:NSArray.class] || [messageIDs containsObject:message.messageID]) {
                    self.storedStatus = WXLocalChatStoreStatusDecodeError;
                    NSLog(@"[WXPlugin] local chat archive contains invalid or duplicate message data");
                    return;
                }
                [messageIDs addObject:message.messageID];
                for (id revisionObject in message.revisions) {
                    if (![revisionObject isKindOfClass:WXLocalChatRevision.class] ||
                        ![((WXLocalChatRevision *)revisionObject).text isKindOfClass:NSString.class] ||
                        ![((WXLocalChatRevision *)revisionObject).editedAt isKindOfClass:NSDate.class]) {
                        self.storedStatus = WXLocalChatStoreStatusDecodeError;
                        NSLog(@"[WXPlugin] local chat archive contains an invalid revision");
                        return;
                    }
                }
            }
            [valid addObject:conversation];
        }
        id enabledValue = root[WXLocalChatArchiveEnabledKey];
        if (enabledValue && ![enabledValue isKindOfClass:NSNumber.class]) {
            self.storedStatus = WXLocalChatStoreStatusDecodeError;
            NSLog(@"[WXPlugin] local chat archive contains an invalid global-enabled flag");
            return;
        }
        self.storedConversations = [valid copy];
        self.storedGloballyEnabled = enabledValue ? [enabledValue boolValue] : YES;
        self.storedStatus = WXLocalChatStoreStatusLoaded;
    });
}
- (BOOL)persistLocked:(NSArray<WXLocalChatConversation *> *)conversations enabled:(BOOL)enabled error:(NSError **)error {
    // Permit writes only after a confirmed first-use state or a successful
    // archive load. Unknown status values fail closed rather than overwrite.
    if (self.storedStatus != WXLocalChatStoreStatusNotFound &&
        self.storedStatus != WXLocalChatStoreStatusLoaded) {
        if (error) *error = WXLocalChatError(10, @"本地聊天存储状态未通过健康检查，已禁止写入以保护原文件。");
        return NO;
    }
    NSDictionary *root = @{WXLocalChatArchiveVersionKey:@1, WXLocalChatArchiveEnabledKey:@(enabled), WXLocalChatArchiveConversationsKey:conversations ?: @[]};
    NSError *archiveError = nil;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:root requiringSecureCoding:YES error:&archiveError];
    if (!data) { if (error) *error = archiveError ?: WXLocalChatError(11, @"无法编码本地聊天数据。"); return NO; }
    NSString *directory = [self.filePath stringByDeletingLastPathComponent];
    NSError *dirError = nil;
    if (![[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:&dirError]) {
        if (error) *error = dirError; return NO;
    }
    NSError *writeError = nil;
    if (![data writeToFile:self.filePath options:NSDataWritingAtomic error:&writeError]) { if (error) *error = writeError; return NO; }
    self.storedConversations = [conversations copy] ?: @[]; self.storedGloballyEnabled = enabled; self.storedStatus = WXLocalChatStoreStatusLoaded; return YES;
}
- (NSMutableArray<WXLocalChatConversation *> *)mutableConversationCopies {
    NSMutableArray *array = [NSMutableArray arrayWithCapacity:self.storedConversations.count];
    for (WXLocalChatConversation *old in self.storedConversations) [array addObject:[self copyConversation:old]];
    return array;
}
- (BOOL)addConversationForUser:(NSString *)userName error:(NSError **)error {
    @synchronized ([WXLocalChatStore class]) {
        [self reload];
    NSString *user = [userName isKindOfClass:NSString.class]
        ? [userName stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @"";
    if (!user.length) { if (error) *error = WXLocalChatError(1, @"联系人标识不能为空。"); return NO; }
    __block BOOL ok = NO;
    __block NSError *blockError = nil;
    dispatch_sync(self.queue, ^{
        for (WXLocalChatConversation *c in self.storedConversations) if ([c.userName isEqualToString:user]) { blockError = WXLocalChatError(2, @"该联系人已有本地会话。"); return; }
        NSMutableArray *next = [self mutableConversationCopies]; WXLocalChatConversation *c = [WXLocalChatConversation new]; c.userName = user; [next insertObject:c atIndex:0]; ok = [self persistLocked:next enabled:self.storedGloballyEnabled error:&blockError];
    });
    if (!ok && error) *error = blockError;
    return ok;

    }
}
- (BOOL)addMessageForConversationID:(NSString *)conversationID text:(NSString *)text direction:(WXLocalChatDirection)direction error:(NSError **)error {
    @synchronized ([WXLocalChatStore class]) {
        [self reload];
    NSString *body = [text isKindOfClass:NSString.class]
        ? [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @"";
    if (![conversationID isKindOfClass:NSString.class] || !conversationID.length || !body.length || (direction != WXLocalChatDirectionIncoming && direction != WXLocalChatDirectionOutgoing)) { if (error) *error = WXLocalChatError(3, @"消息内容或方向无效。"); return NO; }
    __block BOOL ok = NO;
    __block NSError *blockError = nil;
    dispatch_sync(self.queue, ^{
        if (!self.storedGloballyEnabled) { blockError = WXLocalChatError(12, @"本地聊天全局开关已关闭。"); return; }
        NSMutableArray *next = [self mutableConversationCopies];
        for (WXLocalChatConversation *c in next) if ([c.conversationID isEqualToString:conversationID]) {
            if (!c.enabled) { blockError = WXLocalChatError(13, @"当前本地会话已关闭。"); return; }
            WXLocalChatMessage *m = [WXLocalChatMessage new]; m.text = body; m.direction = direction; c.messages = [c.messages arrayByAddingObject:m]; ok = YES; break;
        }
        if (!ok) { blockError = WXLocalChatError(4, @"找不到指定的本地会话。"); return; }
        ok = [self persistLocked:next enabled:self.storedGloballyEnabled error:&blockError];
    });
    if (!ok && error) *error = blockError;
    return ok;

    }
}
- (BOOL)editMessageID:(NSString *)messageID conversationID:(NSString *)conversationID newText:(NSString *)newText error:(NSError **)error {
    @synchronized ([WXLocalChatStore class]) {
        [self reload];
    NSString *body = [newText isKindOfClass:NSString.class]
        ? [newText stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @"";
    if (![messageID isKindOfClass:NSString.class] || !messageID.length ||
        ![conversationID isKindOfClass:NSString.class] || !conversationID.length || !body.length) { if (error) *error = WXLocalChatError(5, @"消息内容不能为空。"); return NO; }
    __block BOOL ok = NO;
    __block NSError *blockError = nil;
    dispatch_sync(self.queue, ^{
        NSMutableArray *next = [self mutableConversationCopies];
        for (WXLocalChatConversation *c in next) if ([c.conversationID isEqualToString:conversationID]) {
            NSMutableArray *messages = [c.messages mutableCopy];
            for (NSUInteger i=0; i<messages.count; i++) { WXLocalChatMessage *old = messages[i]; if ([old.messageID isEqualToString:messageID] && !old.deleted) {
                WXLocalChatMessage *m = [WXLocalChatMessage new]; m.messageID = old.messageID; m.createdAt = old.createdAt; m.direction = old.direction; m.deleted = NO; m.text = body;
                WXLocalChatRevision *revision = [WXLocalChatRevision new]; revision.text = old.text; revision.editedAt = NSDate.date; m.revisions = [old.revisions arrayByAddingObject:revision]; messages[i] = m; c.messages = messages; ok = YES; break;
            }} break;
        }
        if (!ok) { blockError = WXLocalChatError(6, @"找不到可编辑的本地消息。"); return; }
        ok = [self persistLocked:next enabled:self.storedGloballyEnabled error:&blockError];
    });
    if (!ok && error) *error = blockError;
    return ok;

    }
}
- (BOOL)setMessageID:(NSString *)messageID conversationID:(NSString *)conversationID deleted:(BOOL)deleted error:(NSError **)error {
    @synchronized ([WXLocalChatStore class]) {
        [self reload];
    if (![messageID isKindOfClass:NSString.class] || !messageID.length ||
        ![conversationID isKindOfClass:NSString.class] || !conversationID.length) {
        if (error) *error = WXLocalChatError(14, @"会话标识和消息标识必须是有效的非空字符串。");
        return NO;
    }
    __block BOOL ok = NO;
    __block NSError *blockError = nil;
    dispatch_sync(self.queue, ^{
        NSMutableArray *next = [self mutableConversationCopies];
        for (WXLocalChatConversation *c in next) if ([c.conversationID isEqualToString:conversationID]) {
            NSMutableArray *messages = [c.messages mutableCopy];
            for (NSUInteger i=0; i<messages.count; i++) { WXLocalChatMessage *old = messages[i]; if ([old.messageID isEqualToString:messageID]) {
                WXLocalChatMessage *m = [WXLocalChatMessage new]; m.messageID = old.messageID; m.text = old.text; m.createdAt = old.createdAt; m.direction = old.direction; m.deleted = deleted; m.revisions = old.revisions; messages[i] = m; c.messages = messages; ok = YES; break;
            }} break;
        }
        if (!ok) { blockError = WXLocalChatError(7, @"找不到指定的本地消息。"); return; }
        ok = [self persistLocked:next enabled:self.storedGloballyEnabled error:&blockError];
    });
    if (!ok && error) *error = blockError;
    return ok;

    }
}
- (BOOL)setConversationID:(NSString *)conversationID enabled:(BOOL)enabled error:(NSError **)error {
    @synchronized ([WXLocalChatStore class]) {
        [self reload];
    if (![conversationID isKindOfClass:NSString.class] || !conversationID.length) {
        if (error) *error = WXLocalChatError(15, @"会话标识必须是有效的非空字符串。");
        return NO;
    }
    __block BOOL ok = NO;
    __block NSError *blockError = nil;
    dispatch_sync(self.queue, ^{
        NSMutableArray *next = [self mutableConversationCopies];
        for (WXLocalChatConversation *c in next) if ([c.conversationID isEqualToString:conversationID]) { c.enabled = enabled; ok = YES; break; }
        if (!ok) { blockError = WXLocalChatError(8, @"找不到指定的本地会话。"); return; }
        ok = [self persistLocked:next enabled:self.storedGloballyEnabled error:&blockError];
    });
    if (!ok && error) *error = blockError;
    return ok;

    }
}
- (BOOL)setGloballyEnabled:(BOOL)enabled error:(NSError **)error {
    @synchronized ([WXLocalChatStore class]) {
        [self reload];
    __block BOOL ok = NO;
    __block NSError *blockError = nil;
    dispatch_sync(self.queue, ^{
        ok = [self persistLocked:self.storedConversations enabled:enabled error:&blockError];
    });
    if (!ok && error) *error = blockError;
    return ok;

    }
}
@end

@interface WXLocalChatConversationViewController : UITableViewController
@property(nonatomic, strong) WXLocalChatStore *store;
@property(nonatomic, copy) NSString *conversationID;
@property(nonatomic, copy) NSString *userName;
- (instancetype)initWithStore:(WXLocalChatStore *)store conversation:(WXLocalChatConversation *)conversation;
@end

@implementation WXLocalChatConversationViewController
- (instancetype)initWithStore:(WXLocalChatStore *)store conversation:(WXLocalChatConversation *)conversation {
    if (!store || !conversation) return nil;
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) { _store = store; _conversationID = conversation.conversationID; _userName = conversation.userName; self.title = conversation.userName; }
    return self;
}
- (NSArray<WXLocalChatMessage *> *)visibleMessages {
    for (WXLocalChatConversation *c in self.store.conversations) if ([c.conversationID isEqualToString:self.conversationID]) { NSMutableArray *a = [NSMutableArray array]; for (WXLocalChatMessage *m in c.messages) if (!m.deleted) [a addObject:m]; return a; }
    return @[];
}
- (BOOL)isConversationEnabled { for (WXLocalChatConversation *c in self.store.conversations) if ([c.conversationID isEqualToString:self.conversationID]) return c.enabled; return NO; }
- (void)presentStoreError:(NSError *)error title:(NSString *)title {
    if (!error || !self.viewIfLoaded.window) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title ?: @"操作失败"
                                                                   message:error.localizedDescription ?: @"本地存储操作未完成。"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addMessage)];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"恢复已删" style:UIBarButtonItemStylePlain target:self action:@selector(restoreDeleted)];
    self.tableView.rowHeight = UITableViewAutomaticDimension; self.tableView.estimatedRowHeight = 72;
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section == 0 ? 1 : self.visibleMessages.count; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"WXLocalChatMessageCell"]; if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"WXLocalChatMessageCell"];
    cell.selectionStyle = UITableViewCellSelectionStyleNone; cell.textLabel.numberOfLines = 0; cell.detailTextLabel.numberOfLines = 0;
    if (indexPath.section == 0) { cell.textLabel.text = @"插件本地聊天 · 非微信真实消息"; cell.detailTextLabel.text = @"以下内容只保存在插件独立归档中，不会发送、同步或写入微信聊天数据库。"; }
    else { WXLocalChatMessage *m = self.visibleMessages[indexPath.row]; cell.textLabel.text = [NSString stringWithFormat:@"%@ · %@", m.direction == WXLocalChatDirectionOutgoing ? @"本地模拟·我方" : @"本地模拟·对方", [NSDateFormatter localizedStringFromDate:m.createdAt dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle]]; cell.detailTextLabel.text = m.text; if (m.revisions.count) cell.detailTextLabel.text = [cell.detailTextLabel.text stringByAppendingFormat:@"\n（已编辑 %lu 次）", (unsigned long)m.revisions.count]; }
    return cell;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { return section == 1 ? @"本地消息记录" : nil; }
- (void)addMessage {
    if (!self.store.isGloballyEnabled || ![self isConversationEnabled]) { UIAlertController *notice=[UIAlertController alertControllerWithTitle:@"本地会话已关闭" message:@"全局开关或当前会话开关处于关闭状态。" preferredStyle:UIAlertControllerStyleAlert]; [notice addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]]; [self presentViewController:notice animated:YES completion:nil]; return; }
    UIAlertController *a = [UIAlertController alertControllerWithTitle:@"添加本地消息" message:@"不会发送给任何微信联系人。" preferredStyle:UIAlertControllerStyleAlert]; [a addTextFieldWithConfigurationHandler:^(UITextField *f){ f.placeholder = @"消息内容"; }];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak __typeof__(self) weakSelf = self;
    [a addAction:[UIAlertAction actionWithTitle:@"模拟对方" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){ NSError *e=nil; [weakSelf.store addMessageForConversationID:weakSelf.conversationID text:a.textFields.firstObject.text ?: @"" direction:WXLocalChatDirectionIncoming error:&e]; [weakSelf.tableView reloadData]; if(e) [weakSelf presentStoreError:e title:@"添加本地消息失败"]; }]];
    [a addAction:[UIAlertAction actionWithTitle:@"模拟我方" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){ NSError *e=nil; [weakSelf.store addMessageForConversationID:weakSelf.conversationID text:a.textFields.firstObject.text ?: @"" direction:WXLocalChatDirectionOutgoing error:&e]; [weakSelf.tableView reloadData]; if(e) [weakSelf presentStoreError:e title:@"添加本地消息失败"]; }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)restoreDeleted {
    WXLocalChatConversation *target=nil; for (WXLocalChatConversation *c in self.store.conversations) if ([c.conversationID isEqualToString:self.conversationID]) { target=c; break; }
    NSMutableArray *deleted=[NSMutableArray array]; for (WXLocalChatMessage *m in target.messages) if (m.deleted) [deleted addObject:m];
    if (!deleted.count) { UIAlertController *n=[UIAlertController alertControllerWithTitle:@"没有已删除消息" message:nil preferredStyle:UIAlertControllerStyleAlert]; [n addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]]; [self presentViewController:n animated:YES completion:nil]; return; }
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"选择恢复的本地消息" message:nil preferredStyle:UIAlertControllerStyleActionSheet]; __weak __typeof__(self) weakSelf=self;
    for (WXLocalChatMessage *m in deleted) { NSString *title=m.text.length>32 ? [[m.text substringToIndex:32] stringByAppendingString:@"…"] : m.text; [a addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){ NSError *e=nil; [weakSelf.store setMessageID:m.messageID conversationID:weakSelf.conversationID deleted:NO error:&e]; [weakSelf.tableView reloadData]; if(e) [weakSelf presentStoreError:e title:@"恢复本地消息失败"]; }]]; }
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]]; a.popoverPresentationController.barButtonItem=self.navigationItem.leftBarButtonItem; [self presentViewController:a animated:YES completion:nil];
}
- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath { return indexPath.section == 1; }
- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (style != UITableViewCellEditingStyleDelete || indexPath.section != 1) return; WXLocalChatMessage *m = self.visibleMessages[indexPath.row]; NSError *e=nil; [self.store setMessageID:m.messageID conversationID:self.conversationID deleted:YES error:&e]; if(e) [self presentStoreError:e title:@"删除本地消息失败"]; [self.tableView reloadData];
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section != 1) return; WXLocalChatMessage *m = self.visibleMessages[indexPath.row]; NSMutableString *history=[NSMutableString stringWithString:@"仅修改插件本地内容。\n修订历史："]; if (!m.revisions.count) [history appendString:@"无"]; for (WXLocalChatRevision *r in m.revisions) { [history appendFormat:@"\n%@：%@", [NSDateFormatter localizedStringFromDate:r.editedAt dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterShortStyle], r.text]; } UIAlertController *a = [UIAlertController alertControllerWithTitle:@"编辑本地消息" message:history preferredStyle:UIAlertControllerStyleAlert]; [a addTextFieldWithConfigurationHandler:^(UITextField *f){ f.text = m.text; }];
    [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]]; __weak __typeof__(self) weakSelf=self;
    [a addAction:[UIAlertAction actionWithTitle:@"保存修改" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){ NSError *e=nil; [weakSelf.store editMessageID:m.messageID conversationID:weakSelf.conversationID newText:a.textFields.firstObject.text ?: @"" error:&e]; [weakSelf.tableView reloadData]; if(e) [weakSelf presentStoreError:e title:@"编辑本地消息失败"]; }]]; [self presentViewController:a animated:YES completion:nil];
}
@end

@interface WXLocalChatListViewController ()
@property(nonatomic, strong) WXLocalChatStore *store;
@end

@implementation WXLocalChatListViewController
- (NSString *)storageStatusText {
    switch (self.store.status) {
        case WXLocalChatStoreStatusLoaded: return @"正常";
        case WXLocalChatStoreStatusNotFound: return @"首次使用，尚无本地数据";
        case WXLocalChatStoreStatusReadError: return @"读取失败，已禁止写入";
        case WXLocalChatStoreStatusDecodeError: return @"归档损坏，已禁止写入并保留原文件";
        default: return @"未知状态";
    }
}
- (instancetype)initWithStore:(WXLocalChatStore *)store { if (!store) return nil; if ((self=[super initWithStyle:UITableViewStyleInsetGrouped])) { _store=store; self.title=@"本地聊天"; } return self; }
- (void)presentStoreError:(NSError *)error title:(NSString *)title {
    if (!error || !self.viewIfLoaded.window) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title ?: @"操作失败"
                                                                   message:error.localizedDescription ?: @"本地存储操作未完成。"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addConversation)];
    self.navigationItem.leftItemsSupplementBackButton = YES;
    self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"总开关" style:UIBarButtonItemStylePlain target:self action:@selector(toggleGlobal)];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self.tableView reloadData]; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.store.conversations.count + 1; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"WXLocalChatConversationCell"]; if(!cell) cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"WXLocalChatConversationCell"];
    cell.textLabel.numberOfLines=0; cell.detailTextLabel.numberOfLines=0;
    if(indexPath.row==0) { cell.textLabel.text=@"插件本地数据（与微信聊天隔离）"; cell.detailTextLabel.text=[NSString stringWithFormat:@"全局开关：%@ · 存储状态：%@", self.store.isGloballyEnabled?@"开启":@"关闭", [self storageStatusText]]; cell.accessoryType=UITableViewCellAccessoryNone; }
    else { WXLocalChatConversation *c=self.store.conversations[indexPath.row-1]; NSUInteger count=0; for(WXLocalChatMessage *m in c.messages) if(!m.deleted) count++; cell.textLabel.text=c.userName; cell.detailTextLabel.text=[NSString stringWithFormat:@"%lu 条本地消息 · %@",(unsigned long)count,c.enabled?@"会话开启":@"会话关闭"]; UISwitch *toggle=[UISwitch new]; toggle.on=c.enabled; toggle.tag=(NSInteger)indexPath.row; [toggle addTarget:self action:@selector(toggleConversation:) forControlEvents:UIControlEventValueChanged]; cell.accessoryView=toggle; cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator; }
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES]; if(indexPath.row==0) return; WXLocalChatConversation *c=self.store.conversations[indexPath.row-1]; WXLocalChatConversationViewController *vc=[[WXLocalChatConversationViewController alloc] initWithStore:self.store conversation:c]; [self.navigationController pushViewController:vc animated:YES];
}
- (void)toggleConversation:(UISwitch *)sender {
    NSInteger row=sender.tag; NSArray *items=self.store.conversations; if(row<=0 || row>(NSInteger)items.count) return; WXLocalChatConversation *c=items[(NSUInteger)row-1]; NSError *e=nil; [self.store setConversationID:c.conversationID enabled:sender.isOn error:&e]; [self.tableView reloadData]; if(e) [self presentStoreError:e title:@"会话开关保存失败"];
}
- (void)addConversation {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"新建本地会话" message:@"输入联系人标识，仅用于本地分类，不会联系对方。" preferredStyle:UIAlertControllerStyleAlert]; [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=@"微信用户名或备注"; f.autocapitalizationType=UITextAutocapitalizationTypeNone;}]; [a addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]]; __weak __typeof__(self) weakSelf=self;
    [a addAction:[UIAlertAction actionWithTitle:@"创建" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){NSError *e=nil; [weakSelf.store addConversationForUser:a.textFields.firstObject.text ?: @"" error:&e]; [weakSelf.tableView reloadData]; if(e) [weakSelf presentStoreError:e title:@"创建本地会话失败"];}]]; [self presentViewController:a animated:YES completion:nil];
}
- (void)toggleGlobal { NSError *e=nil; BOOL next=!self.store.isGloballyEnabled; [self.store setGloballyEnabled:next error:&e]; [self.tableView reloadData]; if(e) [self presentStoreError:e title:@"全局开关保存失败"]; }
@end

void WXPresentLocalChatFromViewController(UIViewController *presenter) {
    if (!presenter || !presenter.viewIfLoaded.window || presenter.presentedViewController) return;
    WXLocalChatStore *store=[WXLocalChatStore sharedStore];
    if (!store) {
        UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"本地聊天不可用" message:@"本地存储尚未就绪，请稍后重试。原有数据不会被重置。" preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
        [presenter presentViewController:alert animated:YES completion:nil];
        return;
    }
    WXLocalChatListViewController *list=[[WXLocalChatListViewController alloc] initWithStore:store];
    if (!list) return;
    UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:list]; nav.modalPresentationStyle=UIModalPresentationFormSheet; [presenter presentViewController:nav animated:YES completion:nil];
}
