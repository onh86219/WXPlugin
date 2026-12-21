#import <Foundation/Foundation.h>
#import "WXScheduleEngine.h"

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, WXTaskState) {
    WXTaskStateDraft = 0,
    WXTaskStateScheduled = 1,
    WXTaskStatePaused = 2,
    WXTaskStateReadyForReview = 3,
    WXTaskStateRunning = 4,
    WXTaskStateSucceeded = 5,
    WXTaskStateFailed = 6,
    WXTaskStateCancelled = 7,
};

typedef NS_ENUM(NSInteger, WXTaskMessageItemType) {
    WXTaskMessageItemTypeText = 0,
    WXTaskMessageItemTypeImage = 1,
    WXTaskMessageItemTypeFile = 2,
};

/// One ordered content item in a mixed-message task. Attachments are copied
/// into the plugin-owned TaskAttachments directory; archives store only names.
@interface WXTaskMessageItem : NSObject <NSSecureCoding, NSCopying>
@property(nonatomic, copy) NSString *identifier;
@property(nonatomic) WXTaskMessageItemType type;
@property(nonatomic, copy) NSString *text;
@property(nonatomic, copy, nullable) NSString *attachmentName;
@property(nonatomic, copy, nullable) NSString *displayName;
@end

typedef NS_ENUM(NSInteger, WXTaskSendRecordState) {
    WXTaskSendRecordStatePending = 0,
    WXTaskSendRecordStateSending = 1,
    WXTaskSendRecordStateSucceeded = 2,
    WXTaskSendRecordStateFailed = 3,
    /// A process stopped while a send was in flight; delivery must be verified before retry.
    WXTaskSendRecordStateUncertain = 4,
};

/// Durable per-recipient, per-item execution snapshot for one occurrence.
/// "Sending" is deliberately distinct from "Succeeded"; it is not proof of delivery.
@interface WXTaskSendRecord : NSObject <NSSecureCoding, NSCopying>
@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, copy) NSString *messageItemIdentifier;
@property(nonatomic, copy) NSString *recipientName;
@property(nonatomic) WXTaskMessageItemType itemType;
@property(nonatomic, copy) NSString *text;
@property(nonatomic, copy, nullable) NSString *attachmentName;
@property(nonatomic, copy, nullable) NSString *displayName;
@property(nonatomic) WXTaskSendRecordState state;
@property(nonatomic) NSUInteger attemptCount;
@property(nonatomic, copy, nullable) NSDate *lastAttemptDate;
@property(nonatomic, copy, nullable) NSString *lastError;
@end

/// Immutable identity and lifecycle timestamps for one due schedule occurrence.
/// This is local audit metadata only; it does not imply a message was sent.
@interface WXTaskOccurrence : NSObject <NSSecureCoding, NSCopying>
@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, copy, nullable) NSDate *scheduledDate;
@property(nonatomic, copy, nullable) NSDate *reviewedDate;
@property(nonatomic, copy, nullable) NSDate *startedDate;
@property(nonatomic, copy, nullable) NSDate *finishedDate;
@property(nonatomic) WXTaskState state;
@property(nonatomic, copy) NSArray<WXTaskSendRecord *> *sendRecords;
@end

@interface WXTaskPlan : NSObject <NSSecureCoding, NSCopying>
@property(nonatomic, copy) NSString *identifier;
@property(nonatomic, copy) NSString *taskName;
@property(nonatomic, copy) NSArray<NSString *> *userNames;
@property(nonatomic, copy, nullable) NSDate *plannedFireDate;
@property(nonatomic, copy, nullable) NSDate *baseFireDate;
@property(nonatomic) NSInteger appliedOffsetSeconds;
@property(nonatomic) WXScheduleRepeatMode repeatMode;
@property(nonatomic) WXScheduleOffsetDirection offsetDirection;
@property(nonatomic, copy) NSArray<NSNumber *> *weekdays;
@property(nonatomic) NSInteger hour;
@property(nonatomic) NSInteger minute;
@property(nonatomic) NSInteger dayOfMonth;
@property(nonatomic, copy, nullable) NSDate *onceDate;
@property(nonatomic) BOOL enabled;
@property(nonatomic) WXTaskState state;
@property(nonatomic, copy, nullable) NSDate *lastRunDate;
@property(nonatomic, copy, nullable) NSString *lastError;
@property(nonatomic, copy) NSArray<WXTaskOccurrence *> *occurrences;
/// Ordered text/image/file content. Missing in older archives means an empty list.
@property(nonatomic, copy) NSArray<WXTaskMessageItem *> *messageItems;
@property(nonatomic) NSUInteger revision;
/// Materializes and stores a single next execution time. Do not call on restore.
- (BOOL)materializeNextRunAfter:(NSDate *)date calendar:(NSCalendar *)calendar
                 minimumOffset:(NSInteger)minimum maximumOffset:(NSInteger)maximum;
@end

/// Atomic local task persistence. It only advances tasks to reviewable states;
/// it deliberately does not send messages or perform contact mutations.
@interface WXTaskStore : NSObject
+ (instancetype)sharedStore;
@property(nonatomic, copy, readonly) NSString *storagePath;
- (instancetype)initWithStoragePath:(NSString *)storagePath;
/// Copies an imported picker URL into plugin-owned storage and returns its safe relative filename.
- (nullable NSString *)importAttachmentAtURL:(NSURL *)url displayName:(NSString *)displayName error:(NSError **)error;
/// Resolves a previously imported attachment name inside the plugin-owned directory.
- (nullable NSURL *)URLForAttachmentNamed:(NSString *)filename;
- (NSArray<WXTaskPlan *> *)loadTasks:(NSError **)error;
- (BOOL)saveTask:(WXTaskPlan *)task error:(NSError **)error;
- (BOOL)deleteTaskWithIdentifier:(NSString *)identifier error:(NSError **)error;
- (BOOL)setState:(WXTaskState)state forTask:(NSString *)identifier error:(NSError **)error;
/// On store startup, converts persisted Sending records to Uncertain in one atomic write.
/// It never retries or claims delivery; callers must reconcile uncertain records manually.
- (BOOL)recoverInterruptedSendsAtDate:(NSDate *)date error:(NSError **)error;
/// Atomically records one per-recipient/item send transition. Entering Sending is
/// persisted before the caller invokes WeChat; interrupted sends must be reconciled.
- (BOOL)setSendRecordState:(WXTaskSendRecordState)state
                   forTask:(NSString *)taskIdentifier
     occurrenceIdentifier:(NSString *)occurrenceIdentifier
              recordIdentifier:(NSString *)recordIdentifier
                      atDate:(NSDate *)date
                 errorMessage:(nullable NSString *)errorMessage
                       error:(NSError **)error;
/// Moves due scheduled tasks to ReadyForReview; never executes them.
- (NSArray<WXTaskPlan *> *)markDueTasksForReviewAtDate:(NSDate *)date error:(NSError **)error;
/// Finalizes a locally reviewed occurrence and atomically schedules the next recurring date.
/// This is local bookkeeping only; it never sends a message.
- (BOOL)completeOccurrenceForTask:(NSString *)identifier atDate:(NSDate *)date
                         calendar:(NSCalendar *)calendar error:(NSError **)error;
@end
NS_ASSUME_NONNULL_END
