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

 
## PATCH043 avatar natural-call observation
- Add a bounded, metadata-only observer for the verified `CContact.getContactHeadImage` selector.
- Resolve the method on `CContact` or its superclass chain and verify its zero-argument Objective-C object-return ABI (`@16@0:8`). If inherited, add a `CContact`-only override with `class_addMethod`; never change the superclass implementation.
- The wrapper calls the original IMP first and returns the exact original object unchanged; it records only receiver and return runtime class names.
- The observer is activated only on explicit user action, can be stopped from the contacts operation menu, and caps records at 200.
- It never invokes the getter itself, reads avatar fields/URLs, records contact identifiers or image contents, or modifies contact data.
- A zero-event report is inconclusive; it does not prove that WeChat lacks an avatar API.

## PATCH044 avatar observer inherited-method installation fix
- Fix the PATCH043 installation failure when `getContactHeadImage` is inherited rather than directly declared by `CContact`.
- Resolve inherited implementations with `class_getInstanceMethod`, validate the exact ABI, and install a subclass-only override with `class_addMethod`; leave the superclass implementation untouched.
- Include the installation mode in the copied report so direct versus inherited installation is explicit.


## PATCH045 CContact avatar pipeline natural-call observer
- Add an opt-in metadata-only observer for the five avatar-related CContact selectors identified by PATCH042: `m_nsHeadImgUrl`, `m_nsHeadHDImgUrl`, `tryHeadImgUrl:`, `saveUserImage`, and `getImageStatusCode`.
- Verify each live method's argument count and return/argument ABI before installing a transparent wrapper. Inherited methods receive a CContact-only override; superclass implementations are not modified.
- Each wrapper calls the original IMP with unchanged arguments and returns the original result unchanged. Records contain method names, receiver runtime class names, and return-type metadata only. Integer return values and object argument values are never recorded.
- Per-method and total event limits prevent noisy methods from flooding the report. Observation starts only on explicit user action and can be stopped/copied from the contacts operation menu.
- Existing PATCH044 `getContactHeadImage` observer remains unchanged; PATCH045 adds a separate broader observation action.
- No getter is called proactively, no URL is read, no image is downloaded, and no contact data is modified.


## PATCH047 — 头像原生加载链路自然调用观察（只读）
- 新增独立观察器，覆盖头像视图成功/失败回调、头像视图更新及下载完成/失败回调。
- 每个 Hook 均在安装前校验精确参数数量与 Objective-C 类型；仅支持对象参数和 void 返回的已知 ABI。
- 以“声明类 + selector”保存原始 IMP，避免不同类同名 selector 串用原实现；继承方法仅为目标类添加独立覆盖，不改父类。
- 透明调用原实现后仅记录自然调用顺序、接收对象类和参数对象类型；不记录参数值、URL、联系人资料、图片内容或文件路径。
- 观察上限：400条总记录、每方法60条；停止后 wrapper 继续透明转发，重启微信可彻底清理。
- 本补丁只用于确认真机实际加载路径，不改变通讯录头像展示逻辑，也不代表已完成头像显示修复。


## PATCH048 — 头像缓存读写自然调用观察（只读）
- 基于 PATCH046 已确认的 ABI，仅观察 `MMHeadImageCacher.loadImageFromLocal:withCategory:isHD:` 与 `saveUsrImgToLocal:withData:forCategory:isHD:forceReload:saveAsTemp:`。
- 安装前逐项校验返回类型、self/_cmd、参数数量及全部参数 ABI；仅在完全匹配时安装。继承实现只为目标类添加独立覆盖，不修改父类。
- wrapper 原样转发所有参数与返回值；只在方法进入时记录类名、方法名和静态 ABI 类型，不读取参数值、头像 URL、用户名、NSData 内容或 BOOL 数值。
- 独立启停，记录上限 240 条、每方法 80 条；停止后 wrapper 继续透明转发原实现。
- 本补丁只验证头像缓存读取/写入是否被自然调用，不主动调用缓存 API、不下载图片、不修改联系人或微信行为，也不等同于头像显示修复。
