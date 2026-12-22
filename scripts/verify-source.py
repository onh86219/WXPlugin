#!/usr/bin/env python3
"""Static packaging/source checks; does not compile Objective-C or Logos."""
from pathlib import Path
import plistlib
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
errors = []
checks = []

def check(name, condition, detail=''):
    checks.append((name, bool(condition), detail))
    if not condition:
        errors.append(name)

makefile = (ROOT / 'Makefile').read_text(encoding='utf-8')
match = re.search(r'^WXPlugin_FILES\s*=\s*(.+)$', makefile, re.M)
sources = match.group(1).split() if match else []
check('Makefile declares WXPlugin_FILES', bool(match))
check('Makefile source list has no duplicates', len(sources) == len(set(sources)), f'{len(sources)} entries')
check('All listed source files exist', bool(sources) and all((ROOT / s).is_file() for s in sources), f'{sum((ROOT / s).is_file() for s in sources)}/{len(sources)} exist')

missing_imports = []
for path in ROOT.glob('*'):
    if path.suffix not in {'.h', '.m', '.mm', '.xm'}:
        continue
    try:
        content = path.read_text(encoding='utf-8')
    except UnicodeDecodeError:
        continue
    for imported in re.findall(r'^\s*#\s*import\s+"([^"]+)"', content, re.M):
        if not (ROOT / imported).is_file():
            missing_imports.append(f'{path.name}: {imported}')
check('Quoted local imports resolve', not missing_imports, '; '.join(missing_imports[:8]))

try:
    with (ROOT / 'WXPlugin.plist').open('rb') as handle:
        filter_plist = plistlib.load(handle)
    bundles = filter_plist.get('Filter', {}).get('Bundles', [])
    plist_ok = isinstance(bundles, list) and len(bundles) == 1 and all(isinstance(x, str) and x for x in bundles)
except Exception as exc:
    plist_ok = False
    bundles = []
    check('WXPlugin.plist parses and contains one bundle filter', False, str(exc))
else:
    check('WXPlugin.plist parses and contains one bundle filter', plist_ok, ', '.join(bundles))

control = (ROOT / 'control').read_text(encoding='utf-8') if (ROOT / 'control').is_file() else ''
required_fields = ('Package:', 'Name:', 'Version:', 'Architecture:', 'Description:')
check('Debian control has required fields', all(re.search(rf'^{re.escape(field)}\s*\S', control, re.M) for field in required_fields))
arch_match = re.search(r'^Architecture:\s*(\S+)', control, re.M)
check('Debian package architecture matches ARM64 target', bool(arch_match and arch_match.group(1) == 'iphoneos-arm64' and re.search(r'^ARCHS\s*=\s*arm64\s*$', makefile, re.M)), arch_match.group(1) if arch_match else 'missing')
check('Theos tweak target and package filter filename align', bool(re.search(r'^TWEAK_NAME\s*=\s*WXPlugin\s*$', makefile, re.M) and (ROOT / 'WXPlugin.plist').is_file()))
check('Deployment target is explicitly iOS 15.0 or newer', bool(re.search(r'^TARGET\s*=\s*iphone:clang:[^:]+:15\.0\s*$', makefile, re.M)))
check('Build environment script exists and is executable', (ROOT / 'scripts/check-build-env.sh').is_file() and (ROOT / 'scripts/check-build-env.sh').stat().st_mode & 0o111)

# The build consumes the repository-root Tweak.xm. Guard against accidentally
# compiling an old diagnostic copy while a newer implementation sits in a subfolder.
tweak = (ROOT / 'Tweak.xm').read_text(encoding='utf-8')
check('Build entry is PATCH033 settings integration, not PATCH032 diagnostics',
      '%hook NewSettingViewController' in tweak and
      ('WXPresentPluginHomeFromViewController((UIViewController *)self)' in tweak or 'WXPresentPluginHomeFromViewController(self)' in tweak) and
      'WXDiagPoll' not in tweak and 'WXDiagBuildReport' not in tweak)
check('Settings entry action and home presenter are both wired',
      '%new' in tweak and 'wxplugin_openHome' in tweak and
      'WXPresentPluginHomeFromViewController' in tweak)
