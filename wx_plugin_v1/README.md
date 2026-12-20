# WXPlugin (WeChat 8.0.81 research scaffold · V0.43 source baseline)

This is a source scaffold, not a compiled or tested tweak.

## Verified 8.0.81 metadata (static analysis only)

| Class / selector | IMP | Encoding | Current conclusion |
|---|---:|---|---|
| `CContactMgr getAllContactUserNameFromCache` | `0x100DEC498` | `@16@0:8` | Object return; concrete class not confirmed |
| `CContactMgr getContactByNameFromCache:` | `0x100DDE2B8` | `@24@0:8@16` | Object argument and object return |
| `ContactTagMgr getAllLabelsFromLocal` | `0x100E7A524` | `@16@0:8` | Object return; may return nil when internal state flag is false |
| `ContactTagMgr getLabelsForContact:` | `0x100E79788` | `@24@0:8@16` | Object argument and object return |
| `ContactTagMgr getContactsForLabel:` | `0x100E79F50` | `@24@0:8@16` | Object argument and object return; argument semantics still unverified |

`getAllLabelsFromLocal` checks an internal state byte before doing work and has a nil-return branch. It must not be treated as a guaranteed populated array. `getContactsForLabel:` also checks its input for nil and then performs multiple object operations; the exact expected label object representation is not yet established. These wrappers return raw objects and intentionally do not cast them to `NSArray`.

## Current scope
- Runtime service lookup through `MMContext` / `serviceCenter`.
- Guarded contact-cache and local-label read wrappers that preserve raw Objective-C return objects.
- Secure-coded task-plan model that persists an already-computed fire date.
- Secure-coded local preview records explicitly labeled `本地模拟/测试`; no WeChat message DB insertion.

## Important validation gates
1. Confirm the concrete return classes and element types of contact and label collections on-device.
2. Confirm `ContactTagMgr` service initialization/registration in the running process.
3. Confirm the expected object passed to `getContactsForLabel:` before exposing label-based selection.
4. Confirm all selectors and argument encodings before invoking mutating operations.
5. Do not treat a send failure as proof of deletion/blocking.
6. Bulk operations must require explicit user selection and confirmation; cap scheduled recipients at 500 and deduplicate merged tag selections.

## Build
Requires Theos and an iOS SDK. Set `THEOS` and build with `make package` in a compatible macOS/Theos environment. No `.deb` or `.dylib` is produced by this repository yet.


## Tag relation findings (static metadata, WeChat 8.0.81)

| Class / selector | IMP | Encoding | What is established |
|---|---:|---|---|
| `CContactMgr getArrContactTagIDWithUserName:` | `0x1009C3904` | `@24@0:8@16` | Object return; concrete collection/string representation still needs runtime confirmation |
| `CContactMgr batchInsertContactTagRelationWithUserName:arrContactTagID:` | `0x1009C38E8` | `B32@0:8@16@24` | BOOL return; two object arguments |
| `CContactMgr setContact:labelIDList:` | `0x1009BCD18` | `B32@0:8@16@24` | BOOL return; contact object plus object list |
| `ContactTagMgr setLabelsToContact:` | `0x100E7AD1C` | `I24@0:8@16` | 32-bit integer return, not BOOL |
| `ContactTagMgr updateContactTagRelationToDBWithUserName:arrContactTagID:` | `0x100E778E0` | `v32@0:8@16@24` | Void return; two object arguments |
| `ContactTagMgr getLabelsForContact:` | `0x100E79788` | `@24@0:8@16` | Object return |
| `ContactTagMgr getContactsForLabel:` | `0x100E79F50` | `@24@0:8@16` | Object return; input object semantics not confirmed |

Important correction: `setLabelsToContact:` has an `I` return encoding (32-bit integer), so it must not be invoked through a BOOL-return function pointer. The V0.3 scaffold avoids calling it. The new `WXTags` helper uses only the two `CContactMgr` methods whose metadata encodes BOOL, and only when the caller explicitly passes `confirmed:YES`. Its tag-ID merge helper is pure and preserves order while removing duplicate numeric IDs. The actual accepted container shape and write semantics still require on-device verification before enabling these calls in the UI.

