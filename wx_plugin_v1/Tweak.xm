#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <stdlib.h>
#import "WXPluginHomeViewController.h"
#import "WXRuntime.h"

// Temporary read-only runtime inspection for the verified WeChat 8.0.81
// NewSettingViewController. No host selector is invoked and no hook is installed.

static BOOL WXDiagDidPresent = NO;

static UIViewController *WXDiagTopViewController(UIViewController *controller) {
    UIViewController *current = controller;
    while (current) {
        if (current.presentedViewController && !current.presentedViewController.isBeingDismissed) {
            current = current.presentedViewController;
            continue;
        }
        if ([current isKindOfClass:UINavigationController.class]) {
            UIViewController *top = ((UINavigationController *)current).topViewController;
            if (top && top != current) { current = top; continue; }
        }
        if ([current isKindOfClass:UITabBarController.class]) {
            UIViewController *selected = ((UITabBarController *)current).selectedViewController;
            if (selected && selected != current) { current = selected; continue; }
        }
        break;
    }
    return current;
}

static UIWindow *WXDiagKeyWindow(void) {
    UIApplication *app = UIApplication.sharedApplication;
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState != UISceneActivationStateForegroundActive) continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if (window.isKeyWindow) return window;
            }
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if (!window.hidden && window.rootViewController) return window;
            }
        }
    }
    return app.keyWindow;
}

static BOOL WXDiagLooksLikeSettings(UIViewController *controller) {
    if (!controller) return NO;
    NSString *title = controller.title ?: @"";
    NSString *className = NSStringFromClass(controller.class) ?: @"";
    NSString *lowerTitle = title.lowercaseString;
    NSString *lowerClass = className.lowercaseString;
    return [title isEqualToString:@"设置"] ||
           [lowerTitle containsString:@"setting"] ||
           [lowerClass containsString:@"setting"] ||
           [lowerClass containsString:@"config"];
}

static NSString *WXDiagImageForAddress(const void *address) {
    if (!address) return @"(无 IMP)";
    Dl_info info;
    memset(&info, 0, sizeof(info));
    if (dladdr(address, &info) && info.dli_fname) {
        return [NSString stringWithUTF8String:info.dli_fname] ?: @"(路径不可读)";
    }
    return @"(dladdr 未解析)";
}

static Class WXDiagDeclaringClass(Class cls, SEL selector) {
    for (Class current = cls; current; current = class_getSuperclass(current)) {
        unsigned int count = 0;
        Method *methods = class_copyMethodList(current, &count);
        BOOL found = NO;
        for (unsigned int i = 0; i < count; i++) {
            if (method_getName(methods[i]) == selector) { found = YES; break; }
        }
        free(methods);
        if (found) return current;
    }
    return Nil;
}

static void WXDiagAppendMethodOrigins(NSMutableString *report, Class cls) {
    NSArray<NSString *> *targets = @[
        @"showWeChatTweak",
        @"wxv_openPluginSettingsFromSettings",
        @"appkuSetting",
        @"pj_setting1",
        @"pj_getTableViewMgr",
        @"pj_SetTableViewMgr:",
        @"viewWillAppear:",
        @"viewDidAppear:",
        @"tableView:numberOfRowsInSection:",
        @"tableView:cellForRowAtIndexPath:",
        @"tableView:didSelectRowAtIndexPath:",
        @"settingIndexRootNode",
        @"getSettingIndexTree",
        @"clearSettingIndexTree",
        @"refreshTableData",
        @"setupSearchRelatedFeatures",
        @"showGeneralView",
        @"showChatCell",
        @"showVoipCell",
        @"showOtherFunctionCell",
        @"handleSearchBarTapped:"
    ];
    [report appendString:@"\n========== 关键方法来源（只读 IMP 地址归属） ==========\n"];
    [report appendFormat:@"控制器类所属镜像：%@\n", class_getImageName(cls) ? [NSString stringWithUTF8String:class_getImageName(cls)] : @"(未知)"];
    for (NSString *targetName in targets) {
        SEL selector = NSSelectorFromString(targetName);
        Method method = class_getInstanceMethod(cls, selector);
        if (!method) {
            [report appendFormat:@"%@：当前类及继承链未发现\n", targetName];
            continue;
        }
        IMP imp = method_getImplementation(method);
        const char *encoding = method_getTypeEncoding(method);
        Class declaringClass = WXDiagDeclaringClass(cls, selector);
        [report appendFormat:@"%@\n  声明类：%@\n  类型编码：%s\n  实现镜像：%@\n",
            targetName,
            declaringClass ? NSStringFromClass(declaringClass) : @"(未知)",
            encoding ?: "?",
            WXDiagImageForAddress((const void *)imp)];
    }

    [report appendString:@"\n========== NewSettingViewController 直接声明方法（含实现镜像） ==========\n"];
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    for (unsigned int i = 0; i < count && i < 100; i++) {
        SEL selector = method_getName(methods[i]);
        const char *name = selector ? sel_getName(selector) : NULL;
        if (!name) continue;
        IMP imp = method_getImplementation(methods[i]);
        const char *encoding = method_getTypeEncoding(methods[i]);
        [report appendFormat:@"%@ | %s | %@\n", [NSString stringWithUTF8String:name], encoding ?: "?", WXDiagImageForAddress((const void *)imp)];
    }
    free(methods);
}

