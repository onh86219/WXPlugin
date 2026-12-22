#import "WXNativeTextSendTest.h"
#import <objc/runtime.h>
#import <objc/message.h>
#include <stdint.h>
#include <time.h>
#include <stdlib.h>

static NSString * const WXNativeTextSendErrorDomain = @"com.wxplugin.native-text-send-test";

static NSError *WXNativeTextSendError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:WXNativeTextSendErrorDomain code:code
                            userInfo:@{NSLocalizedDescriptionKey: message ?: @"原生文字发送测试未执行。"}];
}

static const char *WXNativeTextSkipQualifiers(const char *type) {
    if (!type) return "";
    while (*type == 'r' || *type == 'n' || *type == 'N' ||
           *type == 'o' || *type == 'O' || *type == 'R' || *type == 'V') type++;
    return type;
}

/// Read ABI from the Objective-C runtime Method metadata itself.
/// NSMethodSignature can be synthesized/overridden by a proxy; the Method encoding
/// is the authoritative declaration used here for the target class/instance.
static BOOL WXNativeTextMethodMatches(id target, SEL selector,
                                      char returnCode, NSArray<NSString *> *argumentCodes,
                                      NSString **diagnostic) {
    if (diagnostic) *diagnostic = nil;
    if (!target || !selector) {
        if (diagnostic) *diagnostic = @"target 或 selector 为空";
        return NO;
    }
    Class runtimeClass = object_getClass(target);
    Method method = runtimeClass ? class_getInstanceMethod(runtimeClass, selector) : NULL;
    if (!method) {
        if (diagnostic) *diagnostic = [NSString stringWithFormat:@"%@ 未找到方法 %@",
            runtimeClass ? NSStringFromClass(runtimeClass) : @"未知运行时类",
            NSStringFromSelector(selector)];
        return NO;
    }
    unsigned int argumentCount = method_getNumberOfArguments(method);
    const char *encoding = method_getTypeEncoding(method);
    char *returnType = method_copyReturnType(method);
    BOOL matches = (argumentCount == argumentCodes.count + 2 &&
                    returnType &&
                    *WXNativeTextSkipQualifiers(returnType) == returnCode);
    NSMutableArray<NSString *> *actualArguments = [NSMutableArray array];
    for (unsigned int index = 2; index < argumentCount; index++) {
        char *actualType = method_copyArgumentType(method, index);
        [actualArguments addObject:actualType ? [NSString stringWithUTF8String:actualType] : @"(null)"];
        NSUInteger expectedIndex = index - 2;
        if (expectedIndex >= argumentCodes.count ||
            !actualType ||
            *WXNativeTextSkipQualifiers(actualType) !=
                *WXNativeTextSkipQualifiers(argumentCodes[expectedIndex].UTF8String)) {
            matches = NO;
        }
        if (actualType) free(actualType);
    }
    if (argumentCount != argumentCodes.count + 2) matches = NO;
    if (diagnostic) {
        *diagnostic = [NSString stringWithFormat:
            @"类=%@；selector=%@；encoding=%s；参数总数=%u；返回类型=%s；显式参数=%@；期望返回=%c、显式参数=%@",
            NSStringFromClass(runtimeClass), NSStringFromSelector(selector),
            encoding ?: "(null)", argumentCount, returnType ?: "(null)",
            [actualArguments componentsJoinedByString:@", "],
            returnCode, argumentCodes];
    }
    if (returnType) free(returnType);
    return matches;
}

@implementation WXNativeTextSendTest