`WXTags` is source-only and has not been compiled or run against WeChat.


## V0.4：备注与删除接口核对

本轮从微信 8.0.81 原始 ARM64 指令和 Objective-C 元数据中确认：

- `startModifyContactUserName:remark:`：IMP `0x1009BBD20`，类型 `I32@0:8@16@24`，即两个对象参数、32 位整数返回值。返回值枚举含义尚未映射。
- `startModifyContactUserName:remark:isChangeRemark:arrPhone:isChangePhone:contactDesc:isChangecontactDesc:callbackBlock:`：IMP `0x1009BBE5C`，类型 `v68@0:8@16@24B32@36B44@48B56@?60`，包含多个变更标志及回调块。
- `deleteContact:listType:andScene:sync:local:`：IMP `0x100DE0968`，类型 `B40@0:8@16I24I28B32B36`，接收用户名对象、两个 32 位参数及两个 BOOL，返回 BOOL。listType/scene 枚举语义尚未确认。

新增 `WXContactOps`：备注请求封装只在调用方显式传入 `userConfirmed=YES` 时执行，并返回原始整数结果；“调用完成”不等于服务端成功。删除接口目前只做运行时签名探测，不执行删除，直到 listType/scene 枚举和用户确认 UI 完成核验。

以上均为静态分析与源码封装，尚未在微信运行时验证，也未编译成 dylib。


## V0.5：批量操作计划层（纯数据逻辑）

新增 `WXBatchPlan.h/.mm`，只负责整理和校验批量操作名单，不直接调用微信写接口：

- 合并多个标签结果集合，按首次出现顺序去重；
- 忽略非字符串及空用户名；
- 统一验证名单数量；
- 定时任务收件人数为 1–500，超过上限会返回明确错误；
- 支持安全编码，供任务草稿持久化。

删除接口的 `listType` / `scene` 枚举仍未确认，因此本版本没有启用批量真实删除。备注接口的原始返回值也仍需通过回调或数据刷新验证，不能当作成功标记。

## V0.5 删除函数体复核

`deleteContact:listType:andScene:sync:local:` 的函数体显示：入口先处理用户名及状态检查；`listType` 参与位运算与分支选择；`sync`、`local` 分别影响后续路径。静态分析不足以给出安全的枚举常量，因此保持只探测签名、不调用的设计。

## V0.6：可持久化的日历调度核心（源码实现，未编译）

新增 `WXScheduleEngine.h/.mm`，并扩展 `WXTaskPlan`：

- 单次指定日期、每天、每周指定星期、每月指定日四种日历规则；星期值遵循 `NSCalendar`：1=周日，7=周六。
- 月度日期超过当月天数时，按当月最后一天执行（例如每月 31 日在 2 月按 2 月最后一天处理）。
- 支持无偏移、提前或延后；偏移范围按闭区间抽取，最大 3600 秒。
- `materializeNextRunAfter:` 只在生成下一次运行计划时抽取一次偏移，并同时保存 `baseFireDate`、`appliedOffsetSeconds`、`plannedFireDate`。
- 恢复任务时解码已保存的 `plannedFireDate`，不得再次调用随机偏移；任务执行完成后才为下一轮生成新计划。
- 如果提前偏移使本次计划落到当前时间或过去，当前实现返回失败，不会把任务悄悄改成“立即执行”。

重要边界：这只是日历计算和计划持久化核心，没有创建后台定时器、没有发送消息，也没有接入微信 UI。系统挂起、进程被杀、iOS 后台执行限制仍需单独设计；不能承诺应用关闭后必定准时执行。

### 调度逻辑核对用例

