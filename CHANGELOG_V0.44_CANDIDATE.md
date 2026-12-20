# V0.44 Candidate — Mixed-message task composition and persistence

## PATCH041 task-management additions
- Require a user-defined task name (1–60 characters); old archives receive a safe legacy label.
- Allow scheduled and paused tasks to be edited without changing their identity or losing occurrence history.
- Add immediate trailing swipe-to-delete and a task action-sheet delete command.

## Changes
- Add secure-coded ordered message items for text, image, and file content.
- Preserve old tasks.archive compatibility: archives without messageItems decode to an empty list.
- Add multi-line text editing, multi-image selection, multi-file document selection, reorder, edit, and delete controls.
- Copy selected attachments into the plugin-owned TaskAttachments directory; persist only safe relative filenames and display names.
- Enforce item-count, text-length, attachment-size, and filename validation.
- Show per-task content counts in the task list.

## Preserved boundaries
- Existing schedule, recipient selection, pause/resume, review, and occurrence-history logic is retained.
- Existing tasks.archive is never deleted or reset.
- No WeChat message-send API is called. This candidate only saves mixed content and local schedules; due tasks still require manual review.
- No contact, friend-audit, local-chat, or message-override modules are changed.

## Verification
- Static source checks cover archive compatibility, secure message-item coding, attachment storage, picker UI, and framework linkage.
- Objective-C/Theos compilation, ARM64 packaging, injection, and device UI behavior require the GitHub Actions build and subsequent device testing.
