# V0.41 Candidate — Store initialization and file-state safety

Based on V0.40.

## Changes
- FriendAudit: distinguish a definitely missing archive from an archive path that cannot be inspected; lock writes for inspection errors and directory paths. Retry singleton construction only when the storage path could not be established.
- LocalPreview: use file attributes rather than `fileExistsAtPath` to distinguish a missing archive from inspection failures; lock writes for uncertain states and directory paths. Retry singleton construction when initialization could not establish a storage path.
- TaskStore: check the Boolean result of directory creation before attempting an atomic archive write, and provide a fallback error if the API fails without an NSError.

## Safety boundaries
- No WeChat contact mutation, message sending, or WeChat database writes were added.
- Existing unreadable/corrupt archives remain protected from overwrite.

## Validation
- Source-level replacement checks and ZIP integrity check only.
- Not compiled with Theos; not ARM64-linked; not injected into TrollFools; not tested on WeChat 8.0.81.
