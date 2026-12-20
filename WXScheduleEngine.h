#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, WXScheduleRepeatMode) {
    WXScheduleRepeatOnce = 0,
    WXScheduleRepeatDaily = 1,
    WXScheduleRepeatWeekly = 2,
    WXScheduleRepeatMonthly = 3,
};

typedef NS_ENUM(NSInteger, WXScheduleOffsetDirection) {
    WXScheduleOffsetNone = 0,
    WXScheduleOffsetEarlier = 1,
    WXScheduleOffsetLater = 2,
};

/// Pure calendar logic. It does not dispatch work or send messages.
@interface WXScheduleEngine : NSObject
/// weekday values follow NSCalendar: 1=Sunday ... 7=Saturday.
+ (nullable NSDate *)nextBaseDateAfter:(NSDate *)after
                              mode:(WXScheduleRepeatMode)mode
                        hour:(NSInteger)hour
                      minute:(NSInteger)minute
                  weekdays:(NSArray<NSNumber *> *)weekdays
                  dayOfMonth:(NSInteger)dayOfMonth
                    onceDate:(nullable NSDate *)onceDate
                    calendar:(NSCalendar *)calendar;
/// Applies an already-selected offset. Call once when materializing a run and persist the result.
+ (nullable NSDate *)dateByApplyingOffset:(NSInteger)offsetSeconds
                                 direction:(WXScheduleOffsetDirection)direction
                                  toBaseDate:(NSDate *)baseDate;
/// Chooses an inclusive random offset. Persist both the returned offset and final date; do not call
/// again when restoring an existing task after process restart.
+ (NSInteger)randomOffsetBetween:(NSInteger)minimum maximum:(NSInteger)maximum;
@end

NS_ASSUME_NONNULL_END
