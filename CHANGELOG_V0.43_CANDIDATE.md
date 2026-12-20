# V0.43 Candidate — Store lifecycle alignment

## Changes
- `WXLocalChatStore.sharedStore`: replace `dispatch_once` caching with synchronized success-only caching. If Application Support cannot be resolved, return nil without permanently consuming initialization.
- `WXMessageOverrideStore.sharedStore`: same retryable initialization behavior.
- `WXLocalChatStore.reload`: distinguish a definitely missing archive (`NSCocoaErrorDomain` + `NSFileNoSuchFileError`) from inspection errors; inspection errors and directory-at-file-path set `ReadError` and block writes.
- `WXMessageOverrideStore.reload`: same explicit missing-file check and directory-path protection.

## Preserved boundaries
- No WeChat real-contact deletion, real-message sending, or WeChat database writes were added.
- `NotFound` remains a valid first-use state; `ReadError` / `DecodeError` continue to block writes.

## Verification
- Source-level assertions and ZIP integrity checked.
- Objective-C/Theos compilation, ARM64 linking, TrollFools injection, and WeChat 8.0.81 device behavior are not verified.
