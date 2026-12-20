# WXPlugin

This repository is the build and release workspace for the WXPlugin V0.44 PATCH030 source baseline.

## Source layout

Upload the contents of the supplied PATCH030 archive so that the project root is:

```
wx_plugin_v1/
  Makefile
  Tweak.xm
  WXPlugin.plist
  control
  *.mm
  *.h
  scripts/
  docs/
```

Do not upload the outer `WXPlugin_V044_PATCH030_work/` directory as an extra nesting level. Keep the original ZIP unchanged as the immutable baseline.

## Build

GitHub Actions workflow: `.github/workflows/build.yml`

- Trigger: push to `main` affecting `wx_plugin_v1/**`, or manual dispatch.
- Toolchain: Theos + iPhoneOS SDK via `beerpiss/theos-action`.
- Target: the ARM64 target declared by the source Makefile.
- Outputs: ARM64 tweak package and `WXPlugin.dylib` as a 7-day Actions artifact.

A successful CI build proves compilation/package generation only. It does not prove TrollFools injection, WeChat compatibility, Settings entry integration, or any live WeChat operation. Those require separate device validation.

## Current integration status

The PATCH030 source intentionally does not install a speculative WeChat Settings-page hook. The entry point must be integrated only after verifying the actual controller/selector on the target WeChat build.
