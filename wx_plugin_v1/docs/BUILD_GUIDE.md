# WXPlugin build guide (Theos)

## Scope

This directory is a Theos tweak project. The repository does not vendor Theos, an iPhoneOS SDK, signing keys, or a WeChat binary. Configure those in the build environment; do not hard-code a developer-specific `THEOS` path into this project.

## Project configuration

- `Makefile`: ARM64, iOS 15.0 deployment target, Objective-C ARC, C++17, UIKit/Foundation, and the explicit source list.
- `control`: Debian package metadata for an optional `.deb` build; `Architecture: iphoneos-arm64` matches the configured arm64-only binary.
- `WXPlugin.plist`: injection filter. The current default bundle identifier is `com.tencent.xin`; verify it against the installed WeChat app on the target device before relying on it.
- `Tweak.xm`: process-load diagnostic only. It intentionally does not install a speculative WeChat Settings hook.

## Build host setup

1. Install Theos and its supported compiler/toolchain on macOS or Linux, following the official Theos installation instructions for that host.
2. Install/provide an iPhoneOS SDK compatible with the chosen Theos toolchain.
3. Set `THEOS` in the shell environment to the actual Theos checkout path. This is environment configuration, not a source edit.
4. Ensure `make`, a supported clang toolchain, and the package/signing tools required by the selected packaging workflow are available.
5. From this directory run:

   ```sh
   ./scripts/check-build-env.sh
   ./scripts/verify-source.py
   make clean
   make
   ```

6. Only after a successful build, inspect the produced architecture and linked frameworks. For a package build, use `make package` and inspect the resulting package contents before installation.

## Important limitations

- This source snapshot has not been compiled in this environment because Theos and the iPhoneOS SDK are not installed here.
- `ARCHS = arm64` targets arm64 devices; it does not create an arm64e slice.
- The package metadata does not assert compatibility with a particular injection manager or substrate implementation.
- A successful compile does not prove the WeChat Settings entry works. The actual WeChat 8.0.81 host controller/selector must be verified on-device before a hook is implemented.

## Architecture and packaging note

The Debian control architecture is `iphoneos-arm64`, matching `ARCHS = arm64`. This project does not currently declare rootless bootstrap dependencies or a specific injection-runtime dependency because the target TrollFools/runtime environment has not been identified and tested. Do not add guessed `Depends` entries.
