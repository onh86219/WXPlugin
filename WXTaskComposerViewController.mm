#import "WXTaskComposerViewController.h"
#import "WXBatchPlan.h"
#import <PhotosUI/PhotosUI.h>
#import <math.h>

@interface WXTaskTextEditorViewController : UIViewController
@property(nonatomic, copy) NSString *initialText;
@property(nonatomic, copy) void (^saveHandler)(NSString *text);
@property(nonatomic, strong) UITextView *textView;
- (instancetype)initWithText:(NSString *)text saveHandler:(void (^)(NSString *text))handler;
@end

@implementation WXTaskTextEditorViewController
- (instancetype)initWithText:(NSString *)text saveHandler:(void (^)(NSString *))handler {
    if ((self = [super init])) { _initialText = [text copy] ?: @""; _saveHandler = [handler copy]; }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    self.title = @"编辑文字内容";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"保存文字" style:UIBarButtonItemStyleDone target:self action:@selector(save)];
    self.textView = [UITextView new];
    self.textView.translatesAutoresizingMaskIntoConstraints = NO;
    self.textView.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    self.textView.text = self.initialText;
    self.textView.backgroundColor = UIColor.secondarySystemBackgroundColor;
    self.textView.layer.cornerRadius = 10;
    [self.view addSubview:self.textView];
    [NSLayoutConstraint activateConstraints:@[
        [self.textView.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:16],
        [self.textView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.textView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.textView.bottomAnchor constraintEqualToAnchor:self.view.keyboardLayoutGuide.topAnchor constant:-12]
    ]];
    [self.textView becomeFirstResponder];
}
- (void)cancel { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)save {
    NSString *value = [self.textView.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (value.length == 0 || value.length > 20000) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"文字内容无效" message:@"请输入1–20000个字符。" preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    if (self.saveHandler) self.saveHandler(value);
    [self dismissViewControllerAnimated:YES completion:nil];
}
@end

@interface WXTaskComposerViewController () <PHPickerViewControllerDelegate, UIDocumentPickerDelegate>
@property(nonatomic,strong) WXTaskStore *store;
- (instancetype)initWithTaskStore:(WXTaskStore *)store editingTask:(WXTaskPlan *)task initialUserNames:(NSArray<NSString *> *)userNames;
@property(nonatomic,copy) NSArray<NSString *> *userNames;
@property(nonatomic,strong,nullable) WXTaskPlan *editingTask;
@property(nonatomic,strong) UITextField *taskNameField;
@property(nonatomic,strong) UIDatePicker *datePicker;
@property(nonatomic,strong) UISegmentedControl *repeatControl;
@property(nonatomic,strong) UISegmentedControl *directionControl;
@property(nonatomic,strong) UISlider *minimumOffsetSlider;
@property(nonatomic,strong) UISlider *maximumOffsetSlider;
@property(nonatomic,strong) UILabel *offsetLabel;
@property(nonatomic,strong) UIStackView *weekdayStack;
@property(nonatomic,strong) NSMutableIndexSet *selectedWeekdays;
@property(nonatomic,strong) NSMutableArray<WXTaskMessageItem *> *messageItems;
@property(nonatomic,strong) UIStackView *messageRowsStack;
@property(nonatomic,strong) UILabel *messageCountLabel;
@end

@implementation WXTaskComposerViewController
- (instancetype)initWithTaskStore:(WXTaskStore *)store userNames:(NSArray<NSString *> *)userNames {
    return [self initWithTaskStore:store editingTask:nil initialUserNames:userNames];
}
- (instancetype)initWithTaskStore:(WXTaskStore *)store editingTask:(WXTaskPlan *)task {
    return [self initWithTaskStore:store editingTask:task initialUserNames:task.userNames ?: @[]];
}
- (instancetype)initWithTaskStore:(WXTaskStore *)store editingTask:(WXTaskPlan *)task initialUserNames:(NSArray<NSString *> *)userNames {
    if (!store) return nil;
    if ((self=[super init])) {
        _store=store;
        _editingTask=[task copy];
        _userNames=[userNames copy] ?: @[];
        _messageItems=[NSMutableArray array];
        if (task) for (WXTaskMessageItem *item in task.messageItems) [_messageItems addObject:[item copy]];
        self.title=task ? @"修改定时任务" : @"新建定时任务";
    }
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor=UIColor.systemGroupedBackgroundColor;
    self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(close)];
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"保存任务" style:UIBarButtonItemStyleDone target:self action:@selector(save)];
    UIScrollView *scroll=[UIScrollView new]; scroll.translatesAutoresizingMaskIntoConstraints=NO; [self.view addSubview:scroll];
    UIStackView *stack=[[UIStackView alloc] init]; stack.axis=UILayoutConstraintAxisVertical; stack.spacing=14; stack.translatesAutoresizingMaskIntoConstraints=NO; [scroll addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:18],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-18],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor constant:18],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor constant:-18]
    ]];
    [stack addArrangedSubview:[self label:@"任务名称（必填，最多60字）"]];
    self.taskNameField=[UITextField new];
    self.taskNameField.borderStyle=UITextBorderStyleRoundedRect;
    self.taskNameField.placeholder=@"例如：周一客户跟进 / 生日祝福";
    self.taskNameField.clearButtonMode=UITextFieldViewModeWhileEditing;
    self.taskNameField.text=self.editingTask.taskName ?: @"";
    self.taskNameField.returnKeyType=UIReturnKeyDone;
    [stack addArrangedSubview:self.taskNameField];
    UILabel *recipients=[self label:[NSString stringWithFormat:@"名单：%lu 位唯一联系人（上限500）",(unsigned long)self.userNames.count]];
    [stack addArrangedSubview:recipients];

    [stack addArrangedSubview:[self label:@"消息内容（按下面顺序逐条排列）"]];
    self.messageCountLabel=[self label:@"尚未添加内容"];
    self.messageCountLabel.textColor=UIColor.secondaryLabelColor;
    [stack addArrangedSubview:self.messageCountLabel];
    UIStackView *addButtons=[UIStackView new];
    addButtons.axis=UILayoutConstraintAxisHorizontal;
    addButtons.distribution=UIStackViewDistributionFillEqually;
    addButtons.spacing=8;
    [addButtons addArrangedSubview:[self actionButton:@"＋ 文字" action:@selector(addText)]];
    [addButtons addArrangedSubview:[self actionButton:@"＋ 图片" action:@selector(addImages)]];
    [addButtons addArrangedSubview:[self actionButton:@"＋ 文件" action:@selector(addFiles)]];
    [stack addArrangedSubview:addButtons];
    self.messageRowsStack=[UIStackView new];
    self.messageRowsStack.axis=UILayoutConstraintAxisVertical;
    self.messageRowsStack.spacing=8;
    [stack addArrangedSubview:self.messageRowsStack];
    [self renderMessageRows];

    [stack addArrangedSubview:[self label:@"执行日期与时间"]];
    self.datePicker=[UIDatePicker new];
    self.datePicker.datePickerMode=UIDatePickerModeDateAndTime;
    self.datePicker.minimumDate=NSDate.date;
    if (@available(iOS 13.4,*)) self.datePicker.preferredDatePickerStyle=UIDatePickerStyleWheels;
    [stack addArrangedSubview:self.datePicker];
    [stack addArrangedSubview:[self label:@"重复方式"]];
    self.repeatControl=[[UISegmentedControl alloc] initWithItems:@[@"一次",@"每天",@"每周",@"每月"]];
    self.repeatControl.selectedSegmentIndex=self.editingTask ? self.editingTask.repeatMode : 0;
    [self.repeatControl addTarget:self action:@selector(repeatModeChanged) forControlEvents:UIControlEventValueChanged];
    [stack addArrangedSubview:self.repeatControl];
    [stack addArrangedSubview:[self label:@"每周执行日（可多选）"]];
    self.selectedWeekdays=[NSMutableIndexSet indexSet];
    NSCalendar *weekdayCalendar=[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    NSInteger initialWeekday=[[weekdayCalendar components:NSCalendarUnitWeekday fromDate:self.datePicker.date] weekday];
    if (self.editingTask && self.editingTask.weekdays.count) {
        for (NSNumber *day in self.editingTask.weekdays) if (day.integerValue>=1 && day.integerValue<=7) [self.selectedWeekdays addIndex:(NSUInteger)day.integerValue];
    } else if (initialWeekday>=1 && initialWeekday<=7) [self.selectedWeekdays addIndex:(NSUInteger)initialWeekday];
    self.weekdayStack=[[UIStackView alloc] init];
    self.weekdayStack.axis=UILayoutConstraintAxisHorizontal;
    self.weekdayStack.distribution=UIStackViewDistributionFillEqually;
    self.weekdayStack.spacing=5;
    NSArray *weekdayTitles=@[@"日",@"一",@"二",@"三",@"四",@"五",@"六"];
    for (NSInteger day=1; day<=7; day++) {
        UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];
        button.tag=day;
        [button setTitle:weekdayTitles[(NSUInteger)day-1] forState:UIControlStateNormal];
        button.titleLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        button.layer.cornerRadius=8;
        button.layer.borderWidth=1;
        button.layer.borderColor=UIColor.separatorColor.CGColor;
        [button addTarget:self action:@selector(toggleWeekday:) forControlEvents:UIControlEventTouchUpInside];
        [self.weekdayStack addArrangedSubview:button];
    }
    [stack addArrangedSubview:self.weekdayStack];
    [self refreshWeekdayButtons];
    self.weekdayStack.hidden=YES;
    [stack addArrangedSubview:[self label:@"随机偏移方向"]];
    self.directionControl=[[UISegmentedControl alloc] initWithItems:@[@"不偏移",@"提前",@"延后"]];
    self.directionControl.selectedSegmentIndex=self.editingTask ? WXScheduleOffsetNone : 0;
    [stack addArrangedSubview:self.directionControl];
    self.minimumOffsetSlider=[UISlider new];
    self.minimumOffsetSlider.minimumValue=0; self.minimumOffsetSlider.maximumValue=3600; self.minimumOffsetSlider.value=0;
    [self.minimumOffsetSlider addTarget:self action:@selector(updateOffsetLabel) forControlEvents:UIControlEventValueChanged];
    [stack addArrangedSubview:[self label:@"最小偏移秒数"]];
    [stack addArrangedSubview:self.minimumOffsetSlider];
    self.maximumOffsetSlider=[UISlider new];
    self.maximumOffsetSlider.minimumValue=0; self.maximumOffsetSlider.maximumValue=3600; self.maximumOffsetSlider.value=60;
    [self.maximumOffsetSlider addTarget:self action:@selector(updateOffsetLabel) forControlEvents:UIControlEventValueChanged];
    [stack addArrangedSubview:[self label:@"最大偏移秒数"]];
    [stack addArrangedSubview:self.maximumOffsetSlider];
    self.offsetLabel=[self label:@"偏移范围：1–60 秒（最大3600秒）"];
    [stack addArrangedSubview:self.offsetLabel];
    if (self.editingTask) {
        NSDate *now=NSDate.date;
        NSDate *baseDate=self.editingTask.baseFireDate;
        if (baseDate && [baseDate compare:now]==NSOrderedDescending) {
            self.datePicker.date=baseDate;
            self.directionControl.selectedSegmentIndex=self.editingTask.offsetDirection;
            float savedOffset=(float)self.editingTask.appliedOffsetSeconds;
            self.minimumOffsetSlider.value=savedOffset;
            self.maximumOffsetSlider.value=savedOffset;
        } else {
            NSDate *editDate=self.editingTask.plannedFireDate ?: now;
            self.datePicker.date=([editDate compare:now]==NSOrderedDescending ? editDate : [NSDate dateWithTimeIntervalSinceNow:60]);
            self.directionControl.selectedSegmentIndex=WXScheduleOffsetNone;
            self.minimumOffsetSlider.value=0;
            self.maximumOffsetSlider.value=0;
        }
        [self updateOffsetLabel];
        [self repeatModeChanged];
    }
    [self renderMessageRows];
    UILabel *note=[self label:@"说明：到期后当前版本仍进入待人工确认，不会自动发送。后续需先完成微信发送接口和后台执行验证。图片和文件会复制到插件私有目录。"];
    note.textColor=UIColor.secondaryLabelColor;
    [stack addArrangedSubview:note];
}
- (UIButton *)actionButton:(NSString *)title action:(SEL)action {
    UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    button.backgroundColor=UIColor.secondarySystemGroupedBackgroundColor;
    button.layer.cornerRadius=9;
    button.titleLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    button.contentEdgeInsets=UIEdgeInsetsMake(10, 8, 10, 8);
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}
- (UILabel *)label:(NSString *)text {
    UILabel *label=[UILabel new];
    label.text=text;
    label.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    label.numberOfLines=0;
    return label;
}
- (void)renderMessageRows {
    for (UIView *view in self.messageRowsStack.arrangedSubviews) {
        [self.messageRowsStack removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    self.messageCountLabel.text=self.messageItems.count ?
        [NSString stringWithFormat:@"共 %lu 项；点文字内容可编辑，使用 ↑ ↓ 调整顺序。",(unsigned long)self.messageItems.count] : @"尚未添加内容";
    [self.messageItems enumerateObjectsUsingBlock:^(WXTaskMessageItem *item, NSUInteger idx, BOOL *stop) {
        (void)stop;
        NSString *kind=item.type==WXTaskMessageItemTypeText ? @"文字" : (item.type==WXTaskMessageItemTypeImage ? @"图片" : @"文件");
        NSString *summary=item.type==WXTaskMessageItemTypeText ? item.text : (item.displayName ?: @"附件");
        if (summary.length>90) summary=[[summary substringToIndex:90] stringByAppendingString:@"…"];
        UIButton *content=[UIButton buttonWithType:UIButtonTypeSystem];
        content.contentHorizontalAlignment=UIControlContentHorizontalAlignmentLeft;
        content.titleLabel.numberOfLines=2;
        content.titleLabel.lineBreakMode=NSLineBreakByTruncatingTail;
        content.titleLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        [content setTitle:[NSString stringWithFormat:@"%02lu  [%@] %@",(unsigned long)idx+1,kind,summary] forState:UIControlStateNormal];
        content.tag=(NSInteger)idx;
        [content addTarget:self action:@selector(editMessageItem:) forControlEvents:UIControlEventTouchUpInside];
        UIButton *(^smallButton)(NSString *, NSInteger, SEL) = ^UIButton *(NSString *title, NSInteger tag, SEL action) {
            UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];
            [button setTitle:title forState:UIControlStateNormal];
            button.tag=tag;
            [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
            return button;
        };
        UIStackView *row=[UIStackView new];
        row.axis=UILayoutConstraintAxisHorizontal;
        row.alignment=UIStackViewAlignmentCenter;
        row.spacing=5;
        content.translatesAutoresizingMaskIntoConstraints=NO;
        [content.widthAnchor constraintGreaterThanOrEqualToConstant:100].active=YES;
        [row addArrangedSubview:content];
        [row addArrangedSubview:smallButton(@"↑",(NSInteger)idx,@selector(moveMessageUp:))];
        [row addArrangedSubview:smallButton(@"↓",(NSInteger)idx,@selector(moveMessageDown:))];
        [row addArrangedSubview:smallButton(@"删除",(NSInteger)idx,@selector(deleteMessageItem:))];
        [self.messageRowsStack addArrangedSubview:row];
    }];
}
- (void)editMessageItem:(UIButton *)sender {
    NSUInteger index=(NSUInteger)sender.tag;
    if (index>=self.messageItems.count || self.messageItems[index].type!=WXTaskMessageItemTypeText) return;
    [self presentTextEditorForIndex:index];
}
- (void)addText { [self presentTextEditorForIndex:NSNotFound]; }
- (void)presentTextEditorForIndex:(NSUInteger)index {
    NSString *initial=(index<self.messageItems.count) ? self.messageItems[index].text : @"";
    __weak WXTaskComposerViewController *weakComposer=self;
    WXTaskTextEditorViewController *editor=[[WXTaskTextEditorViewController alloc] initWithText:initial saveHandler:^(NSString *text) {
        WXTaskComposerViewController *strongComposer=weakComposer;
        if (!strongComposer) return;
        if (index<strongComposer.messageItems.count) strongComposer.messageItems[index].text=text;
        else {
            WXTaskMessageItem *item=[WXTaskMessageItem new];
            item.type=WXTaskMessageItemTypeText;
            item.text=text;
            [strongComposer.messageItems addObject:item];
        }
        [strongComposer renderMessageRows];
    }];
    UINavigationController *navigation=[[UINavigationController alloc] initWithRootViewController:editor];
    navigation.modalPresentationStyle=UIModalPresentationFormSheet;
    [self presentViewController:navigation animated:YES completion:nil];
}
- (void)moveMessageUp:(UIButton *)sender {
    NSUInteger index=(NSUInteger)sender.tag;
    if (index==0 || index>=self.messageItems.count) return;
    [self.messageItems exchangeObjectAtIndex:index withObjectAtIndex:index-1];
    [self renderMessageRows];
}
- (void)moveMessageDown:(UIButton *)sender {
    NSUInteger index=(NSUInteger)sender.tag;
    if (index+1>=self.messageItems.count) return;
    [self.messageItems exchangeObjectAtIndex:index withObjectAtIndex:index+1];
    [self renderMessageRows];
}
- (void)deleteMessageItem:(UIButton *)sender {
    NSUInteger index=(NSUInteger)sender.tag;
    if (index>=self.messageItems.count) return;
    [self.messageItems removeObjectAtIndex:index];
    [self renderMessageRows];
}
- (void)addImages {
    PHPickerConfiguration *configuration=[[PHPickerConfiguration alloc] init];
    configuration.filter=PHPickerFilter.imagesFilter;
    configuration.selectionLimit=0;
    PHPickerViewController *picker=[[PHPickerViewController alloc] initWithConfiguration:configuration];
    picker.delegate=self;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [self dismissViewControllerAnimated:YES completion:nil];
    if (results.count==0) return;
    dispatch_group_t group=dispatch_group_create();
    NSMutableArray *ordered=[NSMutableArray arrayWithCapacity:results.count];
    for (NSUInteger i=0;i<results.count;i++) [ordered addObject:NSNull.null];
    [results enumerateObjectsUsingBlock:^(PHPickerResult *result, NSUInteger idx, BOOL *stop) {
        (void)stop;
        NSItemProvider *provider=result.itemProvider;
        if (![provider hasItemConformingToTypeIdentifier:@"public.image"]) return;
        dispatch_group_enter(group);
        [provider loadFileRepresentationForTypeIdentifier:@"public.image" completionHandler:^(NSURL *url, NSError *loadError) {
            WXTaskMessageItem *item=nil;
            if (url && !loadError) {
                NSError *importError=nil;
                NSString *stored=[self.store importAttachmentAtURL:url displayName:[NSString stringWithFormat:@"图片%lu.%@",(unsigned long)idx+1,(url.pathExtension.length?url.pathExtension:@"dat")] error:&importError];
                if (stored) {
                    item=[WXTaskMessageItem new];
                    item.type=WXTaskMessageItemTypeImage;
                    item.attachmentName=stored;
                    item.displayName=[NSString stringWithFormat:@"图片%lu.%@",(unsigned long)idx+1,(url.pathExtension.length?url.pathExtension:@"图片")];
                }
            }
            @synchronized (ordered) { ordered[idx]=item ?: NSNull.null; }
            dispatch_group_leave(group);
        }];
    }];
    dispatch_group_notify(group,dispatch_get_main_queue(),^{
        NSUInteger added=0;
        for (id value in ordered) if ([value isKindOfClass:WXTaskMessageItem.class]) { [self.messageItems addObject:value]; added++; }
        [self renderMessageRows];
        if (added<results.count) [self showError:[NSString stringWithFormat:@"已导入 %lu/%lu 张图片；未能导入的项目已跳过。",(unsigned long)added,(unsigned long)results.count]];
    });
}
- (void)addFiles {
    UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.item"] inMode:UIDocumentPickerModeImport];
    picker.allowsMultipleSelection=YES;
    picker.delegate=self;
    [self presentViewController:picker animated:YES completion:nil];
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    (void)controller;
    NSUInteger added=0;
    for (NSURL *url in urls) {
        NSError *error=nil;
        NSString *display=url.lastPathComponent.length?url.lastPathComponent:@"未命名文件";
        NSString *stored=[self.store importAttachmentAtURL:url displayName:display error:&error];
        if (!stored) continue;
        WXTaskMessageItem *item=[WXTaskMessageItem new];
        item.type=WXTaskMessageItemTypeFile;
        item.attachmentName=stored;
        item.displayName=display;
        [self.messageItems addObject:item];
        added++;
    }
    [self renderMessageRows];
    if (added<urls.count) [self showError:[NSString stringWithFormat:@"已导入 %lu/%lu 个文件；未能导入的项目已跳过。",(unsigned long)added,(unsigned long)urls.count]];
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller { (void)controller; }
- (void)repeatModeChanged { self.weekdayStack.hidden=(self.repeatControl.selectedSegmentIndex!=WXScheduleRepeatWeekly); }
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
- (void)updateOffsetLabel {
    if (self.minimumOffsetSlider.value>self.maximumOffsetSlider.value) self.maximumOffsetSlider.value=self.minimumOffsetSlider.value;
    self.offsetLabel.text=[NSString stringWithFormat:@"偏移范围：%.0f–%.0f 秒（最大3600秒）",self.minimumOffsetSlider.value,self.maximumOffsetSlider.value];
}
- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)save {
    NSString *taskName=[self.taskNameField.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (taskName.length==0 || taskName.length>60) { [self showError:@"请填写任务名称（1–60个字符）。"]; return; }
    WXBatchPlan *batch=[WXBatchPlan planWithUserNames:self.userNames operation:@"定时任务"];
    if (!batch.isValid || batch.userNames.count==0 || batch.userNames.count>500) { [self showError:batch.validationError ?: @"请选择1–500位有效联系人。"]; return; }
    if (self.messageItems.count==0) { [self showError:@"请至少添加一条文字、图片或文件内容。"]; return; }
    for (WXTaskMessageItem *item in self.messageItems) {
        if (item.type!=WXTaskMessageItemTypeText && ![self.store URLForAttachmentNamed:item.attachmentName]) {
            [self showError:[NSString stringWithFormat:@"附件不存在或无法访问：%@",item.displayName ?: @"未命名附件"]];
            return;
        }
    }
    WXTaskPlan *task=self.editingTask ? [self.editingTask copy] : [WXTaskPlan new];
    task.taskName=taskName;
    task.userNames=batch.userNames;
    task.messageItems=self.messageItems.copy;
    task.repeatMode=(WXScheduleRepeatMode)self.repeatControl.selectedSegmentIndex;
    task.offsetDirection=(WXScheduleOffsetDirection)self.directionControl.selectedSegmentIndex;
    NSCalendar *cal=[NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    NSDateComponents *parts=[cal components:(NSCalendarUnitYear|NSCalendarUnitMonth|NSCalendarUnitDay|NSCalendarUnitHour|NSCalendarUnitMinute|NSCalendarUnitWeekday) fromDate:self.datePicker.date];
    task.hour=parts.hour; task.minute=parts.minute; task.onceDate=self.datePicker.date; task.dayOfMonth=parts.day;
    if (task.repeatMode==WXScheduleRepeatWeekly) {
        NSMutableArray<NSNumber *> *days=[NSMutableArray array];
        [self.selectedWeekdays enumerateIndexesUsingBlock:^(NSUInteger idx, BOOL *stop) { (void)stop; [days addObject:@(idx)]; }];
        if (!days.count) { [self showError:@"每周任务至少选择一个执行日。"]; return; }
        task.weekdays=days.copy;
    } else task.weekdays=@[@(parts.weekday)];
    NSInteger minimum=(NSInteger)llround(self.minimumOffsetSlider.value);
    NSInteger maximum=(NSInteger)llround(self.maximumOffsetSlider.value);
    if (![task materializeNextRunAfter:NSDate.date calendar:cal minimumOffset:minimum maximumOffset:maximum]) {
        [self showError:@"无法生成未来执行时间。请把日期调到未来，或调整提前偏移范围后重试。"];
        return;
    }
    task.state=WXTaskStateScheduled; task.enabled=YES; task.lastError=nil;
    NSError *error=nil;
    if (![self.store saveTask:task error:&error]) { [self showError:error.localizedDescription ?: @"任务保存失败。"]; return; }
    UIAlertController *done=[UIAlertController alertControllerWithTitle:(self.editingTask ? @"任务已修改" : @"任务已保存")
        message:[NSString stringWithFormat:@"%@\n%lu 位联系人 · %lu 条内容\n计划执行：%@\n\n内容和附件已保存在本机；当前版本只保存排期，不会自动发送消息。",task.taskName,(unsigned long)task.userNames.count,(unsigned long)task.messageItems.count,task.plannedFireDate]
        preferredStyle:UIAlertControllerStyleAlert];
    [done addAction:[UIAlertAction actionWithTitle:@"返回任务列表" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a){ [self dismissViewControllerAnimated:YES completion:nil]; }]];
    [self presentViewController:done animated:YES completion:nil];
}
- (void)showError:(NSString *)message {
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"无法保存" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end
