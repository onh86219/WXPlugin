#import "WXTasks.h"
#include <math.h>

@implementation WXTaskSendRecord
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)init {
    if ((self = [super init])) {
        _identifier = NSUUID.UUID.UUIDString;
        _messageItemIdentifier = @"";
        _recipientName = @"";
        _text = @"";
        _state = WXTaskSendRecordStatePending;
    }
    return self;
}
- (id)copyWithZone:(NSZone *)zone {
    WXTaskSendRecord *copy = [[[self class] allocWithZone:zone] init];
    copy.identifier = [self.identifier copy];
    copy.messageItemIdentifier = [self.messageItemIdentifier copy];
    copy.recipientName = [self.recipientName copy];
    copy.itemType = self.itemType;
    copy.text = [self.text copy] ?: @"";
    copy.attachmentName = [self.attachmentName copy];
    copy.displayName = [self.displayName copy];
    copy.state = self.state;
    copy.attemptCount = self.attemptCount;
    copy.lastAttemptDate = [self.lastAttemptDate copy];
    copy.lastError = [self.lastError copy];
    return copy;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:self.identifier forKey:@"id"];
    [coder encodeObject:self.messageItemIdentifier forKey:@"messageItemIdentifier"];
    [coder encodeObject:self.recipientName forKey:@"recipientName"];
    [coder encodeInteger:self.itemType forKey:@"itemType"];
    [coder encodeObject:self.text forKey:@"text"];
    [coder encodeObject:self.attachmentName forKey:@"attachmentName"];
    [coder encodeObject:self.displayName forKey:@"displayName"];
    [coder encodeInteger:self.state forKey:@"state"];
    [coder encodeInteger:(NSInteger)self.attemptCount forKey:@"attemptCount"];
    [coder encodeObject:self.lastAttemptDate forKey:@"lastAttemptDate"];
    [coder encodeObject:self.lastError forKey:@"lastError"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [self init])) {
        _identifier = [coder decodeObjectOfClass:NSString.class forKey:@"id"];
        _messageItemIdentifier = [coder decodeObjectOfClass:NSString.class forKey:@"messageItemIdentifier"];
        _recipientName = [coder decodeObjectOfClass:NSString.class forKey:@"recipientName"];
        _itemType = (WXTaskMessageItemType)[coder decodeIntegerForKey:@"itemType"];
        _text = [coder decodeObjectOfClass:NSString.class forKey:@"text"] ?: @"";
        _attachmentName = [coder decodeObjectOfClass:NSString.class forKey:@"attachmentName"];
        _displayName = [coder decodeObjectOfClass:NSString.class forKey:@"displayName"];
        _state = (WXTaskSendRecordState)[coder decodeIntegerForKey:@"state"];
        _attemptCount = (NSUInteger)[coder decodeIntegerForKey:@"attemptCount"];
        _lastAttemptDate = [coder decodeObjectOfClass:NSDate.class forKey:@"lastAttemptDate"];
        _lastError = [coder decodeObjectOfClass:NSString.class forKey:@"lastError"];
    }
    return self;
}
@end

@implementation WXTaskOccurrence
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)init {
    if ((self = [super init])) {
        _identifier = NSUUID.UUID.UUIDString;
        _state = WXTaskStateReadyForReview;
        _sendRecords = @[];
    }
    return self;
}
- (id)copyWithZone:(NSZone *)zone {
    WXTaskOccurrence *copy = [[[self class] allocWithZone:zone] init];
    copy.identifier = [self.identifier copy];
    copy.scheduledDate = [self.scheduledDate copy];
    copy.reviewedDate = [self.reviewedDate copy];
    copy.startedDate = [self.startedDate copy];
    copy.finishedDate = [self.finishedDate copy];
    copy.state = self.state;
    NSMutableArray *records = [NSMutableArray arrayWithCapacity:self.sendRecords.count];
    for (WXTaskSendRecord *record in self.sendRecords) [records addObject:[record copy]];
    copy.sendRecords = [records copy];
    return copy;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:self.identifier forKey:@"id"];
    [coder encodeObject:self.sendRecords ?: @[] forKey:@"sendRecords"];
    [coder encodeObject:self.scheduledDate forKey:@"scheduledDate"];
    [coder encodeObject:self.reviewedDate forKey:@"reviewedDate"];
    [coder encodeObject:self.startedDate forKey:@"startedDate"];
    [coder encodeObject:self.finishedDate forKey:@"finishedDate"];
    [coder encodeInteger:self.state forKey:@"state"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [self init])) {
        _identifier = [coder decodeObjectOfClass:NSString.class forKey:@"id"];
        _scheduledDate = [coder decodeObjectOfClass:NSDate.class forKey:@"scheduledDate"];
        _reviewedDate = [coder decodeObjectOfClass:NSDate.class forKey:@"reviewedDate"];
        _startedDate = [coder decodeObjectOfClass:NSDate.class forKey:@"startedDate"];
        _finishedDate = [coder decodeObjectOfClass:NSDate.class forKey:@"finishedDate"];
        NSInteger state = [coder containsValueForKey:@"state"] ? [coder decodeIntegerForKey:@"state"] : NSIntegerMin;
        _state = (WXTaskState)state;
        NSSet *recordClasses = [NSSet setWithObjects:NSArray.class, WXTaskSendRecord.class, NSString.class, NSDate.class, NSNumber.class, nil];
        NSArray *records = [coder decodeObjectOfClasses:recordClasses forKey:@"sendRecords"];
        _sendRecords = [records isKindOfClass:NSArray.class] ? records : @[];
    }
    return self;
}
@end

@implementation WXTaskMessageItem
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)init {
    if ((self = [super init])) {
        _identifier = NSUUID.UUID.UUIDString;
        _type = WXTaskMessageItemTypeText;
        _text = @"";
    }
    return self;
}
- (id)copyWithZone:(NSZone *)zone {
    WXTaskMessageItem *copy = [[[self class] allocWithZone:zone] init];
    copy.identifier = [self.identifier copy];
    copy.type = self.type;
    copy.text = [self.text copy] ?: @"";
    copy.attachmentName = [self.attachmentName copy];
    copy.displayName = [self.displayName copy];
    return copy;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:self.identifier forKey:@"id"];
    [coder encodeInteger:self.type forKey:@"type"];
    [coder encodeObject:self.text forKey:@"text"];
    [coder encodeObject:self.attachmentName forKey:@"attachmentName"];
    [coder encodeObject:self.displayName forKey:@"displayName"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [self init])) {
        _identifier = [coder decodeObjectOfClass:NSString.class forKey:@"id"] ?: NSUUID.UUID.UUIDString;
        _type = [coder containsValueForKey:@"type"] ? (WXTaskMessageItemType)[coder decodeIntegerForKey:@"type"] : WXTaskMessageItemTypeText;
        _text = [coder decodeObjectOfClass:NSString.class forKey:@"text"] ?: @"";
        _attachmentName = [coder decodeObjectOfClass:NSString.class forKey:@"attachmentName"];
        _displayName = [coder decodeObjectOfClass:NSString.class forKey:@"displayName"];
    }
    return self;
}
@end