| 模式 | 输入 | 预期规则 |
|---|---|---|
| 单次 | 指定日期 + 时分 | 只产生该日期的一次未来时间；过期返回 nil |
| 每天 | 当前时分已过 | 顺延到下一天 |
| 每周 | 星期二、星期五 | 选择最近的未来指定星期 |
| 每月 | 31 日 | 短月份夹到当月最后一天 |
| 提前 | 基准时间 10:00，偏移 30 秒 | 09:59:30；若不再晚于当前时间则不安排 |
| 延后 | 基准时间 10:00，偏移 30 秒 | 10:00:30 |
| 重启恢复 | 已保存 fireDate 和 offset | 直接读取，不重新抽取随机值 |

V0.6 尚未在 iOS SDK 下编译；此运行环境没有 Theos/iPhoneOS SDK，因此本次不能提供编译成功或真机运行的声明。

## V0.7：任务持久化与状态机（源码实现，未编译）

新增/扩展 `WXTaskStore` 与 `WXTaskState`，用于把日历计划变成可恢复的本地任务记录：

- 状态：Draft、Scheduled、Paused、ReadyForReview、Running、Succeeded、Failed、Cancelled。
- `WXTaskStore` 使用安全归档与原子写入保存任务集合；包含 revision 递增。
- `markDueTasksForReviewAtDate:` 只把到期任务推进到 `ReadyForReview`，不自动发送消息、不执行联系人变更。
- `completeOccurrenceForTask:atDate:calendar:error:` 在同一归档事务中完成当前本地 occurrence；一次性任务进入 `Succeeded`，重复任务沿用已保存的偏移量计算下一周期并原子恢复为 `Scheduled`。此接口仅表示本地流程完成，不代表微信消息发送成功。
- 状态转换有白名单，禁止从终态直接跳回运行中；失败任务可重新排期。
- 单任务收件人数量超过 500 会拒绝保存。
- 任务归档保留 `plannedFireDate`、`baseFireDate` 和已抽取的 `appliedOffsetSeconds`；恢复时不重新计算随机偏移。

### 任务状态流

`Draft -> Scheduled -> ReadyForReview -> Running -> Succeeded / Failed`（重复任务成功时通过专用原子接口直接回到 `Scheduled`，并写入下一次计划时间）

辅助路径：`Scheduled -> Paused -> Scheduled`；`Draft / Scheduled / Paused / ReadyForReview / Failed -> Cancelled`。`Running -> Failed` 由状态接口处理；成功完成必须走 `completeOccurrenceForTask:atDate:calendar:error:`，避免任务成功状态与下一周期计划分两次写入。

### 明确限制

- 到期任务只进入“待人工确认”状态；没有后台消息发送器。
- 进程被系统挂起或终止时，应用无法保证在计划时间点执行代码。下次应用启动后可扫描到期任务并置为待确认；不承诺 iOS 后台准点执行。
- 当前使用单个归档文件，适合原型阶段；并发跨进程写入、文件迁移、损坏恢复和大量任务性能仍需测试。
- occurrence 历史最多保留 10,000 条；新增到期记录时仅可淘汰已结束的最旧记录，若没有可安全淘汰项则拒绝推进。
- 本版本尚未在 Theos/iOS SDK 下编译，也没有真机注入验证。

## V0.8：任务管理 UI（源码实现，未编译）

新增 `WXTaskListViewController.h/.mm`：
- 展示本地任务、计划时间、联系人数量及任务状态；
- 支持暂停、恢复、失败任务重新排期、取消；
- 明确显示“仅本地排期，不代表消息已发送”；
- UI 通过 `WXPresentTaskListFromViewController` 从已验证的宿主控制器呈现，避免在微信启动时擅自创建窗口或干扰主界面。

重要：本 UI 尚未挂接到微信菜单或任何控制器。需要先选定并验证一个用户主动触发的入口，再调用呈现函数。到期任务仍然只进入待人工确认状态；本版没有执行发送动作，也没有实现后台准点运行。


## V0.9：通讯录管理 UI（源码实现，未编译）

