#import "WXNativeSendProbe.h"
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

static const char *WXNPType(const char *t) {
    if (!t) return "";
    while (*t=='r'||*t=='n'||*t=='N'||*t=='o'||*t=='O'||*t=='R'||*t=='V') t++;
    return t;
}
static NSString *WXNPMethod(Class c, BOOL isClass, NSString *name) {
    if (!c) return [NSString stringWithFormat:@"%@：类未加载", name];
    Method m = isClass ? class_getClassMethod(c, NSSelectorFromString(name)) : class_getInstanceMethod(c, NSSelectorFromString(name));
    if (!m) return [NSString stringWithFormat:@"%@：未找到", name];
    return [NSString stringWithFormat:@"%@：%s；参数总数=%u", name, method_getTypeEncoding(m) ?: "(null)", method_getNumberOfArguments(m)];
}
@implementation WXNativeSendProbe
+ (NSString *)readOnlyReport {
    NSMutableArray *out = [NSMutableArray array];
    @try {
        Class sc = objc_getClass("MMServiceCenter");
        [out addObject:[NSString stringWithFormat:@"MMServiceCenter：%@", sc ? @"已加载" : @"未加载"]];
        SEL ds = sel_registerName("defaultCenter");
        Method dm = sc ? class_getClassMethod(sc, ds) : NULL;
        id center = nil;
        if (dm) {
            NSMethodSignature *sig = [(id)sc methodSignatureForSelector:ds];
            BOOL ok = sig && sig.numberOfArguments == 2 && *WXNPType(sig.methodReturnType) == '@';
            [out addObject:[NSString stringWithFormat:@"defaultCenter：%@；%s", ok ? @"ABI符合" : @"签名不符", method_getTypeEncoding(dm) ?: ""]];
            if (ok) center = ((id (*)(id, SEL))objc_msgSend)((id)sc, ds);
        } else [out addObject:@"defaultCenter：未找到"];
        [out addObject:[NSString stringWithFormat:@"center实例：%@", center ? NSStringFromClass([center class]) : @"nil"]];
        Class mc = objc_getClass("CMessageMgr");
        [out addObject:[NSString stringWithFormat:@"CMessageMgr：%@", mc ? @"已加载" : @"未加载"]];
        [out addObject:WXNPMethod(mc, NO, @"AddMsg:MsgWrap:")];
        SEL gs = sel_registerName("getService:");
        Method gm = center ? class_getInstanceMethod([center class], gs) : NULL;
        id mgr = nil;
        if (gm) {
            NSMethodSignature *sig = [center methodSignatureForSelector:gs];
            BOOL ok = sig && sig.numberOfArguments == 3 && *WXNPType(sig.methodReturnType) == '@' && *WXNPType([sig getArgumentTypeAtIndex:2]) == '#';
            [out addObject:[NSString stringWithFormat:@"getService:：%@；%s", ok ? @"ABI符合" : @"签名不符", method_getTypeEncoding(gm) ?: ""]];
            if (ok && mc) mgr = ((id (*)(id, SEL, Class))objc_msgSend)(center, gs, mc);
        } else [out addObject:@"getService:：未找到或 center=nil"];
        [out addObject:[NSString stringWithFormat:@"CMessageMgr服务实例：%@", mgr ? NSStringFromClass([mgr class]) : @"nil"]];
        Class wc = objc_getClass("CMessageWrap");
        [out addObject:[NSString stringWithFormat:@"CMessageWrap：%@", wc ? @"已加载" : @"未加载"]];
        [out addObject:WXNPMethod(wc, NO, @"initWithMsgType:")];
        for (NSString *n in @[@"setM_nsFromUsr:", @"setM_nsContent:", @"setM_nsToUsr:", @"setM_uiMesLocalID:", @"setM_uiCreateTime:", @"setM_uiStatus:"]) [out addObject:WXNPMethod(wc, NO, n)];
    } @catch (NSException *e) {
        [out addObject:[NSString stringWithFormat:@"诊断异常：%@", e.reason ?: @"未知"]];
    }
    return [NSString stringWithFormat:@"PATCH067 原生发送接口定向只读探测\n仅查询指定类/方法；只调用 defaultCenter 与 getService: 解析服务对象。不创建消息对象、不调用 AddMsg/setter、不发送、不全局枚举、不安装 Hook。\n\n%@", [out componentsJoinedByString:@"\n"]];
}
@end
