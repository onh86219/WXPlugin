#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "WXPluginHomeViewController.h"

// WXPlugin PATCH033
// Adds a native "微信管理" row to the verified WeChat 8.0.81 settings table.
// The host table manager is discovered through UITableView.dataSource (UIKit),
// not through third-party tweak accessors or guessed ivar offsets.
// All private factory methods are checked for exact runtime signatures before use.
// If the native row API is unavailable, a navigation-bar entry is used instead.

static char WXPluginSettingsEntryInstalledKey;
static char WXPluginSettingsFallbackInstalledKey;

static const char *WXPluginSkipTypeQualifiers(const char *type) {
    if (!type) return "";
    while (*type == 'r' || *type == 'n' || *type == 'N' ||
           *type == 'o' || *type == 'O' || *type == 'R' || *type == 'V') {
        type++;
    }
    return type;
}

static BOOL WXPluginMethodMatches(id target, SEL selector,
                                  const char *returnType,
                                  NSArray<NSString *> *argumentTypes) {
    if (!target || !selector || ![target respondsToSelector:selector]) return NO;
    NSMethodSignature *signature = [target methodSignatureForSelector:selector];
    if (!signature || signature.numberOfArguments != argumentTypes.count + 2) return NO;
    const char *actualReturn = WXPluginSkipTypeQualifiers(signature.methodReturnType);
    if (!actualReturn || !returnType || *actualReturn != *returnType) return NO;
    for (NSUInteger index = 0; index < argumentTypes.count; index++) {
        const char *actual = WXPluginSkipTypeQualifiers([signature getArgumentTypeAtIndex:index + 2]);
        const char *expected = WXPluginSkipTypeQualifiers(argumentTypes[index].UTF8String);
        if (!actual || !expected || *actual != *expected) return NO;
    }
    return YES;
}

static UITableView *WXPluginFindSettingsTable(UIView *root) {
    if (!root) return nil;
    NSMutableArray<UIView *> *pending = [NSMutableArray arrayWithObject:root];
    NSUInteger visited = 0;
    while (pending.count && visited < 300) {
        UIView *view = pending.lastObject;
        [pending removeLastObject];
        visited++;
        if ([view isKindOfClass:UITableView.class]) return (UITableView *)view;
        for (UIView *subview in view.subviews) {
            if (pending.count + visited < 300) [pending addObject:subview];
        }
    }
    return nil;
}

static BOOL WXPluginInsertNativeSettingsRow(UIViewController *controller) {
    UITableView *table = WXPluginFindSettingsTable(controller.view);
    id manager = table.dataSource;
    if (!table || !manager ||
        ![NSStringFromClass([manager class]) isEqualToString:@"WCTableViewManager"]) {
        return NO;
    }

    // These factory classes/selectors are used by established WeChat tweak
    // implementations. Verify their presence and ABI at runtime before calling.
    Class sectionClass = NSClassFromString(@"WCTableViewSectionManager");
    Class cellClass = NSClassFromString(@"WCTableViewCellManager");
    SEL sectionFactory = NSSelectorFromString(@"sectionInfoDefault");
    SEL cellFactory = NSSelectorFromString(@"normalCellForSel:target:title:");
    SEL addCell = NSSelectorFromString(@"addCell:");
    SEL insertSection = NSSelectorFromString(@"insertSection:At:");
    SEL reloadManagerTable = NSSelectorFromString(@"reloadTableView");

    if (!sectionClass || !cellClass ||
        !WXPluginMethodMatches((id)sectionClass, sectionFactory, "@", @[]) ||
        !WXPluginMethodMatches((id)cellClass, cellFactory, "@", @[@":", @"@", @"@"]) ||
        !WXPluginMethodMatches(manager, insertSection, "v", @[@"@", @"I"]) ||
        !WXPluginMethodMatches(manager, reloadManagerTable, "v", @[])) {
        return NO;
    }

    @try {
        id section = ((id (*)(id, SEL))objc_msgSend)((id)sectionClass, sectionFactory);
        if (!section || !WXPluginMethodMatches(section, addCell, "v", @[@"@"])) return NO;
        id cell = ((id (*)(id, SEL, SEL, id, id))objc_msgSend)(
            (id)cellClass, cellFactory, @selector(wxplugin_openHome), controller, @"微信管理");
        if (!section || !cell) return NO;

        ((void (*)(id, SEL, id))objc_msgSend)(section, addCell, cell);
        ((void (*)(id, SEL, id, unsigned int))objc_msgSend)(manager, insertSection, section, 0);
        ((void (*)(id, SEL))objc_msgSend)(manager, reloadManagerTable);
        return YES;
    } @catch (NSException *exception) {
        NSLog(@"[WXPlugin][PATCH033] Native settings-row insertion failed safely: %@", exception);
        return NO;
    }
}

static void WXPluginInstallFallbackEntry(UIViewController *controller) {
    if (objc_getAssociatedObject(controller, &WXPluginSettingsFallbackInstalledKey)) return;

    NSArray<UIBarButtonItem *> *existing = controller.navigationItem.rightBarButtonItems;
    for (UIBarButtonItem *item in existing) {
        if (item.action == @selector(wxplugin_openHome)) {
            objc_setAssociatedObject(controller, &WXPluginSettingsFallbackInstalledKey,
                                     @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return;
        }
    }

    UIBarButtonItem *entry = [[UIBarButtonItem alloc]
        initWithTitle:@"微信管理"
        style:UIBarButtonItemStylePlain
        target:controller
        action:@selector(wxplugin_openHome)];
    NSMutableArray<UIBarButtonItem *> *items = existing ? [existing mutableCopy] : [NSMutableArray array];
    [items addObject:entry];
    controller.navigationItem.rightBarButtonItems = items;
    objc_setAssociatedObject(controller, &WXPluginSettingsFallbackInstalledKey,
                             @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void WXPluginEnsureSettingsEntry(UIViewController *controller) {
    if (!controller || !controller.isViewLoaded || !controller.view.window ||
        controller.isBeingDismissed || controller.isMovingFromParentViewController) return;
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.tencent.xin"]) return;
    if (objc_getAssociatedObject(controller, &WXPluginSettingsEntryInstalledKey)) return;

    if (WXPluginInsertNativeSettingsRow(controller)) {
        objc_setAssociatedObject(controller, &WXPluginSettingsEntryInstalledKey,
                                 @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        NSLog(@"[WXPlugin][PATCH033] Native 微信管理 settings row installed.");
        return;
    }

    // Do not mutate the host table if the verified factory ABI is unavailable.
    // The fallback is a normal UIKit navigation item and does not alter settings data.
    WXPluginInstallFallbackEntry(controller);
    NSLog(@"[WXPlugin][PATCH033] Native row API unavailable; installed navigation-item fallback.");
}

%hook NewSettingViewController

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    __weak UIViewController *weakController = (UIViewController *)self;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *controller = weakController;
        WXPluginEnsureSettingsEntry(controller);
    });
}

%new
- (void)wxplugin_openHome {
    WXPresentPluginHomeFromViewController((UIViewController *)self);
}

%end

%ctor {
    @autoreleasepool {
        NSLog(@"[WXPlugin] V0.44 PATCH033 settings entry loaded");
    }
}