新增 `WXContactsViewController.h/.mm`：
- 联系人用户名列表、搜索、选择、全选当前筛选结果和清空选择；
- 批量备注输入与逐联系人调用现有备注接口；
- 操作结果严格标注为“已调用/未能调用”，不把底层 uint32 返回值解释成服务器成功；
- 删除入口仅显示运行时方法是否存在，因 `listType` / `scene` 枚举未确认，不执行真实删除；
- 联系人缓存仅适配已知的 NSArray、NSOrderedSet、NSSet；未知容器类型显示诊断，不强制转换；
- UI 通过 `WXPresentContactsFromViewController` 呈现，尚未挂接微信宿主入口。

注意：`userName` getter 有静态元数据线索，但集合元素的实际类型仍需真机确认。批量备注会调用微信已有修改接口，必须由用户主动选择联系人并二次确认；提交调用不代表服务器接受，需回到微信通讯录核对。

## V0.10 标签只读诊断页面

新增 `WXTagsViewController.h/.mm`。页面通过 `WXContacts allLabelsRaw` 读取微信原始标签对象，展示对象类名；仅对明确识别的 `NSArray`、`NSSet`、`NSDictionary` 做有限的结构诊断，不假设标签元素一定是字符串或数字，也不强制转换未知对象。当前不提供真实标签写入、联系人批量打标签或删除操作，直到标签对象结构和接口参数在微信 8.0.81 真机进程中验证完成。

页面入口函数为 `WXPresentTagsFromViewController(UIViewController *)`，必须由已验证的微信可见控制器在用户明确点击后调用；本版本不擅自挂接未知微信菜单或启动时自动弹窗。

## V0.11：本地模拟消息独立模块（源码实现，未编译）

扩展 `WXLocalPreview.h/.mm`，提供独立本地记录模型、串行存储、`NSSecureCoding` 安全归档和 `NSDataWritingAtomic` 原子写入；新增 `WXLocalPreviewViewController`，支持手动添加和删除本地测试记录。每条记录和页面说明均明确标注“本地模拟/测试”，不调用 `CMessageMgr`、不写微信消息数据库、不向服务器发送，也不展示为真实消息或真实发送状态。

页面通过 `WXPresentLocalPreviewFromViewController` 呈现，只允许由已验证的可见宿主控制器在用户主动操作后调用。当前尚未接入微信入口，未在 iOS SDK 下编译或真机验证。存储位置为应用沙盒 `Application Support/WXPlugin/local-preview.archive`；卸载插件/清理沙盒可能导致本地记录丢失。


## Friend audit module (V0.12 source)

`WXFriendAudit.h/.mm` adds a local, manually curated review ledger. It supports adding a username, recording an evidence note, assigning a cautious review state, excluding/reinstating an entry from the review list, and deleting only the local audit record. Records are securely archived under Application Support.

This module deliberately does **not** probe accounts, send test messages, infer deletion/blocking from send failures, or delete WeChat contacts. The state `possibly unavailable` is explicitly non-definitive. The screen warns users that network errors, stale caches, and failed sends are not proof of removal or blocking. The UI is not yet presented from a verified WeChat host entry point.


## Friend audit module (V0.12 source)

`WXFriendAudit.h/.mm` adds a local, manually curated review ledger. It supports adding a username, recording an evidence note, assigning a cautious review state, excluding/reinstating an entry from the review list, and deleting only the local audit record. Records are securely archived under Application Support.

This module deliberately does **not** probe accounts, send test messages, infer deletion/blocking from send failures, or delete WeChat contacts. The state `possibly unavailable` is explicitly non-definitive. The UI warns users that network errors, stale caches, and failed sends are not proof of removal or blocking. The UI is not yet presented from a verified WeChat host entry point.

## V0.13：统一导航入口（源码阶段）

新增 `WXPluginHomeViewController.h/.mm`，统一导航至联系人、标签诊断、任务、本地好友复核和本地模拟消息五个模块。统一入口通过 `WXPresentPluginHomeFromViewController(presenter)` 展示，要求调用方传入已经验证且当前可见的微信控制器。

