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
runtime_header = (ROOT / 'WXRuntime.h').read_text(encoding='utf-8')

check('Legacy diagnostic controllers are no longer compiled',
      'WXSendTraceViewController.mm' not in sources and 'WXTagsViewController.mm' not in sources and
      not (ROOT / 'WXSendTraceViewController.mm').exists() and not (ROOT / 'WXSendTraceViewController.h').exists() and
      not (ROOT / 'WXTagsViewController.mm').exists() and not (ROOT / 'WXTagsViewController.h').exists())
check('Legacy read-only diagnostic entry points are removed from plugin UI',
      not any(term in contacts_ui + home_source for term in ('只读诊断', 'PATCH045', 'PATCH046', 'PATCH047', 'PATCH049',
          'startContactAvatar', 'contactRuntimeDiagnostics', 'runContactRuntimeDiagnostics', 'runMessageSendDiagnostics', 'WXSendTraceViewController', 'WXTagsViewController')))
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

check('PATCH046 exposes bounded read-only WeChat avatar/image pipeline ABI inventory',
      'contactAvatarImagePipelineDiagnostics' in runtime_header and
      'contactAvatarImagePipelineDiagnostics' in runtime_source and
      'PATCH046 头像图片加载接口只读枚举' in runtime_source and
      'WXTraceClassBelongsToWeChat(cls)' in runtime_source and
      'emittedClasses >= 100' in runtime_source and
      'perClass >= 24' in runtime_source and
      'method_getTypeEncoding(method)' in runtime_source and
      '不调用方法、不安装 Hook' in runtime_source and
      'PATCH046 头像图片加载接口枚举（只读）' in (ROOT / 'WXContactsViewController.mm').read_text(encoding='utf-8'))
check('PATCH046 inventory does not read runtime values or media contents',
      '不读取头像 URL、参数值、联系人资料、图片内容、文件路径' in runtime_source and
      '不下载图片、不修改微信行为' in runtime_source)

check('PATCH047 declares bounded, separate avatar pipeline observation state',
      all(x in runtime_source for x in ('WXAvatar047Originals', 'WXAvatar047Counts', 'WXAvatar047MaxRecords = 400',
                                        'WXAvatar047MaxPerMethod = 60', 'WXAvatar047Active')))
check('PATCH047 uses class-and-selector original IMP keys and transparent typed forwarding',
      all(x in runtime_source for x in ('WXAvatar047Key(Class cls, SEL selector)',
                                        'WXAvatar047OriginalFor(id receiver, SEL selector)',
                                        'WXAvatar047Void0', 'WXAvatar047Void1', 'WXAvatar047Void2', 'WXAvatar047Void3',
                                        'method_setImplementation(target, wrapper)', 'class_addMethod(cls, selector, wrapper, encoding)')))
check('PATCH047 observes selected real avatar view and downloader callbacks with exact ABI checks',
      all(x in runtime_source for x in ('MMHeadImageView', 'ImageDidLoad:Url:', 'ImageDidFail:',
                                        'setHeadImageByName:', 'MMHeadImageDownloader', 'HeadImgDownloaderByUrl',
                                        'MMHDHeadImgDownloader', 'onDownloadComplete:request:path:',
                                        'method_getNumberOfArguments(target) != argumentTypes.count + 2')))
check('PATCH047 has start/stop report UI actions',
      all(x in runtime_source for x in ('startContactAvatarPipelineTrace047', 'stopContactAvatarPipelineTrace047AndReport',
                                        'WXPlugin PATCH047 头像原生加载链路自然调用观察')) and
      all(x in runtime_header for x in ('startContactAvatarPipelineTrace047', 'stopContactAvatarPipelineTrace047AndReport')) and
      all(x in (ROOT / 'WXContactsViewController.mm').read_text(encoding='utf-8') for x in
          ('开始头像原生加载链路观察（PATCH047，只读）', '停止并复制头像链路报告（PATCH047）')))
check('PATCH047 records only metadata and does not inspect argument values or invoke target methods',
      '参数对象类型=[%@]' in runtime_source and
      '不读取/记录头像 URL、联系人用户名、昵称、备注、对象参数值' in runtime_source and
      '不主动调用目标方法，不下载图片，不修改微信行为' in runtime_source)


check('PATCH049 declares a separate bounded avatar-cache observer',
      all(x in runtime_source for x in ('WXAvatar049Originals', 'WXAvatar049Counts', 'WXAvatar049MaxRecords = 240',
                                        'WXAvatar049MaxPerMethod = 80', 'WXAvatar049Active')))
check('PATCH049 observes only the two ABI-verified MMHeadImageCacher methods',
      all(x in runtime_source for x in ('MMHeadImageCacher', 'loadImageFromLocal:withCategory:isHD:',
                                        'saveUsrImgToLocal:withData:forCategory:isHD:forceReload:saveAsTemp:',
                                        'WXAvatar049LoadImageFromLocal', 'WXAvatar049SaveUsrImgToLocal',
                                        'method_getNumberOfArguments(target) != expectedArguments.count + 2',
                                        'WXSkipTypeQualifiers(expectedReturn.UTF8String)')) and
      all(x in runtime_header for x in ('startContactAvatarCacheTrace049', 'stopContactAvatarCacheTrace049AndReport')))
check('PATCH049 forwards cache arguments/results unchanged and records no parameter values',
      all(x in runtime_source for x in ('original)(receiver, selector, imageName, category, isHD)',
                                        'original)(receiver, selector, userName, imageData, category, isHD, forceReload, saveAsTemp)',
                                        '不读取/记录用户名、联系人资料、头像 URL、图片数据',
                                        '不主动调用接口、不下载图片、不修改微信行为')) and
      all(x in contacts_ui for x in ('开始头像缓存读写观察（PATCH049，只读）',
                                     '停止并复制缓存观察报告（PATCH049）')))

check('PATCH049 public start/stop methods are implemented with matching selectors',
      all(x in runtime_source for x in ('+ (NSString *)startContactAvatarCacheTrace049 {',
                                        '+ (NSString *)stopContactAvatarCacheTrace049AndReport {')) and
      'startContactAvatarCacheTrace048' not in runtime_source and
      'stopContactAvatarCacheTrace048AndReport' not in runtime_source)
check('PATCH049 records only cache return nil/class and BOOL outcome after transparent forwarding',
      all(x in runtime_source for x in ('WXAvatar047ObjectType(result)', '返回对象类型=%@',
                                        'result ? @"返回BOOL=YES" : @"返回BOOL=NO"',
                                        'return result;', '不读取/记录用户名、联系人资料、头像 URL、图片数据')) and
      '返回对象是否为nil及对象Class' in runtime_source and
      '不含参数值或媒体内容' in runtime_source)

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

print('WXPlugin static source verification')
print('-----------------------------------')
for name, passed, detail in checks:
    print(f"[{'PASS' if passed else 'FAIL'}] {name}" + (f' — {detail}' if detail else ''))
print(f'\nResult: {len(checks) - len(errors)}/{len(checks)} checks passed')
print('Note: no Objective-C/Logos compilation, linking, signing, injection, or runtime test is performed.')
sys.exit(1 if errors else 0)
