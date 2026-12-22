#import "WXNativeSendProbe.h"
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>
#include <stdint.h>
#include <stdlib.h>

static const char *WXNPType(const char *t) {
    if (!t) return "";
    while (*t=='r'||*t=='n'||*t=='N'||*t=='o'||*t=='O'||*t=='R'||*t=='V') t++;
    return t;
}
static NSString *WXNPDescribeMethod(NSString *className, NSString *selectorName, BOOL classMethod) {
    Class targetClass = objc_getClass(className.UTF8String);
    if (!targetClass) {
        return [NSString stringWithFormat:@"%@ %@ %@：类未加载",
            className, classMethod ? @"+（类方法）" : @"-（实例方法）", selectorName];
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = classMethod
        ? class_getClassMethod(targetClass, selector)
        : class_getInstanceMethod(targetClass, selector);
    if (!method) {
        return [NSString stringWithFormat:@"%@ %@ %@：未找到（只检查指定类/selector；未枚举方法）",
            className, classMethod ? @"+（类方法）" : @"-（实例方法）", selectorName];
    }
    const char *encoding = method_getTypeEncoding(method);
    unsigned int count = method_getNumberOfArguments(method);
    char *returnType = method_copyReturnType(method);
    NSMutableArray<NSString *> *arguments = [NSMutableArray array];
    for (unsigned int index = 2; index < count; index++) {
        char *type = method_copyArgumentType(method, index);
        [arguments addObject:type ? [NSString stringWithUTF8String:type] : @"(null)"];
        if (type) free(type);
    }
    IMP implementation = method_getImplementation(method);
    Dl_info imageInfo = {0};
    BOOL resolved = dladdr((const void *)implementation, &imageInfo) != 0;
    NSString *imagePath = resolved && imageInfo.dli_fname
        ? [NSString stringWithUTF8String:imageInfo.dli_fname] : @"未解析";
    NSString *imageOffset = @"未解析";
    if (resolved && imageInfo.dli_fbase) {
        uintptr_t base = (uintptr_t)imageInfo.dli_fbase;
        uintptr_t address = (uintptr_t)implementation;
        if (address >= base) imageOffset = [NSString stringWithFormat:@"0x%llx",
            (unsigned long long)(address - base)];
    }
    NSString *result = [NSString stringWithFormat:
        @"%@ %@ %@\n  Type Encoding：%s\n  参数总数（含 self/_cmd）：%u\n  返回类型：%s\n  显式参数：%@\n  IMP：%p\n  镜像：%@\n  镜像内偏移：%@",
        className, classMethod ? @"+（类方法）" : @"-（实例方法）", selectorName,
        encoding ?: "(null)", count, returnType ?: "(null)",
        [arguments componentsJoinedByString:@", "], (void *)implementation,
        imagePath, imageOffset];
    if (returnType) free(returnType);
    return result;
}
static NSString *WXNPMethod(Class c, BOOL isClass, NSString *name) {
    if (!c) return [NSString stringWithFormat:@"%@：类未加载", name];
    Method method = isClass
        ? class_getClassMethod(c, NSSelectorFromString(name))
        : class_getInstanceMethod(c, NSSelectorFromString(name));
    if (!method) return [NSString stringWithFormat:@"%@：未找到", name];
    return [NSString stringWithFormat:@"%@：%s；参数总数=%u",
        name, method_getTypeEncoding(method) ?: "(null)", method_getNumberOfArguments(method)];
}


+ (NSString *)senderIdentityReadOnlyReport {
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    @try {
        Class centerClass = objc_getClass("MMServiceCenter");
        SEL defaultSelector = sel_registerName("defaultCenter");
        Method defaultMethod = centerClass ? class_getClassMethod(centerClass, defaultSelector) : NULL;
        if (!defaultMethod || method_getNumberOfArguments(defaultMethod) != 2 ||
            *WXNPType(method_copyReturnType(defaultMethod)) != '@') {
            [out addObject:@"MMServiceCenter +defaultCenter：方法或 ABI 不符合；未调用。"];
            return [NSString stringWithFormat:@"WXPlugin PATCH072 当前账号身份只读验证\\n%@", [out componentsJoinedByString:@"\\n"]];
        }
        id center = ((id (*)(id, SEL))objc_msgSend)((id)centerClass, defaultSelector);
        if (!center) {
            [out addObject:@"defaultCenter 返回 nil；未继续。"];
            return [NSString stringWithFormat:@"WXPlugin PATCH072 当前账号身份只读验证\\n%@", [out componentsJoinedByString:@"\\n"]];
        }
        SEL serviceSelector = sel_registerName("getService:");
        Class centerRuntimeClass = object_getClass(center);
        Method serviceMethod = class_getInstanceMethod(centerRuntimeClass, serviceSelector);
        char *serviceReturn = serviceMethod ? method_copyReturnType(serviceMethod) : NULL;
        char *serviceArg = serviceMethod ? method_copyArgumentType(serviceMethod, 2) : NULL;
        BOOL serviceABI = serviceMethod && method_getNumberOfArguments(serviceMethod) == 3 &&
            serviceReturn && *WXNPType(serviceReturn) == '@' &&
            serviceArg && *WXNPType(serviceArg) == '#';
        if (serviceReturn) free(serviceReturn);
        if (serviceArg) free(serviceArg);
        if (!serviceABI) {
            [out addObject:@"MMContext -getService:：运行时 ABI 不符合；未调用。"];
            return [NSString stringWithFormat:@"WXPlugin PATCH072 当前账号身份只读验证\\n%@", [out componentsJoinedByString:@"\\n"]];
        }
        Class contactManagerClass = objc_getClass("CContactMgr");
        if (!contactManagerClass) {
            [out addObject:@"CContactMgr 类未加载；未继续。"];
            return [NSString stringWithFormat:@"WXPlugin PATCH072 当前账号身份只读验证\\n%@", [out componentsJoinedByString:@"\\n"]];
        }
        id contactManager = ((id (*)(id, SEL, Class))objc_msgSend)(center, serviceSelector, contactManagerClass);
        if (!contactManager || ![contactManager isKindOfClass:contactManagerClass]) {
            [out addObject:@"getService:CContactMgr 未返回有效服务实例；未继续。"];
            return [NSString stringWithFormat:@"WXPlugin PATCH072 当前账号身份只读验证\\n%@", [out componentsJoinedByString:@"\\n"]];
        }
        SEL selfSelector = sel_registerName("getSelfContact");
        Class managerRuntimeClass = object_getClass(contactManager);
        Method selfMethod = class_getInstanceMethod(managerRuntimeClass, selfSelector);
        char *selfReturn = selfMethod ? method_copyReturnType(selfMethod) : NULL;
        BOOL selfABI = selfMethod && method_getNumberOfArguments(selfMethod) == 2 &&
            selfReturn && *WXNPType(selfReturn) == '@';
        NSString *managerName = NSStringFromClass(managerRuntimeClass);
        NSString *selfEncoding = selfMethod && method_getTypeEncoding(selfMethod)
            ? [NSString stringWithUTF8String:method_getTypeEncoding(selfMethod)] : @"未找到";
        if (selfReturn) free(selfReturn);
        [out addObject:[NSString stringWithFormat:@"CContactMgr 实例运行时类：%@", managerName]];
        [out addObject:[NSString stringWithFormat:@"-getSelfContact：%@；encoding=%@", selfABI ? @"ABI 符合，准备只读调用" : @"方法/ABI 不符合，未调用", selfEncoding]];
        if (!selfABI) return [NSString stringWithFormat:@"WXPlugin PATCH072 当前账号身份只读验证\\n%@", [out componentsJoinedByString:@"\\n"]];
        id selfContact = ((id (*)(id, SEL))objc_msgSend)(contactManager, selfSelector);
        if (!selfContact) {
            [out addObject:@"getSelfContact 返回 nil；未继续。"];
            return [NSString stringWithFormat:@"WXPlugin PATCH072 当前账号身份只读验证\\n%@", [out componentsJoinedByString:@"\\n"]];
        }
        Class contactRuntimeClass = object_getClass(selfContact);
        SEL userNameSelector = sel_registerName("userName");
        Method userNameMethod = class_getInstanceMethod(contactRuntimeClass, userNameSelector);
        char *userNameReturn = userNameMethod ? method_copyReturnType(userNameMethod) : NULL;
        BOOL userNameABI = userNameMethod && method_getNumberOfArguments(userNameMethod) == 2 &&
            userNameReturn && *WXNPType(userNameReturn) == '@';
        NSString *userNameEncoding = userNameMethod && method_getTypeEncoding(userNameMethod)
            ? [NSString stringWithUTF8String:method_getTypeEncoding(userNameMethod)] : @"未找到";
        if (userNameReturn) free(userNameReturn);
        [out addObject:[NSString stringWithFormat:@"selfContact 实例运行时类：%@", NSStringFromClass(contactRuntimeClass)]];
        [out addObject:[NSString stringWithFormat:@"-userName：%@；encoding=%@", userNameABI ? @"ABI 符合，准备只读调用" : @"方法/ABI 不符合，未调用", userNameEncoding]];
        if (!userNameABI) return [NSString stringWithFormat:@"WXPlugin PATCH072 当前账号身份只读验证\\n%@", [out componentsJoinedByString:@"\\n"]];
        id value = ((id (*)(id, SEL))objc_msgSend)(selfContact, userNameSelector);
        if (![value isKindOfClass:NSString.class] ||
            [(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length == 0) {
            [out addObject:@"userName 返回值不是有效非空 NSString；身份未确认。"];
        } else {
            [out addObject:[NSString stringWithFormat:@"当前账号内部 userName：%@", value]];
            [out addObject:@"结论：已从微信 CContactMgr 当前账号联系人对象读取到非空 userName；本测试未创建消息对象、未调用 setter/AddMsg、未发送消息。"];
        }
    } @catch (NSException *exception) {
        [out addObject:[NSString stringWithFormat:@"只读身份验证异常：%@；未执行发送。", exception.reason ?: @"未知异常"]];
    }
    return [NSString stringWithFormat:@"WXPlugin PATCH072 当前账号身份只读验证\\n仅调用已通过运行时 ABI 检查的 defaultCenter、getService:、getSelfContact、userName；不创建消息、不调用 AddMsg、不读取聊天内容、不安装 Hook。\\n\\n%@", [out componentsJoinedByString:@"\\n"]];
}

@implementation WXNativeSendProbe
+ (NSString *)readOnlyReport {
    NSMutableArray *out = [NSMutableArray array];
    @try {
        // PATCH070: inspect only exact sender-identity candidates; metadata only.
        [out addObject:@"\nPATCH070 发送者身份方法定向元数据（只读）"];
        [out addObject:WXNPDescribeMethod(@"CContactMgr", @"getSelfContact", NO)];
        [out addObject:WXNPDescribeMethod(@"CContact", @"userName", NO)];
        [out addObject:WXNPDescribeMethod(@"PJHelper", @"getLocalUsrName:", YES)];
        [out addObject:WXNPDescribeMethod(@"PJHelper", @"getLocalUsrName:", NO)];
        [out addObject:WXNPDescribeMethod(@"PJDKHelper", @"getLocalUsrName:", YES)];
        [out addObject:WXNPDescribeMethod(@"PJDKHelper", @"getLocalUsrName:", NO)];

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
    return [NSString stringWithFormat:@"PATCH070 原生发送接口及发送者身份定向只读探测\n仅查询指定类/方法；只调用 defaultCenter 与 getService: 解析服务对象。不创建消息对象、不调用 AddMsg/setter；PATCH070 只读取指定类/selector 的 Method 元数据和 IMP 镜像信息，不调用 getSelfContact/getLocalUsrName，不发送、不全局枚举、不安装 Hook。\n\n%@", [out componentsJoinedByString:@"\n"]];
}
@end
