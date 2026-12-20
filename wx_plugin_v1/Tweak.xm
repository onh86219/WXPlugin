#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "WXPluginHomeViewController.h"
#import "WXRuntime.h"

// Temporary, read-only WeChat Settings diagnostics.
// This build does not install hooks on WeChat settings classes and does not
// invoke any private WeChat selector. It only observes the visible controller
// and presents a copyable report after the Settings page is opened.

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

static void WXDiagAppendControllerMethods(NSMutableString *report, UIViewController *controller) {
    Class cls = controller.class;
    NSUInteger depth = 0;
    while (cls && depth < 5) {
        const char *rawName = class_getName(cls);
        [report appendFormat:@"\n[控制器类层级 %lu] %s\n", (unsigned long)depth, rawName ?: "?"];
        unsigned int count = 0;
        Method *methods = class_copyMethodList(cls, &count);
        NSUInteger emitted = 0;
        for (unsigned int i = 0; i < count && emitted < 35; i++) {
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
    NSMutableString *report = [NSMutableString stringWithString:@"WXPlugin V0.44 临时只读诊断\n"];
    [report appendFormat:@"时间：%@\n", [NSDate date]];
    [report appendFormat:@"微信 Bundle：%@\n", NSBundle.mainBundle.bundleIdentifier ?: @"未知"];
    [report appendFormat:@"当前控制器：%@\n", NSStringFromClass(controller.class)];
    [report appendFormat:@"页面标题：%@\n", controller.title ?: @"(空)"];
    [report appendFormat:@"导航控制器：%@\n", controller.navigationController ? NSStringFromClass(controller.navigationController.class) : @"(无)"];
    [report appendFormat:@"父控制器：%@\n", controller.parentViewController ? NSStringFromClass(controller.parentViewController.class) : @"(无)"];
    WXDiagAppendControllerMethods(report, controller);
    [report appendString:@"\n========== 已加载 Setting/Config 候选类 =========="];
    for (NSString *line in [WXRuntime settingsClassDiagnostics]) {
        [report appendFormat:@"\n%@", line];
    }
    [report appendString:@"\n========== 诊断安全说明 ==========\n只读取运行时类名和方法签名；没有调用微信私有方法、没有安装设置页 Hook、没有修改微信数据。"];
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
                        alertControllerWithTitle:@"微信设置页诊断已完成"
                        message:@"已采集当前设置页的类名和方法签名。点击“复制诊断内容”，然后把内容粘贴发给开发者。此版本仅诊断，不会修改微信。"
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
        NSLog(@"[WXPlugin] V0.44 settings diagnostic build loaded; read-only observer armed");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            WXDiagPoll();
        });
    }
}
