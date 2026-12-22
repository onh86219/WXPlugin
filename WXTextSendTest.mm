#import "WXTextSendTest.h"
#import <objc/runtime.h>
#import <objc/message.h>

static NSString * const WXTextSendTestErrorDomain = @"com.wxplugin.text-send-test";

static NSError *WXTextSendTestError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:WXTextSendTestErrorDomain code:code
                            userInfo:@{NSLocalizedDescriptionKey: message ?: @"文字发送入口调用失败。"}];
}

static const char *WXTextSendSkipQualifiers(const char *type) {
    if (!type) return "";
    while (*type == 'r' || *type == 'n' || *type == 'N' ||
           *type == 'o' || *type == 'O' || *type == 'R' || *type == 'V') type++;
    return type;
}

@implementation WXTextSendTest

+ (BOOL)sendText:(NSString *)messageText
      toUserName:(NSString *)userName
           error:(NSError **)error {
    if (!NSThread.isMainThread) {
        if (error) *error = WXTextSendTestError(1, @"文字发送测试必须从微信主线程发起；未执行调用。");
        return NO;
    }
    if (![messageText isKindOfClass:NSString.class] || messageText.length == 0 ||
        ![userName isKindOfClass:NSString.class] ||
        [userName stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length == 0) {
        if (error) *error = WXTextSendTestError(2, @"接收者用户名和文字内容必须是有效的非空字符串。");
        return NO;
    }

    Class helperClass = objc_getClass("PJDKHelper");
    SEL selector = sel_registerName("sendMsg:toContactUsrName:uiMsgType:");
    Method method = helperClass ? class_getClassMethod(helperClass, selector) : NULL;
    if (!helperClass || !method || ![(id)helperClass respondsToSelector:selector]) {
        if (error) *error = WXTextSendTestError(3, @"PJDKHelper 文字发送类方法当前不可用；未执行发送调用。");
        return NO;
    }

    NSMethodSignature *signature = [(id)helperClass methodSignatureForSelector:selector];
    if (!signature || signature.numberOfArguments != 5 ||
        *WXTextSendSkipQualifiers(signature.methodReturnType) != 'v' ||
        *WXTextSendSkipQualifiers([signature getArgumentTypeAtIndex:2]) != '@' ||
        *WXTextSendSkipQualifiers([signature getArgumentTypeAtIndex:3]) != '@' ||
        *WXTextSendSkipQualifiers([signature getArgumentTypeAtIndex:4]) != 'i') {
        if (error) *error = WXTextSendTestError(4, @"PJDKHelper 发送方法的运行时参数类型与已验证 ABI 不一致；为安全起见未调用。");
        return NO;
    }

    NSString *normalizedUserName = [userName stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    @try {
        // Confirmed runtime ABI: v36@0:8@16@24i32.
        // Existing MikotoHelper call sites pass uiMsgType=1 for the text path.
        ((void (*)(id, SEL, id, id, int))objc_msgSend)(
            (id)helperClass, selector, messageText, normalizedUserName, 1);
        return YES; // Local void-method invocation only; not server-delivery confirmation.
    } @catch (NSException *exception) {
        if (error) *error = WXTextSendTestError(5,
            [NSString stringWithFormat:@"PJDKHelper 调用抛出异常：%@", exception.reason ?: @"未知异常"]);
        return NO;
    }
}

@end
