#import "WXScheduleEngine.h"

@implementation WXScheduleEngine

+ (NSDate *)dateForYear:(NSInteger)year month:(NSInteger)month day:(NSInteger)day
                   hour:(NSInteger)hour minute:(NSInteger)minute calendar:(NSCalendar *)calendar {
    if (!calendar || year < 1 || month < 1 || month > 12 || day < 1 ||
        hour < 0 || hour > 23 || minute < 0 || minute > 59) return nil;
    NSDateComponents *c = [NSDateComponents new];
    c.year = year; c.month = month; c.day = day; c.hour = hour; c.minute = minute; c.second = 0;
    NSDate *candidate = [calendar dateFromComponents:c];
    if (!candidate) return nil;
    // dateFromComponents may normalize a nonexistent local time (for example,
    // a DST spring-forward gap). Reject it rather than silently scheduling a
    // different wall-clock time.
    NSDateComponents *roundTrip = [calendar components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay|NSCalendarUnitHour|NSCalendarUnitMinute) fromDate:candidate];
    if (roundTrip.year != year || roundTrip.month != month || roundTrip.day != day ||
        roundTrip.hour != hour || roundTrip.minute != minute) return nil;
    return candidate;
}

+ (NSDate *)nextBaseDateAfter:(NSDate *)after
                         mode:(WXScheduleRepeatMode)mode
                         hour:(NSInteger)hour
                       minute:(NSInteger)minute
                     weekdays:(NSArray<NSNumber *> *)weekdays
                   dayOfMonth:(NSInteger)dayOfMonth
                     onceDate:(NSDate *)onceDate
                     calendar:(NSCalendar *)calendar {
    if (!after || !calendar || hour < 0 || hour > 23 || minute < 0 || minute > 59 ||
        mode < WXScheduleRepeatOnce || mode > WXScheduleRepeatMonthly) return nil;
    NSDateComponents *now = [calendar components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:after];
    if (!now.year || !now.month || !now.day) return nil;

    if (mode == WXScheduleRepeatOnce) {
        if (!onceDate) return nil;
        NSDateComponents *target = [calendar components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:onceDate];
        NSDate *candidate = [self dateForYear:target.year month:target.month day:target.day hour:hour minute:minute calendar:calendar];
        if ([candidate compare:after] == NSOrderedDescending) return candidate;
        return nil;
    }

    if (mode == WXScheduleRepeatDaily) {
        for (NSInteger i = 0; i < 370; i++) {
            NSDate *day = [calendar dateByAddingUnit:NSCalendarUnitDay value:i toDate:after options:0];
            NSDateComponents *d = [calendar components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay) fromDate:day];
            NSDate *candidate = [self dateForYear:d.year month:d.month day:d.day hour:hour minute:minute calendar:calendar];
            if ([candidate compare:after] == NSOrderedDescending) return candidate;
        }
        return nil;
    }

    if (mode == WXScheduleRepeatWeekly) {
        NSMutableSet<NSNumber *> *validDays = [NSMutableSet set];
        for (id value in weekdays) {
            if (![value isKindOfClass:NSNumber.class]) continue;
            NSInteger weekday = [value integerValue];
            if (weekday >= 1 && weekday <= 7) [validDays addObject:@(weekday)];
        }
        if (!validDays.count) return nil;
        for (NSInteger i = 0; i < 370; i++) {
            NSDate *day = [calendar dateByAddingUnit:NSCalendarUnitDay value:i toDate:after options:0];
            NSDateComponents *d = [calendar components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay|NSCalendarUnitWeekday) fromDate:day];
            if (![validDays containsObject:@(d.weekday)]) continue;
            NSDate *candidate = [self dateForYear:d.year month:d.month day:d.day hour:hour minute:minute calendar:calendar];
            if ([candidate compare:after] == NSOrderedDescending) return candidate;
        }
        return nil;
    }

    if (mode == WXScheduleRepeatMonthly) {
        if (dayOfMonth < 1 || dayOfMonth > 31) return nil;
        // Anchor month iteration to day 1. Adding a month to Jan 31 can
        // normalize to Feb 28 and then drift to Mar 28; a stable anchor keeps
        // the requested day-of-month semantics (clamped independently per month).
        NSDateComponents *monthAnchorComponents = [NSDateComponents new];
        monthAnchorComponents.year = now.year;
        monthAnchorComponents.month = now.month;
        monthAnchorComponents.day = 1;
        monthAnchorComponents.hour = 12;
        NSDate *monthAnchor = [calendar dateFromComponents:monthAnchorComponents];
        if (!monthAnchor) return nil;
        for (NSInteger i = 0; i < 24; i++) {
            NSDateComponents *monthDelta = [NSDateComponents new]; monthDelta.month = i;
            NSDate *monthDate = [calendar dateByAddingComponents:monthDelta toDate:monthAnchor options:0];
            if (!monthDate) continue;
            NSDateComponents *m = [calendar components:(NSCalendarUnitYear|NSCalendarUnitMonth) fromDate:monthDate];
            NSRange range = [calendar rangeOfUnit:NSCalendarUnitDay inUnit:NSCalendarUnitMonth forDate:monthDate];
            if (range.length == 0) continue;
            NSInteger lastDay = (NSInteger)NSMaxRange(range) - 1;
            NSInteger clampedDay = MIN(dayOfMonth, lastDay);
            NSDate *candidate = [self dateForYear:m.year month:m.month day:clampedDay hour:hour minute:minute calendar:calendar];
            if (candidate && [candidate compare:after] == NSOrderedDescending) return candidate;
        }
    }
    return nil;
}

+ (NSDate *)dateByApplyingOffset:(NSInteger)offsetSeconds
                       direction:(WXScheduleOffsetDirection)direction
                      toBaseDate:(NSDate *)baseDate {
    if (!baseDate || offsetSeconds < 0) return nil;
    if (direction < WXScheduleOffsetNone || direction > WXScheduleOffsetLater) return nil;
    NSInteger signedOffset = direction == WXScheduleOffsetEarlier ? -offsetSeconds :
                             direction == WXScheduleOffsetLater ? offsetSeconds : 0;
    return [baseDate dateByAddingTimeInterval:(NSTimeInterval)signedOffset];
}

+ (NSInteger)randomOffsetBetween:(NSInteger)minimum maximum:(NSInteger)maximum {
    if (minimum < 0 || maximum < minimum || maximum > 3600) return -1;
    uint32_t span = (uint32_t)(maximum - minimum);
    if (span == UINT32_MAX) return minimum + arc4random();
    return minimum + (NSInteger)arc4random_uniform(span + 1);
}
@end
