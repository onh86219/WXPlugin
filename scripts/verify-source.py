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

trace_source = (ROOT / 'WXSendTraceViewController.mm').read_text(encoding='utf-8') if (ROOT / 'WXSendTraceViewController.mm').is_file() else ''
runtime_source = (ROOT / 'WXRuntime.mm').read_text(encoding='utf-8')
check('PATCH038 trace controller is included in build', 'WXSendTraceViewController.mm' in sources and bool(trace_source))
check('PATCH039 exposes five direct/forward trace scenarios', all(x in trace_source for x in ('开始采集文字', '开始采集图片', '开始采集文件', '开始采集转发图片', '开始采集转发文件', '停止采集', '复制诊断报告')))
check('PATCH038 runtime has bounded typed wrappers', all(x in runtime_source for x in ('WXTraceObj3', 'WXTraceVoid3', 'WXTraceMaxHooks', 'WXTraceMaxRecords', 'method_setImplementation')))
check('PATCH038 filters classes to WeChat app image and metadata-only recording', 'WXTraceClassBelongsToWeChat' in runtime_source and 'WXTraceObjectType' in runtime_source and 'description]' not in runtime_source)
check('PATCH038 prioritizes message/send classes over storage classes', 'WXTraceClassPriority' in runtime_source and 'WXTraceMethodPriority' in runtime_source and 'sortUsingComparator' in runtime_source and 'storage' in runtime_source.lower() and 'lsm' in runtime_source.lower())
check('PATCH038 prevents one hot method from filling the report', 'WXTraceMaxRecordsPerMethod' in runtime_source and 'WXTraceMethodCounts' in runtime_source and 'WXTraceSuppressedRecords' in runtime_source)

check('PATCH039 supports five trace stages and labels', 'stage > 5' in runtime_source and '转发图片' in runtime_source and '转发文件' in runtime_source)
check('PATCH039 read-only ABI inventory is ranked and bounded', '候选类 %lu、方法 %lu' in runtime_source and 'method_getTypeEncoding' in runtime_source and '仅枚举签名，不调用方法、不安装这些未知 ABI 的 Hook' in runtime_source)
check('PATCH039 exposes full ABI components', '返回类型=%@' in runtime_source and '显式参数数=%u' in runtime_source and '参数类型=[%@]' in runtime_source)
check('PATCH039 documents forwarding via File Transfer Assistant', '文件传输助手' in trace_source)

print('WXPlugin static source verification')
print('-----------------------------------')
for name, passed, detail in checks:
    print(f"[{'PASS' if passed else 'FAIL'}] {name}" + (f' — {detail}' if detail else ''))
print(f'\nResult: {len(checks) - len(errors)}/{len(checks)} checks passed')
print('Note: no Objective-C/Logos compilation, linking, signing, injection, or runtime test is performed.')
sys.exit(1 if errors else 0)
