#import "WXSendTraceViewController.h"
#import "WXRuntime.h"

@interface WXSendTraceViewController ()
@property(nonatomic, strong) UITextView *reportView;
@property(nonatomic, strong) UILabel *statusLabel;
@end

@implementation WXSendTraceViewController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"发送调用诊断";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 10;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:16],
        [stack.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-16],
        [stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:12],
        [stack.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-12]
    ]];
    UILabel *intro = [UILabel new];
    intro.numberOfLines = 0;
    intro.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    intro.textColor = UIColor.secondaryLabelColor;
    intro.text = @"请使用测试联系人。每次只采集一种场景：开始后到聊天中手动完成一条操作，再返回停止。转发图片/文件时，请从文件传输助手中长按已有内容并转发给测试联系人。切换页面不会中断采集。动态 Hook 仅限 ABI 可安全转发的方法；其余方法只读枚举签名，不会调用或 Hook。";
    [stack addArrangedSubview:intro];
    for (NSArray *item in @[@[@"开始采集文字", @"1"], @[@"开始采集图片", @"2"], @[@"开始采集文件", @"3"], @[@"开始采集转发图片", @"4"], @[@"开始采集转发文件", @"5"]]) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        [button setTitle:item[0] forState:UIControlStateNormal];
        button.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
        button.backgroundColor = UIColor.secondarySystemBackgroundColor;
        button.layer.cornerRadius = 9;
        button.contentEdgeInsets = UIEdgeInsetsMake(12, 12, 12, 12);
        NSInteger stage = [item[1] integerValue];
        [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            (void)action;
            NSString *message = [WXRuntime startMessageSendTraceForStage:stage];
            self.statusLabel.text = message;
            self.reportView.text = [WXRuntime messageSendTraceReport];
        }] forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:button];
    }
    UIButton *stop = [UIButton buttonWithType:UIButtonTypeSystem];
    [stop setTitle:@"停止采集" forState:UIControlStateNormal];
    stop.backgroundColor = UIColor.systemRedColor;
    [stop setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    stop.layer.cornerRadius = 9;
    stop.contentEdgeInsets = UIEdgeInsetsMake(12, 12, 12, 12);
    [stop addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        (void)action;
        [WXRuntime stopMessageSendTrace];
        self.statusLabel.text = @"已停止。探针 wrapper 仍透明转发原实现，但不再记录；重启微信可彻底清理。";
        self.reportView.text = [WXRuntime messageSendTraceReport];
    }] forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:stop];

    UIButton *copy = [UIButton buttonWithType:UIButtonTypeSystem];
    [copy setTitle:@"复制诊断报告" forState:UIControlStateNormal];
    copy.contentEdgeInsets = UIEdgeInsetsMake(10, 12, 10, 12);
    [copy addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        (void)action;
        [WXRuntime stopMessageSendTrace];
        NSString *report = [WXRuntime messageSendTraceReport];
        UIPasteboard.generalPasteboard.string = report;
        self.statusLabel.text = @"已停止并复制报告。请将报告粘贴回 ChatGPT。";
        self.reportView.text = report;
    }] forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:copy];

    self.statusLabel = [UILabel new];
    self.statusLabel.numberOfLines = 0;
    self.statusLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.statusLabel.text = @"当前未采集。";
    [stack addArrangedSubview:self.statusLabel];

    self.reportView = [UITextView new];
    self.reportView.editable = NO;
    self.reportView.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.reportView.backgroundColor = UIColor.secondarySystemBackgroundColor;
    self.reportView.layer.cornerRadius = 8;
    self.reportView.text = [WXRuntime messageSendTraceReport];
    [stack addArrangedSubview:self.reportView];
    [self.reportView.heightAnchor constraintGreaterThanOrEqualToConstant:180].active = YES;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    NSString *report = [WXRuntime messageSendTraceReport];
    self.reportView.text = report;
    self.statusLabel.text = [report containsString:@"状态：采集中"]
        ? @"正在采集。请在测试聊天中完成发送，再返回本页点击“停止采集”。"
        : @"当前未采集。";
}
@end
