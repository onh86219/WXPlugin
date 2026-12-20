#import "WXTaskComposerViewController.h"
#import "WXBatchPlan.h"
#import <math.h>

@interface WXTaskComposerViewController ()
@property(nonatomic,strong) WXTaskStore *store;
@property(nonatomic,copy) NSArray<NSString *> *userNames;
@property(nonatomic,strong) UIDatePicker *datePicker;
@property(nonatomic,strong) UISegmentedControl *repeatControl;
@property(nonatomic,strong) UISegmentedControl *directionControl;
@property(nonatomic,strong) UISlider *minimumOffsetSlider;
@property(nonatomic,strong) UISlider *maximumOffsetSlider;
@property(nonatomic,strong) UILabel *offsetLabel;
@property(nonatomic,strong) UIStackView *weekdayStack;
@property(nonatomic,strong) NSMutableIndexSet *selectedWeekdays;
@end
@implementation WXTaskComposerViewController
- (instancetype)initWithTaskStore:(WXTaskStore *)store userNames:(NSArray<NSString *> *)userNames {
    if (!store) return nil;
    if ((self=[super init])) { _store=store; _userNames=[userNames copy] ?: @[]; self.title=@"新建定时任务"; }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.view.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(close)];
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"保存任务" style:UIBarButtonItemStyleDone target:self action:@selector(save)];
    UIScrollView *scroll=[UIScrollView new]; scroll.translatesAutoresizingMaskIntoConstraints=NO; [self.view addSubview:scroll];
    UIStackView *stack=[[UIStackView alloc] init]; stack.axis=UILayoutConstraintAxisVertical; stack.spacing=14; stack.translatesAutoresizingMaskIntoConstraints=NO; [scroll addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[[scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],[scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],[scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],[scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],[stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:18],[stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-18],[stack.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor constant:18],[stack.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor constant:-18]]];
    UILabel *recipients=[self label:[NSString stringWithFormat:@"名单：%lu 位唯一联系人（上限500）",(unsigned long)self.userNames.count]]; [stack addArrangedSubview:recipients];
    [stack addArrangedSubview:[self label:@"执行日期与时间"]];
    self.datePicker=[UIDatePicker new]; self.datePicker.datePickerMode=UIDatePickerModeDateAndTime; self.datePicker.minimumDate=NSDate.date; if (@available(iOS 13.4,*)) self.datePicker.preferredDatePickerStyle=UIDatePickerStyleWheels; [stack addArrangedSubview:self.datePicker];
    [stack addArrangedSubview:[self label:@"重复方式"]];
    self.repeatControl=[[UISegmentedControl alloc] initWithItems:@[@"一次",@"每天",@"每周",@"每月"]]; self.repeatControl.selectedSegmentIndex=0;
    [self.repeatControl addTarget:self action:@selector(repeatModeChanged) forControlEvents:UIControlEventValueChanged];
    [stack addArrangedSubview:self.repeatControl];
    [stack addArrangedSubview:[self label:@"每周执行日（可多选）"]];
    self.selectedWeekdays=[NSMutableIndexSet indexSet];
    NSCalendar *weekdayCalendar=[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    NSInteger initialWeekday=[[weekdayCalendar components:NSCalendarUnitWeekday fromDate:self.datePicker.date] weekday];
    if (initialWeekday>=1 && initialWeekday<=7) [self.selectedWeekdays addIndex:(NSUInteger)initialWeekday];
    self.weekdayStack=[[UIStackView alloc] init]; self.weekdayStack.axis=UILayoutConstraintAxisHorizontal;
    self.weekdayStack.distribution=UIStackViewDistributionFillEqually; self.weekdayStack.spacing=5;
    NSArray *weekdayTitles=@[@"日",@"一",@"二",@"三",@"四",@"五",@"六"];
    for (NSInteger day=1; day<=7; day++) {
        UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem]; button.tag=day;
        [button setTitle:weekdayTitles[(NSUInteger)day-1] forState:UIControlStateNormal];
        button.titleLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        button.layer.cornerRadius=8; button.layer.borderWidth=1; button.layer.borderColor=UIColor.separatorColor.CGColor;
        [button addTarget:self action:@selector(toggleWeekday:) forControlEvents:UIControlEventTouchUpInside];
        [self.weekdayStack addArrangedSubview:button];
    }
    [stack addArrangedSubview:self.weekdayStack]; [self refreshWeekdayButtons]; self.weekdayStack.hidden=YES;
    [stack addArrangedSubview:[self label:@"随机偏移方向"]];
    self.directionControl=[[UISegmentedControl alloc] initWithItems:@[@"不偏移",@"提前",@"延后"]]; self.directionControl.selectedSegmentIndex=0; [stack addArrangedSubview:self.directionControl];
    self.minimumOffsetSlider=[UISlider new]; self.minimumOffsetSlider.minimumValue=0; self.minimumOffsetSlider.maximumValue=3600; self.minimumOffsetSlider.value=1; [self.minimumOffsetSlider addTarget:self action:@selector(updateOffsetLabel) forControlEvents:UIControlEventValueChanged]; [stack addArrangedSubview:[self label:@"最小偏移秒数"]]; [stack addArrangedSubview:self.minimumOffsetSlider];
    self.maximumOffsetSlider=[UISlider new]; self.maximumOffsetSlider.minimumValue=0; self.maximumOffsetSlider.maximumValue=3600; self.maximumOffsetSlider.value=60; [self.maximumOffsetSlider addTarget:self action:@selector(updateOffsetLabel) forControlEvents:UIControlEventValueChanged]; [stack addArrangedSubview:[self label:@"最大偏移秒数"]]; [stack addArrangedSubview:self.maximumOffsetSlider];
    self.offsetLabel=[self label:@"偏移范围：1–60 秒（最大3600秒）"]; [stack addArrangedSubview:self.offsetLabel];
    UILabel *note=[self label:@"说明：任务只保存本地计划，到期后进入待人工确认；不会自动发送消息。随机偏移在保存时生成并持久化。"] ; note.numberOfLines=0; note.textColor=UIColor.secondaryLabelColor; [stack addArrangedSubview:note];
}
- (void)repeatModeChanged {
    self.weekdayStack.hidden=(self.repeatControl.selectedSegmentIndex!=WXScheduleRepeatWeekly);
}
- (void)toggleWeekday:(UIButton *)sender {
    NSUInteger day=(NSUInteger)sender.tag;
    if ([self.selectedWeekdays containsIndex:day]) [self.selectedWeekdays removeIndex:day];
    else [self.selectedWeekdays addIndex:day];
    [self refreshWeekdayButtons];
}
- (void)refreshWeekdayButtons {
    for (UIButton *button in self.weekdayStack.arrangedSubviews) {
        BOOL selected=[self.selectedWeekdays containsIndex:(NSUInteger)button.tag];
        button.backgroundColor=selected ? self.view.tintColor : UIColor.secondarySystemGroupedBackgroundColor;
        [button setTitleColor:selected ? UIColor.whiteColor : UIColor.labelColor forState:UIControlStateNormal];
        button.accessibilityLabel=[NSString stringWithFormat:@"星期%@",[button titleForState:UIControlStateNormal]];
        button.accessibilityValue=selected ? @"已选择" : @"未选择";
        button.accessibilityTraits=selected ? (UIAccessibilityTraitButton|UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
    }
}
- (UILabel *)label:(NSString *)text { UILabel *l=[UILabel new]; l.text=text; l.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody]; l.numberOfLines=0; return l; }
- (void)updateOffsetLabel {
    if (self.minimumOffsetSlider.value>self.maximumOffsetSlider.value) self.maximumOffsetSlider.value=self.minimumOffsetSlider.value;
    self.offsetLabel.text=[NSString stringWithFormat:@"偏移范围：%.0f–%.0f 秒（最大3600秒）",self.minimumOffsetSlider.value,self.maximumOffsetSlider.value];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)save {
    WXBatchPlan *batch=[WXBatchPlan planWithUserNames:self.userNames operation:@"定时任务"]; 
    if (!batch.isValid || batch.userNames.count==0 || batch.userNames.count>500) { [self showError:batch.validationError ?: @"请选择1–500位有效联系人。"]; return; }
    WXTaskPlan *task=[WXTaskPlan new]; task.userNames=batch.userNames; task.repeatMode=(WXScheduleRepeatMode)self.repeatControl.selectedSegmentIndex; task.offsetDirection=(WXScheduleOffsetDirection)self.directionControl.selectedSegmentIndex;
    NSCalendar *cal=[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian]; NSDateComponents *parts=[cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay|NSCalendarUnitHour|NSCalendarUnitMinute|NSCalendarUnitWeekday) fromDate:self.datePicker.date];
    task.hour=parts.hour; task.minute=parts.minute; task.onceDate=self.datePicker.date; task.dayOfMonth=parts.day;
    if (task.repeatMode==WXScheduleRepeatWeekly) {
        NSMutableArray<NSNumber *> *days=[NSMutableArray array];
        [self.selectedWeekdays enumerateIndexesUsingBlock:^(NSUInteger idx, BOOL *stop) { (void)stop; [days addObject:@(idx)]; }];
        if (!days.count) { [self showError:@"每周任务至少选择一个执行日。"]; return; }
        task.weekdays=days.copy;
    } else {
        task.weekdays=@[@(parts.weekday)];
    }
    NSInteger minimum=(NSInteger)llround(self.minimumOffsetSlider.value); NSInteger maximum=(NSInteger)llround(self.maximumOffsetSlider.value);
    if (![task materializeNextRunAfter:NSDate.date calendar:cal minimumOffset:minimum maximumOffset:maximum]) { [self showError:@"无法生成未来执行时间。请把日期调到未来，或调整提前偏移范围后重试。"]; return; }
    task.state=WXTaskStateScheduled; task.enabled=YES; NSError *error=nil;
    if (![self.store saveTask:task error:&error]) { [self showError:error.localizedDescription ?: @"任务保存失败。"]; return; }
    UIAlertController *done=[UIAlertController alertControllerWithTitle:@"任务已保存" message:[NSString stringWithFormat:@"%lu 位联系人\n计划执行：%@\n\n这是本地排期，不代表消息已发送。",(unsigned long)task.userNames.count,task.plannedFireDate] preferredStyle:UIAlertControllerStyleAlert];
    [done addAction:[UIAlertAction actionWithTitle:@"返回任务列表" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){ [self dismissViewControllerAnimated:YES completion:nil]; }]]; [self presentViewController:done animated:YES completion:nil];
}
- (void)showError:(NSString *)message { UIAlertController *a=[UIAlertController alertControllerWithTitle:@"无法保存" message:message preferredStyle:UIAlertControllerStyleAlert]; [a addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]]; [self presentViewController:a animated:YES completion:nil]; }
@end
