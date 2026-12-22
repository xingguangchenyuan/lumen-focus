# 架构与扩展说明

## 依赖方向

```text
app（路由、主题、启动）
        ↓
features（view / widgets / providers）
        ↓
Riverpod providers → FocusRepository → Drift / SQLite
        ↓
平台边界：ReminderService / ForegroundTimer / WallpaperStorage / SoundController
```

页面不接触数据库行类型或 SQL。`lib/data/models.dart` 是界面、计时和备份共用的领域契约；数据库的生成行类型限制在 data 层。

## 数据与持久化

数据库现为 v3：v2 无损增加重复系列／发生日期／生成来源字段、运行区间 JSON 和会话头微秒列；v3 再增加独立系列模板表（`recurring_series_entries`）与单次排除表（`recurrence_exceptions`）。v1 任务和历史记录保持原值，缺失暂停位置保留未知，不凭总时长伪造区间，也不猜测合并旧同名重复任务。快照导出 v2，读取兼容 v1/v2；缺少新增集合的旧快照会按空集合恢复，历史会话与统计不变。

v3 的两张表让“重复规则”和“某一天的任务实例”分开：删除单次只写 `(seriesId, occurrenceKey)` 排除标记，系列模板保留，因此同日刷新、重启或并发 rollover 都不会重建；删除最后实例后下一次仍按规则生成。系列模板的提醒与截止时间保存为无时区偏移的民用时间，避免换时区后整组提醒漂移。删除与撤销在同一事务内更新任务行和排除标记；停用系列由 `enabled` 表达，不会删除历史完成数据。备份导出/恢复包含这两张表的状态，因此恢复后仍记得删除与停用。

任务完成与撤销必须调用 `FocusRepository.setTaskCompleted`：同事务完成当前实例并生成唯一 `(seriesId, occurrenceKey)` 下一实例；撤销仅回收未使用且未修改的生成实例。保存旧编辑表单不会回退并发完成状态。曾有编辑、排序、子任务、计划或专注记录的实例会保守保留并复用。无提醒始终保持 null。

- `database.dart`：八张表（六张实体表加系列模板、单次排除）及 `schemaVersion`，生成文件已提交到交付源码中。
- `repository.dart`：查询流、事务、排序、会话幂等写入、删除与恢复。
- `snapshot.dart`：带版本的导入结构校验，先完整检查，再事务替换。
- `recurrence.dart`：任务和系统提醒共用的重复规则，避免两套含义。
- `providers.dart`：唯一数据注入入口。测试可替换数据库或仓库。
- `AppSettings`：集中轻量配置，序列化到 shared_preferences；壁纸照片仅保存相对于应用文档目录的路径。

历史专注保存任务名称、清单关联和任务快照含义。删掉任务或清单不丢失专注记录；缺失的历史关联是合法状态。`countedForTask` 单独记录是否贡献任务番茄计数。完成记录、编辑、删除、撤销分别处理计数，避免一条记录被重复累加或评分覆盖计数。

## 计时核心

状态机为 `idle → running → paused → running → finished`。运行时的事实来源是 `endAt`，而不是自减秒数。帧动画只呈现 `endAt - now`；一次性 Timer 只是唤醒信号。

持久化在状态暴露前完成。结算使用稳定 ID 的待提交项，通过 `completeSession` 幂等提交。即便写入后、清理待提交项前发生崩溃，重启重放也只计一次。

新会话持久化实际运行段，开始／继续打开段，暂停／结束关闭段；统计只与真实段求交，累计舍入保持秒数守恒。会话头另存微秒以避免 SQLite 原时间列截断。旧 `intervals == null` 继续使用已明确标示的近似分摊；新数据不会把暂停小时分到专注时长。

可替换端口包括 clock、journal、session writer、configuration 和 effects。修改计时规则应先测试端口，不要把数据库和平台调用移入表盘组件。