static void WXDiagAppendVisibleSettingsUI(NSMutableString *report, UIView *view, NSUInteger depth, NSUInteger *budget) {
    if (!view || depth > 9 || *budget == 0) return;
    (*budget)--;
    NSString *className = NSStringFromClass(view.class) ?: @"UIView";
    NSMutableArray<NSString *> *details = [NSMutableArray array];
    if (view.accessibilityIdentifier.length) [details addObject:[NSString stringWithFormat:@"id=%@", view.accessibilityIdentifier]];
    if (view.accessibilityLabel.length) [details addObject:[NSString stringWithFormat:@"a11y=%@", view.accessibilityLabel]];
    if ([view isKindOfClass:UILabel.class]) {
        NSString *value = ((UILabel *)view).text;
        if (value.length) [details addObject:[NSString stringWithFormat:@"text=%@", value]];
    } else if ([view isKindOfClass:UIButton.class]) {
        NSString *value = ((UIButton *)view).currentTitle;
        if (value.length) [details addObject:[NSString stringWithFormat:@"title=%@", value]];
    }
    if ([view isKindOfClass:UITableView.class]) {
        UITableView *table = (UITableView *)view;
        [details addObject:[NSString stringWithFormat:@"dataSource=%@", table.dataSource ? NSStringFromClass([table.dataSource class]) : @"(nil)"]];
        [details addObject:[NSString stringWithFormat:@"delegate=%@", table.delegate ? NSStringFromClass([table.delegate class]) : @"(nil)"]];
        [details addObject:[NSString stringWithFormat:@"visibleCells=%lu", (unsigned long)table.visibleCells.count]];
        for (UITableViewCell *cell in table.visibleCells) {
            NSMutableArray *cellText = [NSMutableArray array];
            if (cell.textLabel.text.length) [cellText addObject:cell.textLabel.text];
            if (cell.detailTextLabel.text.length) [cellText addObject:cell.detailTextLabel.text];
            if (cell.accessibilityLabel.length) [cellText addObject:[NSString stringWithFormat:@"a11y:%@", cell.accessibilityLabel]];
            [report appendFormat:@"  [可见设置行] %@ | cell=%@\n", cellText.count ? [cellText componentsJoinedByString:@" / "] : @"(无文本)", NSStringFromClass(cell.class)];
        }
    }
    if (details.count) {
        [report appendFormat:@"%@%@ %@\n", [@"" stringByPaddingToLength:MIN(depth * 2, 18) withString:@" " startingAtIndex:0], className, [details componentsJoinedByString:@" ; "]];
    }
    for (UIView *subview in view.subviews) {
        WXDiagAppendVisibleSettingsUI(report, subview, depth + 1, budget);
        if (*budget == 0) break;
    }
}

static void WXDiagAppendControllerHierarchy(NSMutableString *report, UIViewController *controller) {
    Class cls = controller.class;
    NSUInteger depth = 0;
    while (cls && depth < 5) {
        const char *rawName = class_getName(cls);
        [report appendFormat:@"\n[控制器类层级 %lu] %s\n", (unsigned long)depth, rawName ?: "?"];
        unsigned int count = 0;
        Method *methods = class_copyMethodList(cls, &count);
        NSUInteger emitted = 0;
        for (unsigned int i = 0; i < count && emitted < 45; i++) {
            SEL selector = method_getName(methods[i]);
            const char *name = selector ? sel_getName(selector) : NULL;
            char *types = method_copyReturnType(methods[i]);
            if (name) {
                [report appendFormat:@"  %s  types=%s\n", name, types ?: "?"];
                emitted++;
            }
            free(types);
        }
        free(methods);
        cls = class_getSuperclass(cls);
        depth++;
    }
}


