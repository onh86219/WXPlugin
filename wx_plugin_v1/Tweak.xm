#import <UIKit/UIKit.h>
#import "WXPluginHomeViewController.h"

%ctor {
    @autoreleasepool {
        // No WeChat 8.0.81 Settings-page controller/selector has been verified.
        // Do not install a speculative Logos hook or present UI at process launch.
        // The exported bridge below the home controller is callable only after a
        // separately verified, explicit host action is integrated.
        NSLog(@"[WXPlugin] loaded; entry status: WeChat Settings hook NOT integrated; "
              @"explicit home presenter bridge exists but has no verified host caller");
    }
}