check('PATCH033 source is not stranded in wx_plugin_v1 subdirectory',
      (ROOT / 'wx_plugin_v1' / 'Tweak.xm').is_file() and
      (ROOT / 'wx_plugin_v1' / 'Tweak.xm').read_text(encoding='utf-8') == tweak)

runtime_source = (ROOT / 'WXRuntime.mm').read_text(encoding='utf-8')
contacts_source = (ROOT / 'WXContacts.mm').read_text(encoding='utf-8')
contacts_header = (ROOT / 'WXContacts.h').read_text(encoding='utf-8')
contacts_ui = (ROOT / 'WXContactsViewController.mm').read_text(encoding='utf-8')
home_source = (ROOT / 'WXPluginHomeViewController.mm').read_text(encoding='utf-8')
text_send_source = (ROOT / 'WXTextSendTest.mm').read_text(encoding='utf-8')
runtime_header = (ROOT / 'WXRuntime.h').read_text(encoding='utf-8')

check('Legacy diagnostic controllers are no longer compiled',
      'WXSendTraceViewController.mm' not in sources and 'WXTagsViewController.mm' not in sources and
      not (ROOT / 'WXSendTraceViewController.mm').exists() and not (ROOT / 'WXSendTraceViewController.h').exists() and
      not (ROOT / 'WXTagsViewController.mm').exists() and not (ROOT / 'WXTagsViewController.h').exists())
check('PATCH055 native avatar loading remains wired while temporary PATCH052-054 diagnostics are removed',
      'nativeAvatarViewForUserName:' in contacts_ui and
      'getContactHeadImageViewWithUsrName:headImgUrl:bAutoUpdate:bRoundCorner:' in contacts_ui and
      'addSubview:avatarView' in contacts_ui and 'avatarTag' in contacts_ui and
      not any(term in contacts_ui for term in ('PATCH052', 'PATCH053', 'PATCH054',
          'avatarRuntimeReadOnlyReport', 'validateNativeAvatarFactoryForFirstContact',
          'previewNativeAvatarForFirstContact', 'copyAvatarRuntimeReadOnlyReport')))

# PATCH060 deliberately removed runtime enumeration after the device-confirmed crash.
# Keep this assertion aligned with the safe static replacement, not the retired scan.
check('PATCH064 send-chain diagnostic inspects only two named class methods without invoking them',
      'PATCH065 微信文字发送链镜像定位诊断' in home_source and
      'objc_getClass' in home_source and 'class_getClassMethod' in home_source and
      'method_getImplementation' in home_source and 'method_getTypeEncoding' in home_source and
      'PJHelper' in home_source and 'PJDKHelper' in home_source and
      'sendMsgWithLocalText:WithToUserName:WithTime:' in home_source and
      'sendMsg:toContactUsrName:uiMsgType:' in home_source and
      all(term not in home_source for term in ('objc_getClassList', 'class_copyMethodList',
          'class_copyPropertyList', 'class_copyIvarList', 'objc_msgSend', 'NSInvocation',
          'method_invoke', 'method_setImplementation', 'MSHook', '[invocation invoke]')) and
      '不枚举全局类列表' in home_source and '不调用发送方法' in home_source and
      'UIPasteboard.generalPasteboard.string' in home_source)

check('PATCH065 resolves image path, base, and IMP-relative offset for only the two named methods',
      '#import <dlfcn.h>' in home_source and '#import <stdint.h>' in home_source and
      'dladdr((const void *)implementation, &imageInfo)' in home_source and
      'imageInfo.dli_fname' in home_source and 'imageInfo.dli_fbase' in home_source and
      'impAddress - baseAddress' in home_source and '镜像内偏移' in home_source and
      '符号名' in home_source and '未解析' in home_source and
      home_source.count('WXDescribeTargetClassMethod(') == 3 and
      all(term not in home_source for term in ('objc_getClassList', 'class_copyMethodList',
          'class_copyPropertyList', 'class_copyIvarList', 'objc_msgSend', 'NSInvocation',
          'method_invoke', 'method_setImplementation', 'MSHook', '[invocation invoke]')))