当前没有将入口自动挂到微信某个菜单或控制器：此前尚未验证稳定的宿主 UI 锚点，因此 `Tweak.xm` 不会猜测类名/selector，也不会在启动时擅自弹窗。完成宿主入口定位后，才接入显式用户操作。

V0.13 仍为源码包；本环境没有 Theos/iOS SDK，未生成 dylib，未进行 TrollFools 真机注入。任务列表目前管理本地排期状态，不执行自动消息发送。


## V0.21：源码审计与任务存储保护（未编译）

本轮对 V0.13 工程进行静态审计，修正两类任务管理问题：

- 任务归档文件存在但无法解码时，`loadTasks:` 现在返回失败而不是伪装成空任务列表；保存、删除、改状态和到期扫描在读取失败时停止，不会用空数组覆盖原归档。
- 移除仅修改状态、不重新生成 `plannedFireDate` 的“失败任务重新排期”操作。`ReadyForReview` / `Failed` 不能再通过状态接口直接回到 `Scheduled`；后续必须提供新的计划时间并持久化后才能恢复排期。

本轮只完成源码级修正与静态检查。由于当前环境未发现 Theos、`xcrun` 或 iPhoneOS SDK，仍无法进行真正的 Objective-C++/Logos 编译，也没有 dylib 或 TrollFools 真机验证。


## V0.18：通讯录运行时结构只读诊断

- 新增 `contactRuntimeDiagnostics`：检查 `CContactMgr` 服务、联系人用户名缓存方法和用户名映射方法的运行时签名。
- 对已识别的 Foundation 容器仅展示容器类型、数量及最多三个样本元素类型。
- 若可取得一个字符串用户名，调用已有只读 `getContactByNameFromCache:` 包装取得样本联系人对象；只枚举其类中名称包含 username/nickname/remark/alias/displayname 的方法及签名，不调用未知 getter。
- 通讯录页显示诊断信息，区分缓存不可用、返回类型未知、用户名不可得、联系人对象不可映射等情况。
- 本版本不启用标签写入、删除接口，也不宣称昵称/备注字段已解析。

验证限制：本次只做源码修改和 ZIP 完整性检查；没有 Theos/iOS SDK，未编译、未在微信 8.0.81 真机运行。运行时诊断输出需要在目标设备上采集后才能确认联系人对象字段。

## V0.19 working-copy changes
- Added signature-checked contact display field reads for `userName`, `nickname`, `remark`, and `alias`.
- Contact display values are accepted only when the selector has zero explicit arguments, an Objective-C object return encoding, and the returned object is an NSString.
- Contact list cells now prefer remark, then nickname, while retaining the WeChat username as a secondary identifier.
- Contact display data is cached per list load to avoid repeatedly resolving the same contact while scrolling.
- Replaced the contact diagnostic's untyped `performSelector` username probe with the checked getter path.
- This is still a static/source-level implementation. Actual selector availability and field semantics require verification in WeChat 8.0.81; no dylib build or device injection is claimed.

## V0.24 notes

Read-only tag runtime diagnostics now inspect `ContactTagMgr` and `CContactMgr` separately. Tag-ID lookup and contact-tag relation selector candidates are checked on `CContactMgr`. Mutation methods remain disabled until concrete runtime argument representations and side effects are verified. Generic object-return invocation catches Objective-C exceptions and returns nil.

## V0.44 PATCH-006 — home module status
The home screen now displays module-specific capability and storage status. Unverified contact operations and tag writes remain disabled; scheduled tasks remain local/manual-review only; local-only modules are clearly labeled as not connected to WeChat's real chat UI.


## V0.44 PATCH-009 — presentation guard

The unified home presenter now marshals explicit presentation requests to the main queue and rechecks that the supplied host controller remains visible. It does not replace an unrelated modal or stack a duplicate plugin home. This is presentation hardening only: no WeChat 8.0.81 Settings-page hook has been added because the exact host controller and selector still require runtime evidence.