static BOOL WXDiagMethodIsRelevant(SEL selector) {
    if (!selector) return NO;
    NSString *name = NSStringFromSelector(selector).lowercaseString;
    NSArray<NSString *> *tokens = @[@"tableview", @"table", @"section", @"row", @"cell",
        @"item", @"node", @"select", @"reload", @"indexpath", @"index", @"root",
        @"datasource", @"delegate", @"manager", @"setting"];
    for (NSString *token in tokens) {
        if ([name containsString:token]) return YES;
    }
    return NO;
}

static void WXDiagAppendObjectRuntimeDetails(NSMutableString *report, id object, NSString *role) {
    if (!object) {
        [report appendFormat:@"\\n[%@] (nil)\\n", role];
        return;
    }
    Class cls = object_getClass(object);
    const char *image = class_getImageName(cls);
    [report appendFormat:@"\\n========== %@：%@ ==========\\n", role, NSStringFromClass(cls)];
    [report appendFormat:@"对象地址：%p\\n类所属镜像：%@\\n", object,
        image ? [NSString stringWithUTF8String:image] : @"(未知)"];

    NSUInteger hierarchyDepth = 0;
    for (Class current = cls; current && hierarchyDepth < 5;
         current = class_getSuperclass(current), hierarchyDepth++) {
        const char *currentImage = class_getImageName(current);
        [report appendFormat:@"\\n[类层级 %lu] %@ | 镜像=%@\\n",
            (unsigned long)hierarchyDepth, NSStringFromClass(current),
            currentImage ? [NSString stringWithUTF8String:currentImage] : @"(未知)"];

        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(current, &methodCount);
        NSUInteger relevantCount = 0;
        NSUInteger emittedCount = 0;
        for (unsigned int i = 0; i < methodCount; i++) {
            SEL selector = method_getName(methods[i]);
            if (!WXDiagMethodIsRelevant(selector)) continue;
            relevantCount++;
            if (emittedCount >= 120) continue;
            const char *name = selector ? sel_getName(selector) : NULL;
            const char *types = method_getTypeEncoding(methods[i]);
            if (!name) continue;
            [report appendFormat:@"  相关方法 %@ | types=%s | IMP镜像=%@\\n",
                [NSString stringWithUTF8String:name], types ?: "?",
                WXDiagImageForAddress((const void *)method_getImplementation(methods[i]))];
            emittedCount++;
        }
        [report appendFormat:@"  直接方法总数=%u；匹配关键词的方法=%lu；已列出=%lu\\n",
            methodCount, (unsigned long)relevantCount, (unsigned long)emittedCount];
        if (relevantCount > emittedCount)
            [report appendString:@"  相关方法列表达到120条上限，后续条目已截断。\\n"];
        free(methods);

        unsigned int ivarCount = 0;
        Ivar *ivars = class_copyIvarList(current, &ivarCount);
        NSUInteger ivarLimit = MIN(ivarCount, 80);
        for (unsigned int i = 0; i < ivarLimit; i++) {
            const char *name = ivar_getName(ivars[i]);
            const char *type = ivar_getTypeEncoding(ivars[i]);
            [report appendFormat:@"  ivar %@ | type=%s | offset=%td\\n",
                name ? [NSString stringWithUTF8String:name] : @"?",
                type ?: "?", ivar_getOffset(ivars[i])];
        }
        if (ivarCount > ivarLimit)
            [report appendFormat:@"  ivar列表截断：共 %u 个，仅列前 %lu 个\\n",
                ivarCount, (unsigned long)ivarLimit];
        free(ivars);

        unsigned int propertyCount = 0;
        objc_property_t *properties = class_copyPropertyList(current, &propertyCount);
        NSUInteger propertyLimit = MIN(propertyCount, 60);
        for (unsigned int i = 0; i < propertyLimit; i++) {
            const char *name = property_getName(properties[i]);
            const char *attributes = property_getAttributes(properties[i]);
            [report appendFormat:@"  property %@ | %s\\n",
                name ? [NSString stringWithUTF8String:name] : @"?", attributes ?: "?"];
        }
        if (propertyCount > propertyLimit)
            [report appendFormat:@"  property列表截断：共 %u 个，仅列前 %lu 个\\n",
                propertyCount, (unsigned long)propertyLimit];
        free(properties);

        unsigned int protocolCount = 0;
        Protocol *__unsafe_unretained *protocols = class_copyProtocolList(current, &protocolCount);
        for (unsigned int i = 0; i < protocolCount && i < 40; i++) {
            const char *name = protocol_getName(protocols[i]);
            if (name) [report appendFormat:@"  protocol %@\\n", [NSString stringWithUTF8String:name]];
        }
        free(protocols);
    }
}