专注中的快速记事写入既有 timer journal 的可选 `note` 字段，旧 journal 缺少该字段时按空字符串恢复。完成、跳过或放弃时由完成 outbox 把备注写进 `FocusSession.note`；记录页和备份沿用现有 session 模型，不增加数据库迁移。

新增阶段时：更新 `TimerPhase`、`TimerConfiguration`、阶段文案、结算策略和提醒显示；验证旧备份兼容，再更新迁移。

## 手机平台边界

`ReminderService` 负责权限、时区、预约结束通知与周期计划；`ForegroundTimer` 仅在 Android 提供静音常驻通知及控制。预约结束提示不依赖 Flutter 每秒运行。iOS 使用系统本地通知，不伪装后台常驻能力。

重复任务的提醒不再依赖界面进程跨日运行。Android 端由 `app.lumenfocus/recurring_reminders` 通道接收“全量系列规则”（`seriesId`、规则文本、起始民用日、提醒时刻、排除日期、标题与正文）；原生 `RecurringReminderCore` 把这套期望状态原子写入应用私有文件，`AlarmManager` 每次只挂下一次发生，`RecurringReminderReceiver` 在全新进程里先落盘并注册后继，再发通知。通知失败或缺少权限只影响那一次投递，不会断开接续链。启动、应用覆盖安装、改时间/时区、精确闹钟授权变化会重排；空闲时另有 6 小时的不精确修复闹钟兜住“落盘与系统注册之间进程被杀”的空隙，无规则时不注册它，也不会常驻唤醒。

通知前的权威校验直接只读打开应用 SQLite（与 `connection_native.dart` 的 `filesDir/lumen_focus.sqlite` 一致）：系列必须仍启用，该民用日不能有排除标记或已完成实例，模板标题/规则/提醒时刻也必须与已持久化规则一致，否则这次通知被丢弃。这补上“数据库提交与原生同步之间进程退出”的窗口；两者仍不是同一事务，因此极端并发下只能保证向已提交状态收敛，不能声称跨存储原子。ReminderService 在原生通道不可用时会退回单次预约路径，避免完全没有提醒。

单次通知插件侧仍处理无日期模板与固定计划（最多 60 条），这些规则的身份在平台副作用前持久化，流只触发同步、执行时读取新鲜快照。有日期实例交给原生系列调度，避免同一次提醒被两条路径重复安排。

计时提醒按稳定会话分配独立 OS ID，日志记录系统所有权，不把已授权或已安排误认为已投递。旧会话到期提醒不会被新阶段覆盖；明确停止、权限变化和冷启动重申分别处理。前台补声只有在持久认领成功且确定无 OS 所有权时才允许。普通通知失败不阻断完成入库，备份协调的停止操作则保持严格。

`controlGeneration` 与普通 journal revision 分离，通知动作在计时队列内校验会话、控制代号及毫秒线协议期限。Android 两个 FlutterEngine 的前台服务读写使用 [原生租约插件](../packages/lumen_timer_guard/README.md) 互斥，覆盖读取、比较及 start/update/stop 的整个临界区。锁只保证同 PID 的应用命令协调，不代表 ActivityManager、引擎销毁或实际声音投递已经真机验证。

开始计时时先预约系统结束提醒，再尝试前台服务。服务失败不会丢掉已预约的结束提醒。精确权限不可用时使用非精确模式，界面呈现权限状态；请在发布前按目标设备做真机检查。

Android 悬浮小窗和顶部胶囊是同一原生窗口的两种布局，不是系统 Live Updates。窗口由已运行的前台服务引擎拥有，读取同一份计时快照；用绝对截止时间绘制倒计时，不维护第二个计时状态。窗口只在应用退到后台、屏幕已解锁且悬浮权限有效时显示。暂停／继续沿用通知动作协议，在原计时队列校验会话、控制代号及期限；引擎销毁时清理窗口。iOS 和 Web 不注册或显示此功能。