check('PATCH066 adds a one-shot PJDKHelper text-send test with exact runtime ABI validation',
      'WXTextSendTest.mm' in sources and
      'objc_getClass("PJDKHelper")' in text_send_source and
      'sendMsg:toContactUsrName:uiMsgType:' in text_send_source and
      'class_getClassMethod' in text_send_source and
      'numberOfArguments != 5' in text_send_source and
      'objc_msgSend' in text_send_source and
      '((void (*)(id, SEL, id, id, int))objc_msgSend)' in text_send_source and
      '下一步确认' in home_source and '发送一次' in home_source and
      '不代表服务器已确认送达' in home_source)

check('Runtime bridge contains only verified production service access methods',
      all(term not in runtime_source + runtime_header for term in ('WXTrace', 'WXAvatar', 'Diagnostics', 'Trace049', '只读枚举')) and
      all(term in runtime_source + runtime_header for term in ('serviceNamed:', 'invokeObject:')))
check('Contact model no longer carries retired runtime diagnostics',
      all(term not in contacts_source + contacts_header for term in ('contactRuntimeDiagnostics', 'contactAvatarRuntimeDiagnostics',
          'tagRuntimeDiagnostics', 'labelReadCapabilityDiagnostic', 'appendRuntimeSignaturesForObject')) and
      all(term in contacts_source + contacts_header for term in ('allContactUserNamesRaw', 'contactForUserName:', 'contactDisplayInfoForUserName:')))

tasks_header = (ROOT / 'WXTasks.h').read_text(encoding='utf-8')
tasks_source = (ROOT / 'WXTasks.mm').read_text(encoding='utf-8')
composer_source = (ROOT / 'WXTaskComposerViewController.mm').read_text(encoding='utf-8')
list_source = (ROOT / 'WXTaskListViewController.mm').read_text(encoding='utf-8')

check('PATCH041 adds required task names with backward-compatible archive fallback',
      'taskName' in tasks_header and 'forKey:@"taskName"' in tasks_source and
      '历史任务（请编辑名称）' in tasks_source and 'Task name is required' in tasks_source and
      'taskNameField' in composer_source and '1–60个字符' in composer_source)
check('PATCH041 supports editing scheduled/paused tasks while preserving task identity and revision',
      'initWithTaskStore:(WXTaskStore *)store editingTask:(WXTaskPlan *)task' in composer_source and
      'WXTaskPlan *task=self.editingTask ? [self.editingTask copy] : [WXTaskPlan new]' in composer_source and
      'task.state=WXTaskStateScheduled; task.enabled=YES' in composer_source and
      'initWithTaskStore:self.store editingTask:task' in list_source)
check('PATCH041 imports composer declaration and uses explicit weak list-controller capture',
      '#import "WXTaskComposerViewController.h"' in list_source and
      '__weak WXTaskListViewController *weakSelf=self;' in list_source)

check('PATCH041 supports immediate swipe-to-delete and explicit delete action',
      'trailingSwipeActionsConfigurationForRowAtIndexPath' in list_source and
      'deleteTaskWithIdentifier:task.identifier' in list_source and 'title:@"删除"' in list_source)
check('PATCH040 defines secure ordered text/image/file message items',
      all(x in tasks_header for x in ('WXTaskMessageItemTypeText', 'WXTaskMessageItemTypeImage', 'WXTaskMessageItemTypeFile', 'messageItems')) and
      all(x in tasks_source for x in ('@implementation WXTaskMessageItem', 'forKey:@"messageItems"', 'WXTaskMessageItem.class')))
check('PATCH040 preserves old archives with missing messageItems defaulting to empty',
      '_messageItems = [decodedMessageItems isKindOfClass:NSArray.class] ? decodedMessageItems : @[];' in tasks_source)
check('PATCH040 validates bounded ordered content and safe attachment names',
      all(x in tasks_source for x in ('count > 100', '20000', 'lastPathComponent', 'TaskAttachments')))
check('PATCH040 copies picker attachments into plugin-owned storage',
      all(x in tasks_header for x in ('importAttachmentAtURL:', 'URLForAttachmentNamed:')) and
      all(x in tasks_source for x in ('copyItemAtURL:', 'startAccessingSecurityScopedResource', '100ULL * 1024ULL * 1024ULL')))
check('PATCH040 composer supports multiline text, multiple images/files and reorder/delete',
      all(x in composer_source for x in ('UITextView', 'PHPickerViewController', 'selectionLimit=0', 'allowsMultipleSelection=YES',
                                         'moveMessageUp:', 'moveMessageDown:', 'deleteMessageItem:', 'editMessageItem:')))