static void WXDiagAppendTableManagerDetails(NSMutableString *report, UIViewController *controller) {
    [report appendString:@"\n========== WCTableViewManager / 表格数据源专项诊断 ==========\n"];
    NSMutableArray<UITableView *> *tables = [NSMutableArray array];
    NSMutableArray<UIView *> *pending = [NSMutableArray arrayWithObject:controller.view];
    NSUInteger visited = 0;
    while (pending.count && visited < 300) {
        UIView *view = pending.lastObject;
        [pending removeLastObject];
        visited++;
        if ([view isKindOfClass:UITableView.class]) [tables addObject:(UITableView *)view];
        for (UIView *subview in view.subviews) {
            if (pending.count + visited < 300) [pending addObject:subview];
        }
    }
    [report appendFormat:@"发现 UITableView 数量：%lu\n", (unsigned long)tables.count];
    NSUInteger tableIndex = 0;
    for (UITableView *table in tables) {
        [report appendFormat:@"\n[Table %lu] class=%@ frame=%@ style=%ld\n",
            (unsigned long)tableIndex++, NSStringFromClass(table.class),
            NSStringFromCGRect(table.frame), (long)table.style];
        [report appendFormat:@"  tableHeaderView=%@ frame=%@\n",
            table.tableHeaderView ? NSStringFromClass(table.tableHeaderView.class) : @"(nil)",
            table.tableHeaderView ? NSStringFromCGRect(table.tableHeaderView.frame) : @"(无)"];
        [report appendFormat:@"  tableFooterView=%@ frame=%@\n",
            table.tableFooterView ? NSStringFromClass(table.tableFooterView.class) : @"(nil)",
            table.tableFooterView ? NSStringFromCGRect(table.tableFooterView.frame) : @"(无)"];
        [report appendFormat:@"  contentSize=%@ contentInset=%@\n",
            NSStringFromCGSize(table.contentSize), NSStringFromUIEdgeInsets(table.contentInset)];
        id dataSource = table.dataSource;
        id delegate = table.delegate;
        WXDiagAppendObjectRuntimeDetails(report, dataSource, @"UITableView dataSource");
        if (delegate != dataSource) WXDiagAppendObjectRuntimeDetails(report, delegate, @"UITableView delegate");
        else [report appendString:@"delegate 与 dataSource 是同一对象，上方已输出。\n"];

        // These are standard UITableView read APIs. No private WeChat selector
        // is invoked; the data-source object's methods are only enumerated.
        NSInteger sectionCount = table.numberOfSections;
        [report appendFormat:@"section数量：%ld\n", (long)sectionCount];
        NSInteger safeSectionCount = MIN(MAX(sectionCount, 0), 30);
        for (NSInteger section = 0; section < safeSectionCount; section++) {
            NSInteger rows = [table numberOfRowsInSection:section];
            [report appendFormat:@"  section %ld rows=%ld\n", (long)section, (long)rows];
            NSInteger safeRows = MIN(MAX(rows, 0), 80);
            for (NSInteger row = 0; row < safeRows; row++) {
                NSIndexPath *indexPath = [NSIndexPath indexPathForRow:row inSection:section];
                UITableViewCell *cell = [table cellForRowAtIndexPath:indexPath];
                if (!cell) continue;
                NSMutableArray<NSString *> *labels = [NSMutableArray array];
                if (cell.textLabel.text.length) [labels addObject:cell.textLabel.text];
                if (cell.detailTextLabel.text.length) [labels addObject:cell.detailTextLabel.text];
                if (cell.accessibilityLabel.length) [labels addObject:[NSString stringWithFormat:@"a11y=%@", cell.accessibilityLabel]];
                [report appendFormat:@"    row %ld | %@ | cell=%@ | accessory=%ld | selection=%ld\n",
                    (long)row, labels.count ? [labels componentsJoinedByString:@" / "] : @"(当前未实例化/无文本)",
                    NSStringFromClass(cell.class), (long)cell.accessoryType, (long)cell.selectionStyle];
                for (UIView *content in cell.contentView.subviews) {
                    if (![content isKindOfClass:UIControl.class]) continue;
                    UIControl *control = (UIControl *)content;
                    [report appendFormat:@"      control=%@ events=%lu\n",
                        NSStringFromClass(control.class), (unsigned long)control.allControlEvents];
                    for (id target in control.allTargets) {
                        NSArray<NSString *> *actions = [control actionsForTarget:target forControlEvent:UIControlEventAllEvents];
                        [report appendFormat:@"        target=%@ actions=%@\n",
                            NSStringFromClass([target class]), actions ?: @[]];
                    }
                }
            }
            if (rows > safeRows) [report appendFormat:@"    row信息截断：该 section 共 %ld 行，仅检查前 %ld 行\n", (long)rows, (long)safeRows];
        }
        if (sectionCount > safeSectionCount) [report appendString:@"section信息超过30个，已截断。\n"];
    }
    if (visited >= 300) [report appendString:@"视图遍历达到300节点上限，已截断。\n"];
    [report appendString:@"安全边界：未调用 WCTableViewManager 的私有方法；只枚举类元数据，并读取 UITableView 标准只读状态。\n"];
}

