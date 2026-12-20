# PATCH-030 — Build and injection configuration review

## Scope

PATCH-030 reviews the PATCH-029 Theos preparation without claiming a compiler build or device test. It corrects the Debian package architecture and strengthens static/environment checks.

## Changes

- Corrected `control` from `iphoneos-arm` to `iphoneos-arm64`, matching `ARCHS = arm64`.
- Strengthened `check-build-env.sh`: a usable iPhoneOS SDK is now required, discovered either under `$THEOS/sdks` or through `xcrun --sdk iphoneos`.
- Strengthened `verify-source.py` with checks for package architecture, Theos target naming/filter file, and explicit iOS 15.0 deployment target.
- Clarified in build/injection documentation that `iphoneos-arm64` is package architecture only; it does not establish rootless/rootful or injection-runtime compatibility.

## Review findings retained as blockers

1. No Theos checkout or iPhoneOS SDK is available in this environment, so Objective-C++/Logos compilation and linking remain untested.
2. `ldid` is not installed here; signing/package workflow is not validated.
3. `com.tencent.xin` remains a provisional bundle identifier and must be confirmed against the installed target app.
4. TrollFools version-specific import, runtime, and package requirements remain unknown.
5. `Tweak.xm` intentionally contains only a load diagnostic. The WeChat 8.0.81 Settings-page hook and explicit host entry are not implemented.
6. A successful dylib load would not prove that the plugin home screen is reachable from WeChat > Me > Settings > WeChat Management.

## Static validation performed

- Source list: 17 entries, no duplicates, all files present.
- Quoted local imports: resolved.
- Property list: parsed; one bundle filter.
- Debian control: required fields present; architecture matches arm64.
- Build scripts: shell syntax and Python syntax checked.
- iPad action-sheet review: each of the five action-sheet sites has a popover anchor assignment.
- ZIP integrity and SHA-256: recorded in release notes after packaging.

## Not performed

No Objective-C/Objective-C++ compilation, Logos preprocessing, linking, code signing, `.deb` build, TrollFools injection, or WeChat runtime test was performed.
