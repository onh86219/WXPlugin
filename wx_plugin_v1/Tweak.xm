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
        @"tableView:didSelectRowAtIndexPath:"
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

static NSString *WXDiagBuildReport(UIViewController *controller) {
    NSMutableString *report = [NSMutableString stringWithString:@"WXPlugin V0.44 设置页定向只读诊断\n"];
    [report appendFormat:@"时间：%@\n", [NSDate date]];
    [report appendFormat:@"微信 Bundle：%@\n", NSBundle.mainBundle.bundleIdentifier ?: @"未知"];
    [report appendFormat:@"当前控制器：%@\n", NSStringFromClass(controller.class)];
    [report appendFormat:@"页面标题：%@\n", controller.title ?: @"(空)"];
    [report appendFormat:@"导航控制器：%@\n", controller.navigationController ? NSStringFromClass(controller.navigationController.class) : @"(无)"];
    [report appendFormat:@"父控制器：%@\n", controller.parentViewController ? NSStringFromClass(controller.parentViewController.class) : @"(无)"];
    WXDiagAppendControllerHierarchy(report, controller);
    WXDiagAppendMethodOrigins(report, controller.class);
    [report appendString:@"\n========== 设置页当前可见 UI / 表格信息 ==========\n"];
    NSUInteger budget = 180;
    WXDiagAppendVisibleSettingsUI(report, controller.view, 0, &budget);
    if (budget == 0) [report appendString:@"\n视图树达到 180 个节点上限，后续节点未列出。\n"];
    [report appendString:@"\n========== Setting/Config 候选类 =========="];
    for (NSString *line in [WXRuntime settingsClassDiagnostics]) {
        [report appendFormat:@"\n%@", line];
    }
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
        NSLog(@"[WXPlugin] V0.44 targeted Settings diagnostic loaded; read-only observer armed");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            WXDiagPoll();
        });
    }
}
