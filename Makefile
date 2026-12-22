ARCHS = arm64
TARGET = iphone:clang:latest:15.0
INSTALL_TARGET_PROCESSES = WeChat

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = WXPlugin
WXPlugin_FILES = Tweak.xm WXPluginHomeViewController.mm WXTextSendTest.mm WXNativeSendProbe.mm WXNativeTextSendTest.mm WXRuntime.mm WXContacts.mm WXContactOps.mm WXBatchPlan.mm WXTags.mm WXScheduleEngine.mm WXTasks.mm WXTaskComposerViewController.mm WXTaskListViewController.mm WXContactsViewController.mm WXFriendAudit.mm WXLocalPreview.mm WXLocalChat.mm WXMessageOverride.mm
WXPlugin_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
WXPlugin_CCFLAGS = -std=c++17 -fobjc-arc
WXPlugin_FRAMEWORKS = UIKit Foundation PhotosUI

include $(THEOS_MAKE_PATH)/tweak.mk