Android 主屏计时小组件有独立于 `flutter_foreground_task` 的 app-private SharedPreferences 快照。Flutter 在同步前台计时投影时发布阶段、截止时间、暂停剩余量、会话标识和可选任务标题；组件的 `onUpdate` 与到期广播都能在 Flutter engine 不运行时重读该快照。运行态由 RemoteViews `Chronometer` 本地倒计时，暂停态显示静态剩余时间，到期时原生 alarm 更新成待机卡片。点按卡片通过显式 Activity Intent 进入 `/focus`。第一版只展示和打开计时，不在 RemoteViews 中修改 timer journal 或提供暂停/继续按钮。它不需要悬浮窗权限；组件缩放和厂商 launcher 的实际表现仍须真机验收。iOS Live Activity 尚未实现。

## 页面与导航

使用 go_router `StatefulShellRoute` 保持四个分支状态。`LumenShell` 独立管理壁纸、底部胶囊和返回行为。专注运行时隐藏导航，沉浸模式隐藏其他控件。`BranchDeck` 负责轻微淡入位移，并关闭后台分支 ticker。

新增页面：在 feature 内建立 view/widgets/providers，再在 router 中注册，不要扩展一个全局巨型页面。新增列表实体优先复用仓库流及可撤销事务。

## 壁纸和声音

壁纸存储、素材目录、预处理图片、调色板和 UI 分离。模糊在独立处理阶段生成，图片层有 RepaintBoundary。照片会限制像素数并归一化裁剪；相册中断恢复仍由手机平台能力处理。

声音目录以稳定字符串 ID 定位本地 WAV。新增声音需同时添加素材、目录项目、权限无关的试听和循环边界验证。不要在计时页面创建播放器；由混音 controller 管理生命周期和音量。

可保存最多 6 个有名称的本地混音场景，包含各轨道音量并随 `AppSettings` 持久化和备份。应用场景只替换当前混音配置，不创建额外播放器；空混音不会被保存为场景。

## 备份

导出 envelope 包含格式、版本、时间、数据库快照、设置、允许的徽章配置和当前照片。导出和导入使用同一语义校验，先验证结构、枚举、大小、路径、图片签名与真实任务图，再由用户确认替换。

数据替换通过串行 lease 协调：先幂等提交旧 outbox，再在覆盖 journal 前持久化 prepared（旧 DB、设置、徽章和暂停计时快照）；替换成功并写入 stopped journal 后发布 committed，再释放控制权。启动时先恢复未完成事务，之后才构造计时器和 UI。普通失败完整补偿，补偿/发布结果不确定时读回阶段并保留恢复信息，core gate 同时禁止用户和自主计时写入。恢复成功前只提供重试界面，避免未来回滚覆盖新的工作。原生文件采用同目录临时文件 flush 后 rename；这是进程中断恢复协议，不是突然断电的跨文件物理原子承诺。

观察者（徽章、提醒计划）通过同一稳定数据队列读取最新 DB 事务快照，不能把查询流的旧 AsyncData 当作恢复后的真值。旧 active 计时恢复后保持暂停；无可显示结算的 finished break 规范化 idle，旧 pending 仍以稳定 ID 提交，不会卡死或重放计数。

新增字段应提供合理默认值。破坏性变更需升级备份版本和数据库迁移；不要直接让旧文件解析成零值覆盖真实数据。

## 国际化与测试

主要界面文本集中在 ARB，动态文字使用 ICU 占位符。资源目录中的声音／壁纸名称保留目录元数据双语映射。新增译文建议用语义键命名，运行 gen-l10n 后再检查两种语言与长文本。

测试覆盖 data、timer、tasks、stats、settings、media、app、reminders、platform 和 review 探针。`flutter test test --no-pub --concurrency=1` 运行主要测试，`flutter test test artifacts/audit/review_regressions_test.dart --no-pub --concurrency=1` 额外运行历史审查回归。原生 SQLite 组件测试需按序执行，避免多个 Flutter 进程竞争 native_assets DLL；纯 JDK 租约与快照测试见 `packages/lumen_timer_guard/test/run_registry_checks.ps1`。自动化与注入端口测试不代表手机通知、突然断电或正式签名已经验证。