@implementation WXTaskPlan
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)init {
    if ((self = [super init])) {
        _identifier = NSUUID.UUID.UUIDString;
        _taskName = @"";
        _userNames = @[];
        _weekdays = @[];
        _plannedFireDate = nil;
        _repeatMode = WXScheduleRepeatOnce;
        _offsetDirection = WXScheduleOffsetNone;
        _enabled = YES;
        _state = WXTaskStateDraft;
        _occurrences = @[];
        _messageItems = @[];
    }
    return self;
}
- (BOOL)materializeNextRunAfter:(NSDate *)date calendar:(NSCalendar *)calendar
                 minimumOffset:(NSInteger)minimum maximumOffset:(NSInteger)maximum {
    if (!date || !calendar || minimum < 0 || maximum < minimum || maximum > 3600 ||
        self.offsetDirection < WXScheduleOffsetNone || self.offsetDirection > WXScheduleOffsetLater ||
        self.repeatMode < WXScheduleRepeatOnce || self.repeatMode > WXScheduleRepeatMonthly) return NO;
    NSDate *base = [WXScheduleEngine nextBaseDateAfter:date mode:self.repeatMode hour:self.hour
                                               minute:self.minute weekdays:self.weekdays
                                           dayOfMonth:self.dayOfMonth onceDate:self.onceDate calendar:calendar];
    if (!base) return NO;
    // Draw the offset exactly once. If an early offset pushes this occurrence
    // into the past, retain that same offset and advance to the next recurrence.
    // This avoids both a past-due task and a fresh random draw on each retry.
    NSInteger offset = self.offsetDirection == WXScheduleOffsetNone ? 0 :
        [WXScheduleEngine randomOffsetBetween:minimum maximum:maximum];
    if (offset < 0) return NO;
    for (NSUInteger attempt = 0; attempt < 370; attempt++) {
        NSDate *actual = [WXScheduleEngine dateByApplyingOffset:offset direction:self.offsetDirection toBaseDate:base];
        if (actual && [actual compare:date] == NSOrderedDescending) {
            self.baseFireDate = base;
            self.appliedOffsetSeconds = offset;
            self.plannedFireDate = actual;
            return YES;
        }
        // A one-time task has no later occurrence. Repeating tasks advance
        // strictly beyond the skipped base date, preserving the selected offset.
        if (self.repeatMode == WXScheduleRepeatOnce) return NO;
        base = [WXScheduleEngine nextBaseDateAfter:base mode:self.repeatMode hour:self.hour
                                           minute:self.minute weekdays:self.weekdays
                                       dayOfMonth:self.dayOfMonth onceDate:self.onceDate calendar:calendar];
        if (!base) return NO;
    }
    return NO;
}
- (id)copyWithZone:(NSZone *)zone {
    WXTaskPlan *copy = [[[self class] allocWithZone:zone] init];
    copy.identifier = [self.identifier copy];
    copy.taskName = [self.taskName copy] ?: @"";
    copy.userNames = [self.userNames copy] ?: @[];
    NSMutableArray<WXTaskMessageItem *> *messageCopies = [NSMutableArray arrayWithCapacity:self.messageItems.count];
    for (WXTaskMessageItem *item in self.messageItems) [messageCopies addObject:[item copy]];
    copy.messageItems = [messageCopies copy];
    copy.plannedFireDate = [self.plannedFireDate copy];
    copy.baseFireDate = [self.baseFireDate copy];
    copy.appliedOffsetSeconds = self.appliedOffsetSeconds;
    copy.repeatMode = self.repeatMode;
    copy.offsetDirection = self.offsetDirection;
    copy.weekdays = [self.weekdays copy] ?: @[];
    copy.hour = self.hour;
    copy.minute = self.minute;
    copy.dayOfMonth = self.dayOfMonth;
    copy.onceDate = [self.onceDate copy];
    copy.enabled = self.enabled;
    copy.state = self.state;
    copy.lastRunDate = [self.lastRunDate copy];
    copy.lastError = [self.lastError copy];
    NSMutableArray<WXTaskOccurrence *> *occurrenceCopies = [NSMutableArray arrayWithCapacity:self.occurrences.count];
    for (WXTaskOccurrence *occurrence in self.occurrences) [occurrenceCopies addObject:[occurrence copy]];
    copy.occurrences = [occurrenceCopies copy];
    copy.revision = self.revision;
    return copy;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:self.identifier forKey:@"id"];
    [coder encodeObject:self.taskName forKey:@"taskName"];
    [coder encodeObject:self.userNames forKey:@"users"];
    [coder encodeObject:self.messageItems ?: @[] forKey:@"messageItems"];
    [coder encodeObject:self.plannedFireDate forKey:@"fireDate"];
    [coder encodeObject:self.baseFireDate forKey:@"baseFireDate"];
    [coder encodeInteger:self.appliedOffsetSeconds forKey:@"offsetSeconds"];
    [coder encodeInteger:self.repeatMode forKey:@"repeatMode"];
    [coder encodeInteger:self.offsetDirection forKey:@"offsetDirection"];
    [coder encodeObject:self.weekdays forKey:@"weekdays"];
    [coder encodeInteger:self.hour forKey:@"hour"];
    [coder encodeInteger:self.minute forKey:@"minute"];
    [coder encodeInteger:self.dayOfMonth forKey:@"dayOfMonth"];
    [coder encodeObject:self.onceDate forKey:@"onceDate"] ;
    [coder encodeBool:self.enabled forKey:@"enabled"];
    [coder encodeInteger:self.state forKey:@"state"];
    [coder encodeObject:self.lastRunDate forKey:@"lastRunDate"];
    [coder encodeObject:self.lastError forKey:@"lastError"];
    [coder encodeObject:self.occurrences ?: @[] forKey:@"occurrences"];
    [coder encodeInteger:(NSInteger)self.revision forKey:@"revision"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if ((self = [self init])) {
        _identifier = [coder decodeObjectOfClass:NSString.class forKey:@"id"];
        _taskName = [coder decodeObjectOfClass:NSString.class forKey:@"taskName"] ?: @"历史任务（请编辑名称）";
        _userNames = [coder decodeObjectOfClasses:[NSSet setWithObjects:NSArray.class, NSString.class, nil] forKey:@"users"];
        NSSet *messageClasses = [NSSet setWithObjects:NSArray.class, WXTaskMessageItem.class, NSString.class, NSNumber.class, nil];
        NSArray *decodedMessageItems = [coder decodeObjectOfClasses:messageClasses forKey:@"messageItems"];
        _messageItems = [decodedMessageItems isKindOfClass:NSArray.class] ? decodedMessageItems : @[];
        _plannedFireDate = [coder decodeObjectOfClass:NSDate.class forKey:@"fireDate"];
        _baseFireDate = [coder decodeObjectOfClass:NSDate.class forKey:@"baseFireDate"];
        _appliedOffsetSeconds = [coder decodeIntegerForKey:@"offsetSeconds"];
        NSInteger repeat = [coder containsValueForKey:@"repeatMode"] ? [coder decodeIntegerForKey:@"repeatMode"] : NSIntegerMin;
        _repeatMode = (WXScheduleRepeatMode)repeat;
        NSInteger direction = [coder containsValueForKey:@"offsetDirection"] ? [coder decodeIntegerForKey:@"offsetDirection"] : NSIntegerMin;
        _offsetDirection = (WXScheduleOffsetDirection)direction;
        _weekdays = [coder decodeObjectOfClasses:[NSSet setWithObjects:NSArray.class, NSNumber.class, nil] forKey:@"weekdays"];
        _hour = [coder containsValueForKey:@"hour"] ? [coder decodeIntegerForKey:@"hour"] : NSIntegerMin;
        _minute = [coder containsValueForKey:@"minute"] ? [coder decodeIntegerForKey:@"minute"] : NSIntegerMin;
        _dayOfMonth = [coder containsValueForKey:@"dayOfMonth"] ? [coder decodeIntegerForKey:@"dayOfMonth"] : NSIntegerMin;
        _onceDate = [coder decodeObjectOfClass:NSDate.class forKey:@"onceDate"];
        _enabled = [coder decodeBoolForKey:@"enabled"];
        NSInteger state = [coder containsValueForKey:@"state"] ? [coder decodeIntegerForKey:@"state"] : NSIntegerMin;
        _state = (WXTaskState)state;
        _lastRunDate = [coder decodeObjectOfClass:NSDate.class forKey:@"lastRunDate"];
        _lastError = [coder decodeObjectOfClass:NSString.class forKey:@"lastError"];
        NSSet *occurrenceClasses = [NSSet setWithObjects:NSArray.class, WXTaskOccurrence.class, WXTaskSendRecord.class, NSString.class, NSDate.class, NSNumber.class, nil];
        NSArray *decodedOccurrences = [coder decodeObjectOfClasses:occurrenceClasses forKey:@"occurrences"];
        _occurrences = [decodedOccurrences isKindOfClass:NSArray.class] ? decodedOccurrences : @[];
        _revision = (NSUInteger)([coder containsValueForKey:@"revision"] ? [coder decodeIntegerForKey:@"revision"] : NSIntegerMin);
    }
    return self;
}
@end


