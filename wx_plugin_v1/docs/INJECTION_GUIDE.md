# Injection preparation notes

## Current filter

`WXPlugin.plist` limits the tweak to bundle identifier `com.tencent.xin`, the commonly used iOS WeChat bundle identifier. Confirm the installed app's actual bundle identifier on the target device before injection; do not broaden the filter to all processes as a workaround.

## TrollFools workflow

1. Build the tweak with a compatible Theos toolchain and obtain the produced `WXPlugin.dylib`.
2. Confirm the binary contains an `arm64` slice and that all non-system dependencies are available in the target injection environment. The package metadata is `iphoneos-arm64`; it is not a rootless/rootful compatibility declaration.
3. Import the dylib into TrollFools and select only the WeChat app after confirming its bundle identifier.
4. Inject and launch WeChat, then inspect crash logs and the `[WXPlugin]` load diagnostic.
5. Do not interpret the load diagnostic as proof that the plugin UI is reachable. The verified WeChat Settings entry is still a separate integration gate.

## Not yet established

- Exact TrollFools version-specific import/package requirements.
- Whether the target environment uses ElleKit or another compatible runtime and its exact dependency requirements.
- WeChat 8.0.81 Settings page class, selector, and safe presentation lifecycle.
- Real-device behavior of any WeChat private API.

Do not add guessed hook selectors, guessed contact deletion calls, or guessed message-send calls to make the injection appear functional.