check('PATCH040 composer saves content but explicitly does not send',
      'task.messageItems=self.messageItems.copy;' in composer_source and
      '不会自动发送消息' in composer_source)
check('PATCH040 task list summarizes mixed content counts',
      '内容 %lu 项（文字%lu/图片%lu/文件%lu）' in list_source)
check('PATCH040 uses iOS-compatible picker identifiers and explicit block capture types',
      'PhotosUI' in makefile and 'public.image' in composer_source and 'public.item' in composer_source and
      '__weak WXTaskComposerViewController *weakComposer' in composer_source and
      'WXTaskComposerViewController *strongComposer=weakComposer' in composer_source and
      'UTType.' not in composer_source and 'UniformTypeIdentifiers' not in makefile)
check('PATCH040 decodes message item type with explicit enum cast',
      '(WXTaskMessageItemType)[coder decodeIntegerForKey:@"type"]' in tasks_source)
check('PATCH040 source contains no accidental literal newline escapes in declarations',
      '\\n/// Ordered text/image/file content' not in tasks_header and
      'nil];\\n        NSArray *decodedMessageItems' not in tasks_source)

check('PATCH063 recovers interrupted Sending records once at process startup without retrying',
      'recoverInterruptedSendsAtDate:' in tasks_header and
      'recoverInterruptedSendsAtDate:NSDate.date' in tasks_source and
      'static BOOL recoveryAttempted = NO;' in tasks_source and
      'record.state = WXTaskSendRecordStateUncertain;' in tasks_source and
      '禁止自动重发' in tasks_source and
      'no messages were resent' in tasks_source)
check('PATCH063 task list surfaces uncertain/in-flight send records without changing task layout',
      'uncertainSendCount' in list_source and
      '发送结果待核实' in list_source and
      'WXTaskSendRecordStateUncertain' in list_source and
      'WXTaskSendRecordStateSending' in list_source)

probe_source = (ROOT / "WXNativeSendProbe.mm").read_text(encoding="utf-8")
native_send_source = (ROOT / "WXNativeTextSendTest.mm").read_text(encoding="utf-8")
check('PATCH067 native probe is compiled and targets only named classes/selectors',
      "WXNativeSendProbe.mm" in sources and
      all(x in probe_source for x in ('objc_getClass("MMServiceCenter")', 'objc_getClass("CMessageMgr")',
          'objc_getClass("CMessageWrap")', 'defaultCenter', 'getService:', 'AddMsg:MsgWrap:',
          'initWithMsgType:', 'setM_nsFromUsr:', 'setM_nsContent:', 'setM_nsToUsr:',
          'setM_uiMesLocalID:', 'setM_uiCreateTime:', 'setM_uiStatus:')) and
      "WXNativeSendProbe readOnlyReport" in home_source)
check('PATCH067 does not enumerate runtime classes or install hooks',
      all(x not in probe_source for x in ('objc_getClassList', 'class_copyMethodList',
          'class_copyPropertyList', 'MSHook', 'method_setImplementation')))


# Scope the "no invocation" rule to the PATCH070 metadata-only inspector.
# The surrounding PATCH067 report intentionally retains two previously verified
# service lookups (defaultCenter/getService:) via objc_msgSend.
patch070_inspector = probe_source.split('static NSString *WXNPDescribeMethod', 1)[-1].split('static NSString *WXNPMethod', 1)[0]
check('PATCH070 sender identity probe inspects only named selectors and never invokes them',
      '#import <dlfcn.h>' in probe_source and
      'WXNPDescribeMethod' in probe_source and
      'CContactMgr", @"getSelfContact", NO' in probe_source and
      'CContact", @"userName", NO' in probe_source and
      'PJHelper", @"getLocalUsrName:", YES' in probe_source and
      'PJHelper", @"getLocalUsrName:", NO' in probe_source and
      'PJDKHelper", @"getLocalUsrName:", YES' in probe_source and
      'PJDKHelper", @"getLocalUsrName:", NO' in probe_source and
      'PATCH070 发送者身份方法定向元数据（只读）' in probe_source and
      all(term not in patch070_inspector for term in
          ('objc_msgSend', 'method_invoke', 'NSInvocation', 'method_setImplementation', 'MSHook')) and
      all(term not in probe_source for term in
          ('objc_getClassList', 'class_copyMethodList', 'class_copyPropertyList',
           'method_invoke', 'NSInvocation', 'method_setImplementation', 'MSHook')));