static BOOL WXTaskFail(NSError **error, NSInteger code, NSString *message) {
    if (error) *error = [NSError errorWithDomain:@"WXTaskStore" code:code
                                        userInfo:@{NSLocalizedDescriptionKey: message ?: @"Invalid task archive."}];
    return NO;
}

static BOOL WXTaskIsValid(WXTaskPlan *task, NSError **error) {
    if (![task isKindOfClass:WXTaskPlan.class])
        return WXTaskFail(error, 10, @"Task record has an unsupported type; original data was preserved.");
    if (![task.identifier isKindOfClass:NSString.class] || task.identifier.length == 0)
        return WXTaskFail(error, 11, @"Task identifier is missing or invalid; original data was preserved.");
    if (![task.taskName isKindOfClass:NSString.class] ||
        [[task.taskName stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] length] == 0 ||
        task.taskName.length > 60)
        return WXTaskFail(error, 60, @"Task name is required and must contain 1–60 characters; original data was preserved.");
    if (![task.userNames isKindOfClass:NSArray.class] || task.userNames.count > 500)
        return WXTaskFail(error, 12, @"Task recipient list is invalid or exceeds 500 entries; original data was preserved.");
    NSMutableSet<NSString *> *names = [NSMutableSet set];
    for (id value in task.userNames) {
        if (![value isKindOfClass:NSString.class] || [(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length == 0 || [names containsObject:value])
            return WXTaskFail(error, 13, @"Task recipients contain an empty, invalid or duplicate username; original data was preserved.");
        [names addObject:value];
    }
    if (![task.messageItems isKindOfClass:NSArray.class] || task.messageItems.count > 100)
        return WXTaskFail(error, 61, @"Task message content is invalid or exceeds 100 ordered items; original data was preserved.");
    NSMutableSet<NSString *> *messageIDs = [NSMutableSet set];
    for (id value in task.messageItems) {
        if (![value isKindOfClass:WXTaskMessageItem.class])
            return WXTaskFail(error, 62, @"Task message content contains an unsupported item; original data was preserved.");
        WXTaskMessageItem *item = (WXTaskMessageItem *)value;
        if (![item.identifier isKindOfClass:NSString.class] || item.identifier.length == 0 ||
            [messageIDs containsObject:item.identifier] ||
            item.type < WXTaskMessageItemTypeText || item.type > WXTaskMessageItemTypeFile)
            return WXTaskFail(error, 63, @"Task message item identity or type is invalid; original data was preserved.");
        [messageIDs addObject:item.identifier];
        if (item.type == WXTaskMessageItemTypeText) {
            if (![item.text isKindOfClass:NSString.class] ||
                item.text.length == 0 || item.text.length > 20000 ||
                item.attachmentName.length > 0)
                return WXTaskFail(error, 64, @"Text item must contain 1–20000 characters and no attachment; original data was preserved.");
        } else {
            NSString *name = item.attachmentName;
            NSString *display = item.displayName;
            if (![name isKindOfClass:NSString.class] || name.length == 0 ||
                ![[name lastPathComponent] isEqualToString:name] ||
                [name containsString:@"/"] || [name containsString:@"\\"] ||
                ![display isKindOfClass:NSString.class] || display.length == 0 || display.length > 255)
                return WXTaskFail(error, 65, @"Attachment item has an unsafe stored name or invalid display name; original data was preserved.");
        }
    }
    if (task.repeatMode < WXScheduleRepeatOnce || task.repeatMode > WXScheduleRepeatMonthly ||
        task.offsetDirection < WXScheduleOffsetNone || task.offsetDirection > WXScheduleOffsetLater ||
        task.state < WXTaskStateDraft || task.state > WXTaskStateCancelled)
        return WXTaskFail(error, 14, @"Task contains an unknown repeat, offset or state value; original data was preserved.");
    if (task.hour < 0 || task.hour > 23 || task.minute < 0 || task.minute > 59 ||
        task.dayOfMonth < 1 || task.dayOfMonth > 31 || task.appliedOffsetSeconds < 0 || task.appliedOffsetSeconds > 3600)
        return WXTaskFail(error, 15, @"Task calendar or offset fields are outside valid ranges; original data was preserved.");
    if (task.plannedFireDate && ![task.plannedFireDate isKindOfClass:NSDate.class])
        return WXTaskFail(error, 16, @"Task planned date is invalid; original data was preserved.");
    if (task.baseFireDate && ![task.baseFireDate isKindOfClass:NSDate.class])
        return WXTaskFail(error, 17, @"Task base date is invalid; original data was preserved.");
    if (task.onceDate && ![task.onceDate isKindOfClass:NSDate.class])
        return WXTaskFail(error, 18, @"Task one-time date is invalid; original data was preserved.");
    if (task.lastRunDate && ![task.lastRunDate isKindOfClass:NSDate.class])
        return WXTaskFail(error, 19, @"Task last-run date is invalid; original data was preserved.");
    if (task.lastError && ![task.lastError isKindOfClass:NSString.class])
        return WXTaskFail(error, 20, @"Task error field is invalid; original data was preserved.");
    if (![task.weekdays isKindOfClass:NSArray.class])
        return WXTaskFail(error, 21, @"Task weekday list is invalid; original data was preserved.");
    NSMutableSet<NSNumber *> *days = [NSMutableSet set];
    for (id value in task.weekdays) {
        if (![value isKindOfClass:NSNumber.class])
            return WXTaskFail(error, 22, @"Task weekday list contains a non-numeric value; original data was preserved.");
        NSInteger day = [value integerValue];
        if (day < 1 || day > 7 || [days containsObject:@(day)])
            return WXTaskFail(error, 23, @"Task weekday list contains an invalid or duplicate day; original data was preserved.");
        [days addObject:@(day)];
    }
    if (task.repeatMode == WXScheduleRepeatWeekly && task.state != WXTaskStateDraft && days.count == 0)
        return WXTaskFail(error, 24, @"Weekly task must contain at least one weekday; original data was preserved.");
    if (task.state == WXTaskStateScheduled && (!task.enabled || !task.plannedFireDate || !task.baseFireDate || task.userNames.count == 0 || (task.repeatMode == WXScheduleRepeatOnce && !task.onceDate)))
        return WXTaskFail(error, 25, @"Scheduled task requires an enabled state, planned date and 1–500 recipients; original data was preserved.");
    if (task.offsetDirection == WXScheduleOffsetNone && task.appliedOffsetSeconds != 0)
        return WXTaskFail(error, 29, @"Task offset direction and applied offset disagree; original data was preserved.");
    if (task.plannedFireDate && task.baseFireDate) {
        NSTimeInterval expectedDelta = task.offsetDirection == WXScheduleOffsetEarlier ? -(NSTimeInterval)task.appliedOffsetSeconds :
                                       task.offsetDirection == WXScheduleOffsetLater ? (NSTimeInterval)task.appliedOffsetSeconds : 0.0;
        NSTimeInterval actualDelta = [task.plannedFireDate timeIntervalSinceDate:task.baseFireDate];
        if (fabs(actualDelta - expectedDelta) > 0.5)
            return WXTaskFail(error, 40, @"Task planned date does not match its persisted base date and offset; original data was preserved.");
    }
    if (task.state == WXTaskStateScheduled && task.plannedFireDate && task.baseFireDate &&
        [task.plannedFireDate compare:task.baseFireDate] == NSOrderedSame &&
        task.offsetDirection != WXScheduleOffsetNone && task.appliedOffsetSeconds != 0)
        return WXTaskFail(error, 41, @"Scheduled task offset metadata is inconsistent; original data was preserved.");
    if (![task.occurrences isKindOfClass:NSArray.class] || task.occurrences.count > 10000)
        return WXTaskFail(error, 45, @"Task occurrence history is invalid or exceeds its safety limit; original data was preserved.");
    NSMutableSet<NSString *> *occurrenceIDs = [NSMutableSet set];
    NSMutableSet<NSString *> *occurrenceDates = [NSMutableSet set];
    WXTaskOccurrence *openOccurrence = nil;
    NSUInteger openOccurrenceCount = 0;
    for (id item in task.occurrences) {
        if (![item isKindOfClass:WXTaskOccurrence.class])
            return WXTaskFail(error, 46, @"Task occurrence history contains an unsupported record; original data was preserved.");
        WXTaskOccurrence *occurrence = (WXTaskOccurrence *)item;
        if (![occurrence.identifier isKindOfClass:NSString.class] || occurrence.identifier.length == 0 ||
            ![occurrence.scheduledDate isKindOfClass:NSDate.class] || ![occurrence.reviewedDate isKindOfClass:NSDate.class] ||
            (occurrence.startedDate && ![occurrence.startedDate isKindOfClass:NSDate.class]) ||
            (occurrence.finishedDate && ![occurrence.finishedDate isKindOfClass:NSDate.class]) ||
            occurrence.state < WXTaskStateReadyForReview || occurrence.state > WXTaskStateCancelled ||
            [occurrenceIDs containsObject:occurrence.identifier])
            return WXTaskFail(error, 47, @"Task occurrence history contains invalid or duplicate identity/state data; original data was preserved.");
        if (![occurrence.sendRecords isKindOfClass:NSArray.class] || occurrence.sendRecords.count > 10000)
            return WXTaskFail(error, 69, @"Occurrence send history is invalid or exceeds its safety limit; original data was preserved.");
        NSMutableSet<NSString *> *recordIDs = [NSMutableSet set];
        NSMutableSet<NSString *> *recordPairs = [NSMutableSet set];
        for (id recordObject in occurrence.sendRecords) {
            if (![recordObject isKindOfClass:WXTaskSendRecord.class])
                return WXTaskFail(error, 70, @"Occurrence send history contains an unsupported record; original data was preserved.");
            WXTaskSendRecord *record = (WXTaskSendRecord *)recordObject;
            if (![record.identifier isKindOfClass:NSString.class] || record.identifier.length == 0 ||
                [recordIDs containsObject:record.identifier] ||
                ![record.messageItemIdentifier isKindOfClass:NSString.class] || record.messageItemIdentifier.length == 0 ||
                ![record.recipientName isKindOfClass:NSString.class] || record.recipientName.length == 0 ||
                record.itemType < WXTaskMessageItemTypeText || record.itemType > WXTaskMessageItemTypeFile ||
                record.state < WXTaskSendRecordStatePending || record.state > WXTaskSendRecordStateUncertain ||
                record.attemptCount > 100000 ||
                (record.lastAttemptDate && ![record.lastAttemptDate isKindOfClass:NSDate.class]) ||
                (record.lastError && (![record.lastError isKindOfClass:NSString.class] || record.lastError.length > 2000)))
                return WXTaskFail(error, 71, @"Occurrence send record contains invalid identity, state or audit data; original data was preserved.");
            NSString *pair = [NSString stringWithFormat:@"%@\n%@", record.recipientName, record.messageItemIdentifier];
            if ([recordPairs containsObject:pair])
                return WXTaskFail(error, 72, @"Occurrence contains duplicate recipient/message records; original data was preserved.");
            [recordIDs addObject:record.identifier];
            [recordPairs addObject:pair];
            if (record.itemType == WXTaskMessageItemTypeText) {
                if (![record.text isKindOfClass:NSString.class] || record.text.length == 0 ||
                    record.text.length > 20000 || record.attachmentName.length > 0)
                    return WXTaskFail(error, 73, @"Occurrence text snapshot is invalid; original data was preserved.");
            } else if (![record.attachmentName isKindOfClass:NSString.class] || record.attachmentName.length == 0 ||
                       ![[record.attachmentName lastPathComponent] isEqualToString:record.attachmentName] ||
                       [record.attachmentName containsString:@"/"] || [record.attachmentName containsString:@"\\"] ||
                       ![record.displayName isKindOfClass:NSString.class] || record.displayName.length == 0 ||
                       record.displayName.length > 255 || record.text.length > 20000) {
                return WXTaskFail(error, 74, @"Occurrence attachment snapshot is invalid; original data was preserved.");
            }
        }
        NSString *dateKey = [NSString stringWithFormat:@"%.6f", occurrence.scheduledDate.timeIntervalSince1970];
        if ([occurrenceDates containsObject:dateKey])
            return WXTaskFail(error, 48, @"Task occurrence history contains duplicate scheduled occurrences; original data was preserved.");
        [occurrenceIDs addObject:occurrence.identifier];
        [occurrenceDates addObject:dateKey];
        if (occurrence.state == WXTaskStateReadyForReview && (occurrence.startedDate || occurrence.finishedDate))
            return WXTaskFail(error, 49, @"Unstarted occurrence contains start/finish timestamps; original data was preserved.");
        if (occurrence.state == WXTaskStateRunning && (!occurrence.startedDate || occurrence.finishedDate || [occurrence.startedDate compare:occurrence.reviewedDate] == NSOrderedAscending))
            return WXTaskFail(error, 49, @"Running occurrence timestamps are inconsistent; original data was preserved.");
        if ((occurrence.state == WXTaskStateSucceeded || occurrence.state == WXTaskStateFailed || occurrence.state == WXTaskStateCancelled) && !occurrence.finishedDate)
            return WXTaskFail(error, 50, @"Finished occurrence is missing its completion timestamp; original data was preserved.");
        if (occurrence.finishedDate && occurrence.startedDate && [occurrence.finishedDate compare:occurrence.startedDate] == NSOrderedAscending)
            return WXTaskFail(error, 50, @"Occurrence completion precedes its start timestamp; original data was preserved.");
        if ([occurrence.reviewedDate compare:occurrence.scheduledDate] == NSOrderedAscending)
            return WXTaskFail(error, 50, @"Occurrence review precedes its scheduled date; original data was preserved.");
        if (occurrence.finishedDate && [occurrence.finishedDate compare:occurrence.reviewedDate] == NSOrderedAscending)
            return WXTaskFail(error, 50, @"Occurrence completion precedes its review timestamp; original data was preserved.");
        if (!occurrence.finishedDate) { openOccurrence = occurrence; openOccurrenceCount += 1; }
    }
    if (openOccurrenceCount > 1 ||
        (openOccurrence && task.state != WXTaskStateReadyForReview && task.state != WXTaskStateRunning) ||
        (openOccurrence && openOccurrence.state != task.state))
        return WXTaskFail(error, 60, @"Task state and its open occurrence are inconsistent; original data was preserved.");
    if (task.revision > (NSUInteger)NSIntegerMax)
        return WXTaskFail(error, 26, @"Task revision is outside the supported range; original data was preserved.");
    return YES;
}


@implementation WXTaskStore
+ (instancetype)sharedStore {
    // Cache only a successfully constructed instance. A transient filesystem
    // failure must not permanently consume a dispatch_once token.
    static WXTaskStore *store = nil;
    static BOOL recoveryAttempted = NO;
    @synchronized ([WXTaskStore class]) {
        if (!store) {
            NSFileManager *manager = [NSFileManager defaultManager];
            NSURL *support = [[manager URLsForDirectory:NSApplicationSupportDirectory
                                               inDomains:NSUserDomainMask] firstObject];
            if (!support) {
                NSLog(@"[WXPlugin] task store unavailable: Application Support URL is nil");
                return nil;
            }

            NSURL *folder = [support URLByAppendingPathComponent:@"WXPlugin" isDirectory:YES];
            NSError *directoryError = nil;
            if (![manager createDirectoryAtURL:folder
                   withIntermediateDirectories:YES
                                    attributes:nil
                                         error:&directoryError]) {
                NSLog(@"[WXPlugin] task store directory creation failed: %@", directoryError);
                return nil;
            }

            NSString *path = [[folder URLByAppendingPathComponent:@"tasks.archive"] path];
            if (path.length == 0) {
                NSLog(@"[WXPlugin] task store unavailable: storage path is empty");
                return nil;
            }

            WXTaskStore *candidate = [[self alloc] initWithStoragePath:path];
            if (!candidate) {
                NSLog(@"[WXPlugin] task store initialization failed");
                return nil;
            }
            store = candidate;
        }

        // This is a process-start recovery pass: sharedStore is created before
        // any task executor can start in this process. Never repeat it while the
        // process is alive, or a future in-flight send could be misclassified.
        if (store && !recoveryAttempted) {
            recoveryAttempted = YES;
            NSError *recoveryError = nil;
            if (![store recoverInterruptedSendsAtDate:NSDate.date error:&recoveryError]) {
                NSLog(@"[WXPlugin] interrupted-send recovery failed safely; archive preserved: %@", recoveryError);
            }
        }
    }
    return store;
}
- (instancetype)initWithStoragePath:(NSString *)storagePath {
    NSParameterAssert(storagePath.length > 0);
    if ((self = [super init])) _storagePath = [storagePath copy];
    return self;
}
- (BOOL)recoverInterruptedSendsAtDate:(NSDate *)date error:(NSError **)error {
    if (![date isKindOfClass:NSDate.class])
        return WXTaskFail(error, 84, @"A valid recovery timestamp is required.");

    @synchronized ([WXTaskStore class]) {
        NSArray<WXTaskPlan *> *loaded = [self loadTasks:error];
        if (!loaded) return NO;
        NSMutableArray<WXTaskPlan *> *tasks = [loaded mutableCopy];
        BOOL changed = NO;
        NSUInteger recoveredCount = 0;

        for (WXTaskPlan *task in tasks) {
            BOOL taskChanged = NO;
            for (WXTaskOccurrence *occurrence in task.occurrences) {
                for (WXTaskSendRecord *record in occurrence.sendRecords) {
                    if (record.state != WXTaskSendRecordStateSending) continue;
                    if (!taskChanged && task.revision >= (NSUInteger)NSIntegerMax)
                        return WXTaskFail(error, 85, @"Task revision limit reached; interrupted send records were not changed.");

                    // A process restart means the previous in-flight result was
                    // not durably confirmed. Preserve the attempt timestamp/count,
                    // mark delivery uncertain, and never enqueue an automatic retry.
                    record.state = WXTaskSendRecordStateUncertain;
                    record.lastError = [NSString stringWithFormat:
                        @"微信进程在 %@ 恢复时发现上次发送未确认；请核对微信聊天记录后人工处理，禁止自动重发。",
                        date];
                    taskChanged = YES;
                    recoveredCount += 1;
                }
            }
            if (taskChanged) {
                task.revision += 1;
                if (!WXTaskIsValid(task, error)) return NO;
                changed = YES;
            }
        }

        if (!changed) return YES;
        if (![self writeTasks:tasks error:error]) return NO;
        NSLog(@"[WXPlugin] recovered %lu interrupted send record(s) as Uncertain; no messages were resent.",
              (unsigned long)recoveredCount);
        return YES;
    }
}

- (NSString *)attachmentDirectoryPath {
    return [[self.storagePath stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"TaskAttachments"];
}
- (NSString *)importAttachmentAtURL:(NSURL *)url displayName:(NSString *)displayName error:(NSError **)error {
    if (![url isKindOfClass:NSURL.class] || !url.isFileURL ||
        ![displayName isKindOfClass:NSString.class] || displayName.length == 0 || displayName.length > 255) {
        WXTaskFail(error, 66, @"A valid local attachment and display name are required.");
        return nil;
    }
    BOOL accessed = [url startAccessingSecurityScopedResource];
    NSFileManager *manager = NSFileManager.defaultManager;
    NSDictionary *attributes = [manager attributesOfItemAtPath:url.path error:error];
    if (!attributes || ![attributes[NSFileType] isEqualToString:NSFileTypeRegular]) {
        if (!error || !*error) WXTaskFail(error, 67, @"The selected attachment is not a readable regular file.");
        if (accessed) [url stopAccessingSecurityScopedResource];
        return nil;
    }
    unsigned long long size = [attributes[NSFileSize] unsignedLongLongValue];
    if (size == 0 || size > 100ULL * 1024ULL * 1024ULL) {
        WXTaskFail(error, 68, @"Attachments must be non-empty and no larger than 100 MB.");
        if (accessed) [url stopAccessingSecurityScopedResource];
        return nil;
    }
    NSString *extension = url.pathExtension.lowercaseString;
    NSCharacterSet *allowed = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789"];
    if (extension.length > 12 || (extension.length && [extension rangeOfCharacterFromSet:allowed.invertedSet].location != NSNotFound))
        extension = @"dat";
    NSString *storedName = [NSString stringWithFormat:@"%@%@", NSUUID.UUID.UUIDString, extension.length ? [@"." stringByAppendingString:extension] : @".dat"];
    NSString *directory = [self attachmentDirectoryPath];
    NSError *directoryError = nil;
    if (![manager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:&directoryError]) {
        if (error) *error = directoryError;
        if (accessed) [url stopAccessingSecurityScopedResource];
        return nil;
    }
    NSString *destination = [directory stringByAppendingPathComponent:storedName];
    NSError *copyError = nil;
    BOOL copied = [manager copyItemAtURL:url toURL:[NSURL fileURLWithPath:destination] error:&copyError];
    if (accessed) [url stopAccessingSecurityScopedResource];
    if (!copied) {
        if (error) *error = copyError;
        return nil;
    }
    return storedName;
}
- (NSURL *)URLForAttachmentNamed:(NSString *)filename {
    if (![filename isKindOfClass:NSString.class] || filename.length == 0 ||
        ![[filename lastPathComponent] isEqualToString:filename] ||
        [filename containsString:@"/"] || [filename containsString:@"\\"]) return nil;
    NSString *path = [[self attachmentDirectoryPath] stringByAppendingPathComponent:filename];
    if (![NSFileManager.defaultManager fileExistsAtPath:path]) return nil;
    return [NSURL fileURLWithPath:path];
}
- (NSArray<WXTaskPlan *> *)readUnlocked:(NSError **)error {
    NSError *readError = nil;
    NSData *data = [NSData dataWithContentsOfFile:self.storagePath options:0 error:&readError];
    if (!data) {
        if (error) *error = readError ?: [NSError errorWithDomain:@"WXTaskStore" code:1 userInfo:@{NSLocalizedDescriptionKey:@"Task archive could not be read; original data was preserved."}];
        return nil;
    }
    NSSet *classes = [NSSet setWithObjects:NSArray.class, WXTaskPlan.class, WXTaskOccurrence.class, WXTaskSendRecord.class, WXTaskMessageItem.class, NSString.class, NSDate.class, NSNumber.class, nil];
    NSError *decodeError = nil;
    id decoded = [NSKeyedUnarchiver unarchivedObjectOfClasses:classes fromData:data error:&decodeError];
    if (![decoded isKindOfClass:NSArray.class]) {
        if (error) *error = decodeError ?: [NSError errorWithDomain:@"WXTaskStore" code:4 userInfo:@{NSLocalizedDescriptionKey:@"Task archive has an invalid root object; original data was preserved."}];
        return nil;
    }
    NSMutableArray<WXTaskPlan *> *valid = [NSMutableArray arrayWithCapacity:[(NSArray *)decoded count]];
    NSMutableSet<NSString *> *identifiers = [NSMutableSet set];
    for (id item in (NSArray *)decoded) {
        if (![item isKindOfClass:WXTaskPlan.class] || !WXTaskIsValid((WXTaskPlan *)item, error)) return nil;
        WXTaskPlan *task = (WXTaskPlan *)item;
        if ([identifiers containsObject:task.identifier]) {
            WXTaskFail(error, 27, @"Task archive contains duplicate task identifiers; original data was preserved.");
            return nil;
        }
        [identifiers addObject:task.identifier];
        [valid addObject:task];
    }
    return [valid copy];
}
- (NSArray<WXTaskPlan *> *)loadTasks:(NSError **)error {
    @synchronized ([WXTaskStore class]) {
        // fileExistsAtPath: may report NO for both a missing file and a path
        // that cannot be inspected. Only an explicit Cocoa "no such file"
        // result is treated as a fresh store; permission and I/O failures
        // must lock writes rather than masquerade as an empty task list.
        NSError *attributesError = nil;
        NSDictionary *attributes = [[NSFileManager defaultManager]
            attributesOfItemAtPath:self.storagePath error:&attributesError];
        if (!attributes) {
            // Foundation may report a missing path from attributesOfItemAtPath:
            // as either NSFileNoSuchFileError or NSFileReadNoSuchFileError.
            // Treat both explicit Cocoa "not found" codes as a fresh store;
            // permission and other I/O failures must still block writes.
            BOOL definitelyMissing = [attributesError.domain isEqualToString:NSCocoaErrorDomain] &&
                (attributesError.code == NSFileNoSuchFileError ||
                 attributesError.code == NSFileReadNoSuchFileError);
            if (definitelyMissing) return @[];
            if (error) *error = attributesError ?: [NSError errorWithDomain:@"WXTaskStore" code:30
                userInfo:@{NSLocalizedDescriptionKey:@"Task archive path could not be inspected; original data was preserved."}];
            return nil;
        }
        if ([attributes[NSFileType] isEqualToString:NSFileTypeDirectory]) {
            if (error) *error = [NSError errorWithDomain:@"WXTaskStore" code:31
                userInfo:@{NSLocalizedDescriptionKey:@"Task archive path points to a directory; original data was preserved."}];
            return nil;
        }
        // Do not turn a corrupt/unreadable archive into an empty task list:
        // callers that mutate the store must not overwrite recoverable data.
        return [self readUnlocked:error];
    }
}
- (BOOL)writeTasks:(NSArray<WXTaskPlan *> *)tasks error:(NSError **)error {
    NSError *archiveError = nil;
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:tasks requiringSecureCoding:YES error:&archiveError];
    if (!data) { if (error) *error = archiveError; return NO; }
    NSString *directory = [self.storagePath stringByDeletingLastPathComponent];
    NSError *dirError = nil;
    BOOL directoryReady = [[NSFileManager defaultManager]
        createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:&dirError];
    if (!directoryReady) {
        if (error) *error = dirError ?: [NSError errorWithDomain:@"WXTaskStore" code:32
            userInfo:@{NSLocalizedDescriptionKey:@"Task storage directory could not be prepared; existing task data was preserved."}];
        return NO;
    }
    return [data writeToFile:self.storagePath options:NSDataWritingAtomic error:error];
}
- (BOOL)saveTask:(WXTaskPlan *)task error:(NSError **)error {
    if (!WXTaskIsValid(task, error)) return NO;
    @synchronized ([WXTaskStore class]) {
        NSArray<WXTaskPlan *> *loaded = [self loadTasks:error];
        if (!loaded) return NO;
        NSError *copyError = nil;
        NSData *copyData = [NSKeyedArchiver archivedDataWithRootObject:task requiringSecureCoding:YES error:&copyError];
        WXTaskPlan *candidate = copyData ? [NSKeyedUnarchiver unarchivedObjectOfClass:WXTaskPlan.class fromData:copyData error:&copyError] : nil;
        if (!candidate) { if (error) *error = copyError; return NO; }
        NSMutableArray *tasks = [loaded mutableCopy];
        NSUInteger index = [tasks indexOfObjectPassingTest:^BOOL(WXTaskPlan *obj, NSUInteger idx, BOOL *stop) { return [obj.identifier isEqualToString:candidate.identifier]; }];
        if (index == NSNotFound) {
            // New tasks must start at revision zero. This prevents callers from
            // introducing an arbitrary revision that could mask stale state.
            if (candidate.revision != 0) {
                return WXTaskFail(error, 35, @"A new task must start at revision zero.");
            }
        } else {
            WXTaskPlan *stored = tasks[index];
            // Optimistic concurrency: a stale in-memory task must never replace
            // a newer archive revision written by another screen/store instance.
            if (candidate.revision != stored.revision) {
                return WXTaskFail(error, 36, @"Task changed since it was loaded; reload it before saving.");
            }
            if (stored.revision >= (NSUInteger)NSIntegerMax) {
                return WXTaskFail(error, 37, @"Task revision limit reached; the task was not changed.");
            }
        }
        candidate.revision += 1;
        if (index == NSNotFound) [tasks addObject:candidate]; else tasks[index] = candidate;
        if (![self writeTasks:tasks error:error]) return NO;
        task.revision = candidate.revision;
        return YES;
    }
}
- (BOOL)deleteTaskWithIdentifier:(NSString *)identifier error:(NSError **)error {
    if (![identifier isKindOfClass:NSString.class] || identifier.length == 0)
        return WXTaskFail(error, 30, @"Task identifier is empty or invalid.");
    @synchronized ([WXTaskStore class]) {
        NSArray<WXTaskPlan *> *loaded = [self loadTasks:error];
        if (!loaded) return NO;
        NSMutableArray *tasks = [loaded mutableCopy];
        NSIndexSet *indexes = [tasks indexesOfObjectsPassingTest:^BOOL(WXTaskPlan *obj, NSUInteger idx, BOOL *stop) { return [obj.identifier isEqualToString:identifier]; }];
        if (!indexes.count) return WXTaskFail(error, 31, @"Task identifier was not found; no task was deleted.");
        [tasks removeObjectsAtIndexes:indexes];
        return [self writeTasks:tasks error:error];
    }
}
- (BOOL)setState:(WXTaskState)state forTask:(NSString *)identifier error:(NSError **)error {
    if (state < WXTaskStateDraft || state > WXTaskStateCancelled)
        return WXTaskFail(error, 32, @"Task state value is invalid.");
    if (![identifier isKindOfClass:NSString.class] || identifier.length == 0)
        return WXTaskFail(error, 33, @"Task identifier is empty or invalid.");
    @synchronized ([WXTaskStore class]) {
        NSArray<WXTaskPlan *> *loaded = [self loadTasks:error];
        if (!loaded) return NO;
        NSMutableArray *tasks = [loaded mutableCopy];
        WXTaskPlan *target = nil;
        for (WXTaskPlan *task in tasks) if ([task.identifier isEqualToString:identifier]) { target = task; break; }
        if (!target) return WXTaskFail(error, 28, @"Task identifier was not found.");
        BOOL allowed = NO;
        switch (target.state) {
            case WXTaskStateDraft: allowed = (state == WXTaskStateScheduled || state == WXTaskStateCancelled); break;
            case WXTaskStateScheduled: allowed = (state == WXTaskStatePaused || state == WXTaskStateCancelled); break;
            case WXTaskStatePaused: allowed = (state == WXTaskStateScheduled || state == WXTaskStateCancelled); break;
            // Re-scheduling requires materializing and persisting a fresh fire date.
            // This state-only API cannot safely do that, so it is intentionally disallowed.
            case WXTaskStateReadyForReview: allowed = (state == WXTaskStateRunning || state == WXTaskStateCancelled); break;
            case WXTaskStateRunning: allowed = (state == WXTaskStateFailed); break;
            case WXTaskStateFailed: allowed = (state == WXTaskStateCancelled); break;
            default: allowed = NO; break;
        }
        if (!allowed) {
            if (error) *error = [NSError errorWithDomain:@"WXTaskStore" code:3 userInfo:@{NSLocalizedDescriptionKey:@"Illegal task state transition"}];
            return NO;
        }
        if (state == WXTaskStateScheduled) {
            if (target.userNames.count == 0 || target.userNames.count > 500) {
                if (error) *error = [NSError errorWithDomain:@"WXTaskStore" code:6 userInfo:@{NSLocalizedDescriptionKey:@"Cannot schedule: 1–500 recipients are required."}];
                return NO;
            }
            NSDate *now = NSDate.date;
            if (!target.plannedFireDate || !target.baseFireDate) {
                if (error) *error = [NSError errorWithDomain:@"WXTaskStore" code:42 userInfo:@{NSLocalizedDescriptionKey:@"Cannot schedule: the task has no materialized execution date."}];
                return NO;
            }
            // Resuming an overdue paused recurring task advances to the next
            // valid occurrence using its already-persisted offset. It never
            // redraws randomness or revives an execution in the past.
            if ([target.plannedFireDate compare:now] != NSOrderedDescending) {
                if (target.repeatMode == WXScheduleRepeatOnce) {
                    if (error) *error = [NSError errorWithDomain:@"WXTaskStore" code:43 userInfo:@{NSLocalizedDescriptionKey:@"This one-time task has expired and cannot be resumed."}];
                    return NO;
                }
                NSCalendar *calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
                NSDate *nextBase = [WXScheduleEngine nextBaseDateAfter:now mode:target.repeatMode hour:target.hour
                                                               minute:target.minute weekdays:target.weekdays
                                                           dayOfMonth:target.dayOfMonth onceDate:target.onceDate calendar:calendar];
                NSDate *nextPlanned = nextBase ? [WXScheduleEngine dateByApplyingOffset:target.appliedOffsetSeconds
                    direction:target.offsetDirection toBaseDate:nextBase] : nil;
                if (!nextBase || !nextPlanned || [nextPlanned compare:now] != NSOrderedDescending) {
                    if (error) *error = [NSError errorWithDomain:@"WXTaskStore" code:44 userInfo:@{NSLocalizedDescriptionKey:@"No valid future occurrence is available for this paused task."}];
                    return NO;
                }
                target.baseFireDate = nextBase;
                target.plannedFireDate = nextPlanned;
            }
        }
        if (target.revision >= (NSUInteger)NSIntegerMax)
            return WXTaskFail(error, 38, @"Task revision limit reached; the task state was not changed.");
        if (target.state == WXTaskStateReadyForReview || target.state == WXTaskStateRunning) {
            NSMutableArray<WXTaskOccurrence *> *history = [NSMutableArray arrayWithCapacity:target.occurrences.count];
            WXTaskOccurrence *active = nil;
            for (WXTaskOccurrence *occurrence in target.occurrences) {
                WXTaskOccurrence *copy = [occurrence copy];
                if (!copy.finishedDate && (!active || [copy.reviewedDate compare:active.reviewedDate] == NSOrderedDescending)) active = copy;
                [history addObject:copy];
            }
            if (!active && target.state == WXTaskStateReadyForReview && state == WXTaskStateRunning && target.plannedFireDate) {
                // Backward-compatible migration for tasks that entered review before
                // occurrence history existed. reviewedDate records first migration/use.
                active = [WXTaskOccurrence new];
                active.scheduledDate = target.plannedFireDate;
                active.reviewedDate = NSDate.date;
                [history addObject:active];
            }
            if (!active && state != WXTaskStateCancelled)
                return WXTaskFail(error, 52, @"No open occurrence record exists for this task transition.");
            if (state == WXTaskStateRunning) {
                active.startedDate = NSDate.date;
                active.state = WXTaskStateRunning;
            } else if (state == WXTaskStateSucceeded || state == WXTaskStateFailed) {
                if (target.state != WXTaskStateRunning || !active.startedDate)
                    return WXTaskFail(error, 53, @"An occurrence must enter the running state before it can be finalized.");
                active.finishedDate = NSDate.date;
                active.state = state;
                target.lastRunDate = active.finishedDate;
                target.lastError = (state == WXTaskStateFailed ? (target.lastError ?: @"Occurrence marked failed.") : nil);
            } else if (state == WXTaskStateCancelled && target.state == WXTaskStateReadyForReview && active) {
                active.finishedDate = NSDate.date;
                active.state = WXTaskStateCancelled;
            }
            target.occurrences = [history copy];
        }
        target.state = state; target.enabled = (state == WXTaskStateScheduled); target.revision += 1;
        if (!WXTaskIsValid(target, error)) return NO;
        return [self writeTasks:tasks error:error];
    }
}
- (BOOL)completeOccurrenceForTask:(NSString *)identifier atDate:(NSDate *)date
                         calendar:(NSCalendar *)calendar error:(NSError **)error {
    if (![identifier isKindOfClass:NSString.class] || identifier.length == 0 ||
        ![date isKindOfClass:NSDate.class] || ![calendar isKindOfClass:NSCalendar.class])
        return WXTaskFail(error, 54, @"A valid task identifier, completion date and calendar are required.");
    @synchronized ([WXTaskStore class]) {
        NSArray<WXTaskPlan *> *loaded = [self loadTasks:error];
        if (!loaded) return NO;
        NSMutableArray<WXTaskPlan *> *tasks = [loaded mutableCopy];
        WXTaskPlan *target = nil;
        for (WXTaskPlan *task in tasks) {
            if ([task.identifier isEqualToString:identifier]) { target = task; break; }
        }
        if (!target) return WXTaskFail(error, 28, @"Task identifier was not found.");
        if (target.state != WXTaskStateRunning)
            return WXTaskFail(error, 55, @"Only a locally running task can be completed.");
        if (target.revision >= (NSUInteger)NSIntegerMax)
            return WXTaskFail(error, 38, @"Task revision limit reached; the task was not changed.");

        NSMutableArray<WXTaskOccurrence *> *history = [NSMutableArray arrayWithCapacity:target.occurrences.count];
        WXTaskOccurrence *active = nil;
        for (WXTaskOccurrence *item in target.occurrences) {
            WXTaskOccurrence *copy = [item copy];
            [history addObject:copy];
            if (!copy.finishedDate && (!active || [copy.reviewedDate compare:active.reviewedDate] == NSOrderedDescending))
                active = copy;
        }
        if (!active || active.state != WXTaskStateRunning || !active.startedDate)
            return WXTaskFail(error, 56, @"No running occurrence with a start timestamp exists; task state was preserved.");
        for (WXTaskSendRecord *record in active.sendRecords) {
            if (record.state != WXTaskSendRecordStateSucceeded)
                return WXTaskFail(error, 83, @"Occurrence cannot be completed until every recipient/message record is confirmed successful.");
        }
        if ([date compare:active.startedDate] == NSOrderedAscending)
            return WXTaskFail(error, 57, @"Completion date cannot precede the occurrence start date.");

        // Compute the next recurrence before mutating the stored task. Keep the
        // already-persisted offset; never draw a new random value on completion.
        NSDate *nextBase = nil;
        NSDate *nextPlanned = nil;
        if (target.repeatMode != WXScheduleRepeatOnce) {
            nextBase = [WXScheduleEngine nextBaseDateAfter:date mode:target.repeatMode hour:target.hour
                minute:target.minute weekdays:target.weekdays dayOfMonth:target.dayOfMonth
                onceDate:target.onceDate calendar:calendar];
            for (NSUInteger attempt = 0; nextBase && attempt < 370; attempt++) {
                nextPlanned = [WXScheduleEngine dateByApplyingOffset:target.appliedOffsetSeconds
                    direction:target.offsetDirection toBaseDate:nextBase];
                if (nextPlanned && [nextPlanned compare:date] == NSOrderedDescending) break;
                nextBase = [WXScheduleEngine nextBaseDateAfter:nextBase mode:target.repeatMode hour:target.hour
                    minute:target.minute weekdays:target.weekdays dayOfMonth:target.dayOfMonth
                    onceDate:target.onceDate calendar:calendar];
                nextPlanned = nil;
            }
            if (!nextBase || !nextPlanned || [nextPlanned compare:date] != NSOrderedDescending)
                return WXTaskFail(error, 58, @"No valid future recurrence could be materialized; the running task was left unchanged.");
        }

        active.finishedDate = date;
        active.state = WXTaskStateSucceeded;
        target.lastRunDate = date;
        target.lastError = nil;
        if (target.repeatMode == WXScheduleRepeatOnce) {
            target.state = WXTaskStateSucceeded;
            target.enabled = NO;
        } else {
            target.baseFireDate = nextBase;
            target.plannedFireDate = nextPlanned;
            target.state = WXTaskStateScheduled;
            target.enabled = YES;
        }
        target.occurrences = [history copy];
        target.revision += 1;
        if (!WXTaskIsValid(target, error)) return NO;
        return [self writeTasks:tasks error:error];
    }
}

- (BOOL)setSendRecordState:(WXTaskSendRecordState)state
                   forTask:(NSString *)taskIdentifier
     occurrenceIdentifier:(NSString *)occurrenceIdentifier
              recordIdentifier:(NSString *)recordIdentifier
                      atDate:(NSDate *)date
                 errorMessage:(NSString *)errorMessage
                       error:(NSError **)error {
    if (state < WXTaskSendRecordStatePending || state > WXTaskSendRecordStateUncertain ||
        ![taskIdentifier isKindOfClass:NSString.class] || taskIdentifier.length == 0 ||
        ![occurrenceIdentifier isKindOfClass:NSString.class] || occurrenceIdentifier.length == 0 ||
        ![recordIdentifier isKindOfClass:NSString.class] || recordIdentifier.length == 0 ||
        ![date isKindOfClass:NSDate.class] ||
        (errorMessage && (![errorMessage isKindOfClass:NSString.class] || errorMessage.length > 2000)))
        return WXTaskFail(error, 76, @"A valid task, occurrence, send record, state and timestamp are required.");
    @synchronized ([WXTaskStore class]) {
        NSArray<WXTaskPlan *> *loaded = [self loadTasks:error];
        if (!loaded) return NO;
        NSMutableArray<WXTaskPlan *> *tasks = [loaded mutableCopy];
        WXTaskPlan *target = nil;
        for (WXTaskPlan *task in tasks) if ([task.identifier isEqualToString:taskIdentifier]) { target = task; break; }
        if (!target) return WXTaskFail(error, 28, @"Task identifier was not found.");
        if (target.state != WXTaskStateRunning)
            return WXTaskFail(error, 77, @"Send records can only change while the task occurrence is running.");
        if (target.revision >= (NSUInteger)NSIntegerMax)
            return WXTaskFail(error, 38, @"Task revision limit reached; the send record was not changed.");

        WXTaskOccurrence *active = nil;
        for (WXTaskOccurrence *occurrence in target.occurrences) {
            if ([occurrence.identifier isEqualToString:occurrenceIdentifier]) { active = occurrence; break; }
        }
        if (!active || active.finishedDate || active.state != WXTaskStateRunning)
            return WXTaskFail(error, 78, @"The requested occurrence is not open and running.");
        WXTaskSendRecord *record = nil;
        for (WXTaskSendRecord *candidate in active.sendRecords) {
            if ([candidate.identifier isEqualToString:recordIdentifier]) { record = candidate; break; }
        }
        if (!record) return WXTaskFail(error, 79, @"The requested send record was not found.");

        BOOL allowed = NO;
        switch (record.state) {
            case WXTaskSendRecordStatePending:
            case WXTaskSendRecordStateFailed:
                allowed = (state == WXTaskSendRecordStateSending);
                break;
            case WXTaskSendRecordStateSending:
                allowed = (state == WXTaskSendRecordStateSucceeded ||
                           state == WXTaskSendRecordStateFailed ||
                           state == WXTaskSendRecordStateUncertain);
                break;
            case WXTaskSendRecordStateUncertain:
                // Only a reconciliation result may resolve an uncertain delivery.
                allowed = (state == WXTaskSendRecordStateSucceeded ||
                           state == WXTaskSendRecordStateFailed);
                break;
            case WXTaskSendRecordStateSucceeded:
            default:
                allowed = NO;
                break;
        }
        if (!allowed)
            return WXTaskFail(error, 80, @"Illegal send-record transition; successful records are immutable and uncertain sends cannot be retried directly.");

        if (state == WXTaskSendRecordStateSending) {
            if (record.attemptCount >= 100000)
                return WXTaskFail(error, 81, @"Send attempt limit reached; record was not changed.");
            record.attemptCount += 1;
            record.lastAttemptDate = date;
            record.lastError = nil;
        } else if (state == WXTaskSendRecordStateFailed || state == WXTaskSendRecordStateUncertain) {
            if (errorMessage.length == 0)
                return WXTaskFail(error, 82, @"A failure or uncertain result requires an explanatory audit message.");
            record.lastError = errorMessage;
        } else if (state == WXTaskSendRecordStateSucceeded) {
            record.lastError = nil;
        }
        record.state = state;
        target.revision += 1;
        if (!WXTaskIsValid(target, error)) return NO;
        return [self writeTasks:tasks error:error];
    }
}

- (NSArray<WXTaskPlan *> *)markDueTasksForReviewAtDate:(NSDate *)date error:(NSError **)error {
    if (![date isKindOfClass:NSDate.class]) {
        WXTaskFail(error, 34, @"A valid reference date is required to evaluate due tasks.");
        return nil;
    }
    @synchronized ([WXTaskStore class]) {
        NSArray<WXTaskPlan *> *loaded = [self loadTasks:error];
        if (!loaded) return @[];
        NSMutableArray *tasks = [loaded mutableCopy];
        NSMutableArray *due = [NSMutableArray array];
        BOOL changed = NO;
        for (WXTaskPlan *task in tasks) {
            if (task.state == WXTaskStateScheduled && task.enabled && task.plannedFireDate && [task.plannedFireDate compare:date] != NSOrderedDescending) {
                if (task.revision >= (NSUInteger)NSIntegerMax) {
                    WXTaskFail(error, 39, @"A due task reached the revision limit; no due-task transitions were saved.");
                    return @[];
                }
                BOOL alreadyRecorded = NO;
                for (WXTaskOccurrence *existing in task.occurrences) {
                    if (fabs([existing.scheduledDate timeIntervalSinceDate:task.plannedFireDate]) < 0.5) {
                        alreadyRecorded = YES; break;
                    }
                }
                if (alreadyRecorded) {
                    WXTaskFail(error, 51, @"A scheduled occurrence is already present in history while the task remains scheduled; no archive changes were made.");
                    return @[];
                }
                WXTaskOccurrence *occurrence = [WXTaskOccurrence new];
                occurrence.scheduledDate = task.plannedFireDate;
                occurrence.reviewedDate = date;
                occurrence.state = WXTaskStateReadyForReview;
                if (task.messageItems.count > 0 &&
                    task.userNames.count > 10000 / task.messageItems.count) {
                    WXTaskFail(error, 75, @"This occurrence would exceed 10,000 recipient/message audit records; no tasks were changed.");
                    return @[];
                }
                NSMutableArray<WXTaskSendRecord *> *sendRecords = [NSMutableArray array];
                // Persist the exact ordered content and recipient for this occurrence.
                // Each record is independent so a confirmed success is never resent
                // merely because a later recipient/item failed.
                for (NSString *recipient in task.userNames) {
                    for (WXTaskMessageItem *message in task.messageItems) {
                        WXTaskSendRecord *record = [WXTaskSendRecord new];
                        record.messageItemIdentifier = message.identifier;
                        record.recipientName = recipient;
                        record.itemType = message.type;
                        record.text = message.text ?: @"";
                        record.attachmentName = message.attachmentName;
                        record.displayName = message.displayName;
                        [sendRecords addObject:record];
                    }
                }
                occurrence.sendRecords = [sendRecords copy];
                NSMutableArray *history = [task.occurrences mutableCopy] ?: [NSMutableArray array];
                while (history.count >= 10000) {
                    NSUInteger removable = [history indexOfObjectPassingTest:^BOOL(WXTaskOccurrence *item, NSUInteger idx, BOOL *stop) {
                        (void)idx; (void)stop; return item.finishedDate != nil;
                    }];
                    if (removable == NSNotFound) {
                        WXTaskFail(error, 59, @"Occurrence history reached its safety limit and contains no finished record safe to prune.");
                        return @[];
                    }
                    [history removeObjectAtIndex:removable];
                }
                [history addObject:occurrence];
                task.occurrences = [history copy];
                task.state = WXTaskStateReadyForReview; task.enabled = NO; task.revision += 1;
                [due addObject:task]; changed = YES;
            }
        }
        if (changed) {
            for (WXTaskPlan *task in due) if (!WXTaskIsValid(task, error)) return @[];
            if (![self writeTasks:tasks error:error]) return @[];
        }
        return [[NSArray alloc] initWithArray:due copyItems:YES];
    }
}
@end