+ (BOOL)sendText:(NSString *)messageText
      toUserName:(NSString *)userName
           error:(NSError **)error {
    if (!NSThread.isMainThread) {
        if (error) *error = WXNativeTextSendError(1, @"原生文字发送测试必须从微信主线程发起；未执行调用。");
        return NO;
    }
    if (![messageText isKindOfClass:NSString.class] || messageText.length == 0 ||
        messageText.length > 20000 ||
        ![userName isKindOfClass:NSString.class] ||
        [userName stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length == 0 ||
        userName.length > 256) {
        if (error) *error = WXNativeTextSendError(2, @"接收者用户名或文字内容无效；未执行调用。");
        return NO;
    }

    NSString *recipient = [userName stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    BOOL addMsgCallEntered = NO;
    @try {
        // PATCH067 proved this exact service route on the target WeChat runtime:
        // MMServiceCenter +defaultCenter -> MMContext instance -> -getService:.
        Class serviceCenterClass = objc_getClass("MMServiceCenter");
        SEL defaultCenterSelector = sel_registerName("defaultCenter");
        if (!serviceCenterClass ||
            !WXNativeTextMethodMatches((id)serviceCenterClass, defaultCenterSelector, '@', @[], nil)) {
            if (error) *error = WXNativeTextSendError(3, @"MMServiceCenter/defaultCenter ABI 不可用；未执行发送。");
            return NO;
        }
        id center = ((id (*)(id, SEL))objc_msgSend)((id)serviceCenterClass, defaultCenterSelector);
        if (!center) {
            if (error) *error = WXNativeTextSendError(4, @"微信原生服务中心返回 nil；未执行发送。");
            return NO;
        }

        SEL getServiceSelector = sel_registerName("getService:");
        if (!WXNativeTextMethodMatches(center, getServiceSelector, '@', @[@"#"], nil)) {
            if (error) *error = WXNativeTextSendError(5, @"微信 getService: ABI 不匹配；未执行发送。");
            return NO;
        }

        Class messageManagerClass = objc_getClass("CMessageMgr");
        Class contactManagerClass = objc_getClass("CContactMgr");
        Class messageWrapClass = objc_getClass("CMessageWrap");
        if (!messageManagerClass || !contactManagerClass || !messageWrapClass) {
            if (error) *error = WXNativeTextSendError(6, @"CMessageMgr、CContactMgr 或 CMessageWrap 尚未加载；未执行发送。");
            return NO;
        }

        id messageManager = ((id (*)(id, SEL, Class))objc_msgSend)(center, getServiceSelector, messageManagerClass);
        id contactManager = ((id (*)(id, SEL, Class))objc_msgSend)(center, getServiceSelector, contactManagerClass);
        if (!messageManager || ![messageManager isKindOfClass:messageManagerClass] ||
            !contactManager || ![contactManager isKindOfClass:contactManagerClass]) {
            if (error) *error = WXNativeTextSendError(7, @"未能取得正确的 CMessageMgr/CContactMgr 实例；未执行发送。");
            return NO;
        }

        // Use WeChat's own self-contact record for m_nsFromUsr; do not depend on Mikoto's getLocalUsrName: helper.
        SEL selfContactSelector = sel_registerName("getSelfContact");
        if (!WXNativeTextMethodMatches(contactManager, selfContactSelector, '@', @[], nil)) {
            if (error) *error = WXNativeTextSendError(8, @"CContactMgr getSelfContact 方法或 ABI 不可用；未执行发送。");
            return NO;
        }
        id selfContact = ((id (*)(id, SEL))objc_msgSend)(contactManager, selfContactSelector);
        SEL userNameSelector = sel_registerName("userName");
        if (!selfContact ||
            !WXNativeTextMethodMatches(selfContact, userNameSelector, '@', @[], nil)) {
            if (error) *error = WXNativeTextSendError(9, @"微信当前账号联系人对象或 userName getter 不可用；未执行发送。");
            return NO;
        }
        id selfUserNameValue = ((id (*)(id, SEL))objc_msgSend)(selfContact, userNameSelector);
        if (![selfUserNameValue isKindOfClass:NSString.class] ||
            [(NSString *)selfUserNameValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length == 0) {
            if (error) *error = WXNativeTextSendError(10, @"无法从微信当前账号联系人记录取得有效发送者用户名；未执行发送。");
            return NO;
        }
        NSString *sender = (NSString *)selfUserNameValue;

        // alloc is a class method; initWithMsgType: and the setters are instance methods.
        SEL allocSelector = sel_registerName("alloc");
        if (!WXNativeTextMethodMatches((id)messageWrapClass, allocSelector, '@', @[], nil)) {
            if (error) *error = WXNativeTextSendError(11, @"CMessageWrap alloc ABI 不匹配；未执行发送。");
            return NO;
        }
        id allocatedWrap = ((id (*)(id, SEL))objc_msgSend)((id)messageWrapClass, allocSelector);
        if (!allocatedWrap) {
            if (error) *error = WXNativeTextSendError(12, @"CMessageWrap alloc 返回 nil；未执行发送。");
            return NO;
        }

        // Confirmed target ABI: CMessageWrap -initWithMsgType: => @24@0:8q16.
        SEL initSelector = sel_registerName("initWithMsgType:");
        NSString *initABIDiagnostic = nil;
        if (!WXNativeTextMethodMatches(allocatedWrap, initSelector, '@', @[@"q"], &initABIDiagnostic)) {
            if (error) *error = WXNativeTextSendError(13,
                [NSString stringWithFormat:@"CMessageWrap initWithMsgType: ABI 不匹配；未执行发送。\n运行时方法元数据：%@", initABIDiagnostic ?: @"无法读取"]);
            return NO;
        }

        // Confirmed PATCH067 signatures: object setters are v24@0:8@16;
        // numeric setters are v20@0:8I16; AddMsg is v32@0:8@16@24.
        NSArray<NSString *> *objectSetters = @[@"setM_nsFromUsr:", @"setM_nsContent:", @"setM_nsToUsr:"];
        for (NSString *name in objectSetters) {
            if (!WXNativeTextMethodMatches(allocatedWrap, NSSelectorFromString(name), 'v', @[@"@"], nil)) {
                if (error) *error = WXNativeTextSendError(14, [NSString stringWithFormat:@"%@ ABI 不匹配；未执行发送。", name]);
                return NO;
            }
        }
        NSArray<NSString *> *uintSetters = @[@"setM_uiMesLocalID:", @"setM_uiCreateTime:", @"setM_uiStatus:"];
        for (NSString *name in uintSetters) {
            if (!WXNativeTextMethodMatches(allocatedWrap, NSSelectorFromString(name), 'v', @[@"I"], nil)) {
                if (error) *error = WXNativeTextSendError(15, [NSString stringWithFormat:@"%@ ABI 不匹配；未执行发送。", name]);
                return NO;
            }
        }
        SEL addMsgSelector = sel_registerName("AddMsg:MsgWrap:");
        if (!WXNativeTextMethodMatches(messageManager, addMsgSelector, 'v', @[@"@", @"@"], nil)) {
            if (error) *error = WXNativeTextSendError(16, @"CMessageMgr AddMsg:MsgWrap: ABI 不匹配；未执行发送。");
            return NO;
        }

        // Text message type 1 matches the already verified PATCH066 text path.
        id wrap = ((id (*)(id, SEL, long long))objc_msgSend)(allocatedWrap, initSelector, 1LL);
        if (!wrap || ![wrap isKindOfClass:messageWrapClass]) {
            if (error) *error = WXNativeTextSendError(16, @"CMessageWrap initWithMsgType: 未返回有效消息对象；未执行发送。");
            return NO;
        }

        ((void (*)(id, SEL, id))objc_msgSend)(wrap, sel_registerName("setM_nsFromUsr:"), sender);
        ((void (*)(id, SEL, id))objc_msgSend)(wrap, sel_registerName("setM_nsContent:"), messageText);
        ((void (*)(id, SEL, id))objc_msgSend)(wrap, sel_registerName("setM_nsToUsr:"), recipient);

        // Exact one-shot parity with MikotoHelper's inspected construction path.
        // Its current helper sets local ID 11 and status 1. This is an experiment,
        // not yet a production-safe unique local-ID strategy for scheduled sends.
        ((void (*)(id, SEL, uint32_t))objc_msgSend)(wrap, sel_registerName("setM_uiMesLocalID:"), (uint32_t)11);
        time_t now = time(NULL);
        if (now <= 0 || (uint64_t)now > UINT32_MAX) {
            if (error) *error = WXNativeTextSendError(17, @"当前时间无法转换为微信消息时间字段；未执行发送。");
            return NO;
        }
        ((void (*)(id, SEL, uint32_t))objc_msgSend)(wrap, sel_registerName("setM_uiCreateTime:"), (uint32_t)now);
        ((void (*)(id, SEL, uint32_t))objc_msgSend)(wrap, sel_registerName("setM_uiStatus:"), (uint32_t)1);

        // Static ARM64 analysis of MikotoHelper +0x8EEA90 confirms:
        // x0=CMessageMgr, x1=AddMsg:MsgWrap:, x2=recipient username, x3=message wrap.
        addMsgCallEntered = YES;
        ((void (*)(id, SEL, id, id))objc_msgSend)(messageManager, addMsgSelector, recipient, wrap);
        return YES; // AddMsg is void; this is not server-delivery confirmation.
    } @catch (NSException *exception) {
        NSString *detail = addMsgCallEntered
            ? @"AddMsg:MsgWrap: 调用期间发生异常，消息是否已提交未知。先核对接收端，不要立即重试。"
            : [NSString stringWithFormat:@"原生发送准备阶段发生异常，未进入 AddMsg 调用：%@。", exception.reason ?: @"未知异常"];
        if (error) *error = WXNativeTextSendError(18, detail);
        return NO;
    }
}

@end