static NSString *WXDiagBuildReport(UIViewController *controller) {
    NSMutableString *report = [NSMutableString stringWithString:@"WXPlugin V0.44 PATCH032 表格管理器定向只读诊断\n"];
    [report appendFormat:@"时间：%@\n", [NSDate date]];
    [report appendFormat:@"微信 Bundle：%@\n", NSBundle.mainBundle.bundleIdentifier ?: @"未知"];
    [report appendFormat:@"当前控制器：%@\n", NSStringFromClass(controller.class)];
    [report appendFormat:@"页面标题：%@\n", controller.title ?: @"(空)"];
    [report appendFormat:@"导航控制器：%@\n", controller.navigationController ? NSStringFromClass(controller.navigationController.class) : @"(无)"];
    [report appendFormat:@"父控制器：%@\n", controller.parentViewController ? NSStringFromClass(controller.parentViewController.class) : @"(无)"];
    WXDiagAppendControllerHierarchy(report, controller);
    WXDiagAppendMethodOrigins(report, controller.class);
    WXDiagAppendTableManagerDetails(report, controller);
    [report appendString:@"\n========== 设置页当前可见 UI / 表格信息 ==========\n"];
    NSUInteger budget = 180;
    WXDiagAppendVisibleSettingsUI(report, controller.view, 0, &budget);
    if (budget == 0) [report appendString:@"\n视图树达到 180 个节点上限，后续节点未列出。\n"];
    [report appendString:@"\n========== 安全说明 ==========\n只读取类名、方法签名、IMP 所属镜像、公开 UIKit 视图属性和当前可见表格行；不会调用微信私有方法、不会安装 Hook、不会修改微信数据。"];
    return [report copy];
}

static void WXDiagPoll(void) {
    if (WXDiagDidPresent) return;
    @autoreleasepool {
        UIApplication *app = UIApplication.sharedApplication;
        if (app.applicationState == UIApplicationStateActive) {
            UIWindow *window = WXDiagKeyWindow();
            UIViewController *visible = WXDiagTopViewController(window.rootViewController);
            if (visible && visible.isViewLoaded && visible.view.window && WXDiagLooksLikeSettings(visible)) {
                WXDiagDidPresent = YES;
                NSString *report = WXDiagBuildReport(visible);
                NSLog(@"[WXPlugin][SettingsDiagnostic]\n%@", report);
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!visible.view.window || visible.isBeingDismissed || visible.presentedViewController) return;
                    UIAlertController *alert = [UIAlertController
                        alertControllerWithTitle:@"微信设置页定向诊断已完成"
                        message:@"本次会额外记录关键方法来自哪个动态库，以及设置页可见表格行。点击复制后把完整内容发给开发者。"
                        preferredStyle:UIAlertControllerStyleAlert];
                    [alert addAction:[UIAlertAction actionWithTitle:@"复制诊断内容" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                        UIPasteboard.generalPasteboard.string = report;
                    }]];
                    [alert addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
                    [visible presentViewController:alert animated:YES completion:nil];
                });
                return;
            }
        }
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        WXDiagPoll();
    });
}

%ctor {
    @autoreleasepool {
        NSLog(@"[WXPlugin] V0.44 PATCH032 targeted table-manager diagnostic loaded; read-only observer armed");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            WXDiagPoll();
        });
    }
}
