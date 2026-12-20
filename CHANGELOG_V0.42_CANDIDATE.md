# V0.42 Candidate — LocalPreview initialization retry correction

Based on V0.41.

## Confirmed defect
- `WXLocalPreviewStore` assigned a non-empty archive path even when directory creation failed. `sharedStore` caches candidates based on `filePath.length > 0`, so an unavailable instance could be cached permanently and later calls would not retry initialization.
- The Application Support base URL was not checked before constructing the plugin directory URL.

## Changes
- Guard the Application Support URL before creating the plugin directory.
- On directory/path failure, keep `filePath` empty, set `Unavailable`, preserve a useful error, and return before reload. This makes the existing `sharedStore` retry condition effective.
- On successful directory creation and path construction, continue normal archive reload behavior.

## Safety
- No WeChat contact mutation, real-message sending, or WeChat database writes.
- Existing unreadable/corrupt archives remain protected by the existing load-state write lock.

## Validation
- Source-level assertions and ZIP integrity only.
- Not compiled with Theos; not ARM64-linked; not injected with TrollFools; not tested on WeChat 8.0.81.
