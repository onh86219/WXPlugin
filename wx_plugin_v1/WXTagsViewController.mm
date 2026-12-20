#import "WXTagsViewController.h"
#import "WXContacts.h"
#import "WXRuntime.h"
#import <objc/runtime.h>

@interface WXTagsViewController ()
@property (nonatomic, strong) id rawLabels;
@property (nonatomic, copy) NSArray<NSString *> *diagnostics;
@end

@implementation WXTagsViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        self.title = @"标签管理（只读验证）";
        _diagnostics = @[];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 56.0;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh
        target:self action:@selector(reloadLabels)];
    [self reloadLabels];
}


- (void)appendElementRuntimeDiagnostics:(id)item index:(NSUInteger)index toLines:(NSMutableArray<NSString *> *)lines {
    if (!item || item == NSNull.null) {
        [lines addObject:[NSString stringWithFormat:@"标签元素[%lu]：nil/NSNull。", (unsigned long)index]];
        return;
    }
    Class cls = [item class];
    [lines addObject:[NSString stringWithFormat:@"标签元素[%lu]运行时类：%@", (unsigned long)index, NSStringFromClass(cls)]];
    if ([item isKindOfClass:NSString.class]) {
        [lines addObject:[NSString stringWithFormat:@"标签元素[%lu]是字符串；当前仅作为原始值展示，不推断其为标签名称或ID。", (unsigned long)index]];
        return;
    }
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    NSMutableArray<NSString *> *matches = [NSMutableArray array];
    for (unsigned int i = 0; i < count; i++) {
        SEL selector = method_getName(methods[i]);
        NSString *name = NSStringFromSelector(selector);
        NSString *lower = name.lowercaseString;
        if ([lower containsString:@"label"] || [lower containsString:@"tag"] ||
            [lower containsString:@"name"] || [lower containsString:@"id"]) {
            NSMethodSignature *sig = [item methodSignatureForSelector:selector];
            if (sig) {
                const char *ret = sig.methodReturnType;
                [matches addObject:[NSString stringWithFormat:@"%@ (参数=%lu，返回=%s)", name,
                    (unsigned long)(sig.numberOfArguments >= 2 ? sig.numberOfArguments - 2 : 0), ret ?: "?"]];
            }
        }
        if (matches.count >= 30) break;
    }
    free(methods);
    if (matches.count) {
        [lines addObject:[NSString stringWithFormat:@"标签元素[%lu]相关实例方法（仅列出，不调用）：%@",
            (unsigned long)index, [matches componentsJoinedByString:@"；"]]];
    } else {
        [lines addObject:[NSString stringWithFormat:@"标签元素[%lu]未发现名称明显相关的实例方法；未猜测字段。", (unsigned long)index]];
    }
}

- (void)reloadLabels {
    // Deliberately preserve the WeChat object as-is. Its concrete class and
    // element schema have not yet been confirmed on a live 8.0.81 process.
    self.rawLabels = [WXContacts allLabelsRaw];
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    id value = self.rawLabels;
    [lines addObject:[WXContacts labelReadCapabilityDiagnostic]];
    [lines addObjectsFromArray:[WXContacts tagRuntimeDiagnostics]];
    [lines addObjectsFromArray:[WXRuntime settingsClassDiagnostics]];
    if (!value || value == [NSNull null]) {
        [lines addObject:@"本次读取结果为 nil。请区分服务不可用、缓存未初始化和真正的空标签集合；当前不能将 nil 解释为‘没有标签’。"];
    } else {
        [lines addObject:[NSString stringWithFormat:@"返回对象类型：%@", NSStringFromClass([value class])]];
        if ([value isKindOfClass:[NSArray class]]) {
            [lines addObject:[NSString stringWithFormat:@"集合元素数量：%lu", (unsigned long)[(NSArray *)value count]]];
            NSUInteger index = 0;
            for (id item in (NSArray *)value) {
                if (index >= 100) {
                    [lines addObject:@"仅显示前 100 项，避免界面过载。"];
                    break;
                }
                NSString *description = [item isKindOfClass:[NSString class]]
                    ? (NSString *)item
                    : [NSString stringWithFormat:@"对象类型：%@", item ? NSStringFromClass([item class]) : @"nil"];
                [lines addObject:[NSString stringWithFormat:@"[%lu] %@", (unsigned long)index, description]];
                [self appendElementRuntimeDiagnostics:item index:index toLines:lines];
                index++;
            }
        } else if ([value isKindOfClass:[NSSet class]]) {
            NSArray *items = [[(NSSet *)value allObjects] sortedArrayUsingComparator:^NSComparisonResult(id a, id b) {
                return [NSStringFromClass([a class]) compare:NSStringFromClass([b class])];
            }];
            [lines addObject:[NSString stringWithFormat:@"集合元素数量：%lu；以下仅检查前20项运行时类型与方法签名。", (unsigned long)items.count]];
            for (NSUInteger i = 0; i < MIN((NSUInteger)20, items.count); i++) [self appendElementRuntimeDiagnostics:items[i] index:i toLines:lines];
        } else if ([value isKindOfClass:[NSDictionary class]]) {
            NSDictionary *dictionary = (NSDictionary *)value;
            [lines addObject:[NSString stringWithFormat:@"字典键值数量：%lu；只展示前20项键和值的类型，不擅自解释字段。", (unsigned long)dictionary.count]];
            NSUInteger index = 0;
            for (id key in dictionary) {
                if (index >= 20) break;
                id item = dictionary[key];
                [lines addObject:[NSString stringWithFormat:@"字典项[%lu] key类型=%@，value类型=%@", (unsigned long)index,
                    key ? NSStringFromClass([key class]) : @"nil", item ? NSStringFromClass([item class]) : @"nil"]];
                [self appendElementRuntimeDiagnostics:item index:index toLines:lines];
                index++;
            }
        } else {
            [lines addObject:@"返回对象不是已识别的 Foundation 集合，已保留原对象，不进行强制转换。"];
        }
    }
    self.diagnostics = lines;
    [self.tableView reloadData];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.diagnostics.count + 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"WXTagDiagnosticCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.numberOfLines = 0;
    if (indexPath.row == 0) {
        cell.textLabel.text = @"标签数据诊断";
        cell.detailTextLabel.text = @"当前只读取原始标签对象，列出有限的元素类型及相关方法签名；不会调用未经确认的联系人/标签关系接口或标签写入方法。";
        cell.imageView.image = [UIImage systemImageNamed:@"tag"];
    } else {
        cell.textLabel.text = self.diagnostics[indexPath.row - 1];
        cell.detailTextLabel.text = nil;
        cell.imageView.image = nil;
    }
    return cell;
}

@end

void WXPresentTagsFromViewController(UIViewController *presenter) {
    if (!presenter || !presenter.viewIfLoaded.window) return;
    WXTagsViewController *controller = [[WXTagsViewController alloc] init];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:controller];
    navigation.modalPresentationStyle = UIModalPresentationFormSheet;
    [presenter presentViewController:navigation animated:YES completion:nil];
}