check('PATCH072 adds a manual read-only current-account identity probe with runtime ABI gates',
      '+ (NSString *)senderIdentityReadOnlyReport' in probe_source and
      'getSelfContact' in probe_source and 'userName' in probe_source and
      'CContactMgr 实例运行时类' in probe_source and
      'selfContact 实例运行时类' in probe_source and
      'WXNativeTextSendTest' not in probe_source and
      'AddMsg:MsgWrap:' not in probe_source and
      'senderidentity' in home_source and 'copySenderIdentityReadOnlyReport' in home_source and
      '当前账号身份只读验证' in home_source);

check('PATCH068 native text sender is compiled and independent of PJDKHelper/Mikoto',
      'WXNativeTextSendTest.mm' in sources and
      'WXNativeTextSendTest.h' in (ROOT / 'WXNativeTextSendTest.mm').read_text(encoding='utf-8') and
      'objc_getClass("MMServiceCenter")' in native_send_source and
      'objc_getClass("CMessageMgr")' in native_send_source and
      'objc_getClass("CContactMgr")' in native_send_source and
      'getSelfContact' in native_send_source and
      'userName' in native_send_source and
      'objc_getClass("CMessageWrap")' in native_send_source and
      'initWithMsgType:' in native_send_source and
      'AddMsg:MsgWrap:' in native_send_source and
      'setM_nsFromUsr:' in native_send_source and
      'setM_nsContent:' in native_send_source and
      'setM_nsToUsr:' in native_send_source and
      'setM_uiMesLocalID:' in native_send_source and
      'setM_uiCreateTime:' in native_send_source and
      'setM_uiStatus:' in native_send_source and
      'PJDKHelper' not in native_send_source and
      'objc_getClass("PJDKHelper")' not in native_send_source and
      '#import "MikotoHelper' not in native_send_source)
check('PATCH068 validates native runtime ABIs before message submission',
      'WXNativeTextMethodMatches' in native_send_source and
      'class_getInstanceMethod(runtimeClass, selector)' in native_send_source and
      'method_getNumberOfArguments(method)' in native_send_source and
      'method_copyArgumentType(method, index)' in native_send_source and
      'method_copyReturnType(method)' in native_send_source and
      '运行时方法元数据：' in native_send_source and
      'AddMsg:MsgWrap: ABI 不匹配；未执行发送' in native_send_source and
      'CMessageWrap initWithMsgType: ABI 不匹配；未执行发送' in native_send_source and
      'WXNativeTextMethodMatches(allocatedWrap, initSelector' in native_send_source and
      'WXNativeTextMethodMatches(allocatedWrap, NSSelectorFromString(name)' in native_send_source)
check('PATCH068 native AddMsg path preserves the reverse-engineered recipient/wrap argument order',
      'messageManager, addMsgSelector, recipient, wrap' in native_send_source and
      'x2=recipient username, x3=message wrap' in native_send_source)
check('PATCH068 native text test is one-shot and distinguishes local return from delivery confirmation',
      'addMsgCallEntered = YES' in native_send_source and
      'return YES; // AddMsg is void; this is not server-delivery confirmation.' in native_send_source and
      '消息是否已提交未知' in native_send_source and
      '原生单条文字发送测试' in home_source and
      '原生发送一次' in home_source and
      '不代表服务器已确认送达' in home_source)
check('PATCH068 keeps the previously verified PATCH066 sender as a separate comparison path',
      'WXTextSendTest.mm' in sources and
      '单条文字发送测试（PATCH066 对照）' in home_source and
      'PJDKHelper' in (ROOT / 'WXTextSendTest.mm').read_text(encoding='utf-8'))

print('WXPlugin static source verification')
print('-----------------------------------')
for name, passed, detail in checks:
    print(f"[{'PASS' if passed else 'FAIL'}] {name}" + (f' — {detail}' if detail else ''))
print(f'\nResult: {len(checks) - len(errors)}/{len(checks)} checks passed')
print('Note: no Objective-C/Logos compilation, linking, signing, injection, or runtime test is performed.')
sys.exit(1 if errors else 0)

