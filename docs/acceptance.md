# 验收记录与已知差异

> 更新日期：2026-12-22。线上更新通道仍为 `0.1.6+8`；当前源码版本为 `0.1.7+9`，正式签名 APK 已在本机生成。本文记录候选版本验收状态，不代表 APK 已上传到应用内更新通道或 GitHub Release。

## 本轮实现

- 任务页在日期和任务筛选下方显示当日未完成任务数、这些任务的预估番茄、当天完成的专注番茄和每日目标进度。已完成数来自当天完成的专注记录，重复任务按选中日期过滤。
- 专注页在计时活动时提供快速记事。内容先写入 timer journal，完成、跳过或放弃时再并入现有专注记录；恢复旧 journal 时缺失的备注按空字符串处理，无需数据库迁移。
- 声音混音器可保存最多 6 个命名混音，支持一键应用和删除；场景数据随设置持久化并纳入现有 JSON 备份校验。
- Android 主屏计时小组件显示阶段、剩余时间和可选任务名。运行时由 `Chronometer` 本地倒计时，暂停时显示静态剩余时间，到点后原生 alarm 切回待机卡片。独立 app-private 快照让 launcher 可在 Flutter engine 退出时重新绘制；点按打开专注页。第一版没有暂停／继续按钮。

## 验证

- 完整 Dart 测试套件和 `artifacts/audit/review_regressions_test.dart` 共 491 项通过。任务完成历史测试在滚动后增加一帧等待，避免 sliver 尚未重新布局时触发非命中点击。全量测试中 Drift 在既有重复 `FocusDatabase` 测试构造处打印调试警告，相关测试仍通过。
- `flutter analyze lib test packages` 无问题。默认全项目分析仍会读取本机忽略的 `artifacts/audit/prism_visual_check_test.dart`，报告该文件第 74 行对 Flutter 测试专用 API `handlePopRoute` 的两条 lint 警告。
- Android 正式 APK `0.1.7+9`（versionCode `9`）构建成功，APK 为 90.0 MB。`apksigner` 验证通过，签名证书 SHA-256 为 `FA:F2:E0:09:5F:1D:EE:E7:03:46:62:4F:39:4E:12:A9:F0:ED:F5:3B:FF:06:CB:2E:DA:91:52:30:8C:E8:AD:C8`，与既有正式版本一致；APK SHA-256 为 `ef6cfd608f88b60ad0c5a16e41c1dcdc2549673069ef2c33647d4f658327c3b1`。为绕过此 Windows JDK 的 Gradle loopback 故障，构建进程设置了 `-Djdk.net.unixdomain.tmpdir=D:/dev/cache/jdk-sockets`。构建日志另提示 `app_settings` 仍使用 Flutter 未来将移除支持的 Kotlin Gradle Plugin 接入方式。

## 已知差异和待真机验收

- 主屏小组件已随正式 APK 编译，但当前只读显示及打开应用入口；没有在 launcher 上实测添加、调整尺寸、到期更新或点击后复用当前 task 的行为。Android 真机验收仍待完成。
- Android 悬浮窗／顶部胶囊、常驻通知、锁屏计时、精确闹钟、进程重建和国产 ROM 限制仍需设备验证。当前 Windows 环境没有连接 Android 手机或可用模拟器。
- iOS 尚未构建和签名；iOS Live Activity／灵动岛未实现。iOS 本地通知、相册、音频焦点和真机性能仍待 Mac/Xcode 与设备验收。
- Web 仅作开发验收预览，不具备手机后台服务和锁屏提醒；Web 相册照片只在当前会话保留。
- 固定计划与任务提醒仍限制为最近的 60 条规则，尚无规则配额管理界面。
- 应用继续保持设备本地、无账号和业务云同步的产品定位；跨设备同步没有纳入本轮。
- 10 种本地声音是可混音的原创风格化声景，不是长时实地录音。

## 发布前检查

- `0.1.7+9` 正式 APK 已签名并完成证书核验；将其上传到应用内更新通道仍需按 [应用内更新](app-update.md) 执行上传、SHA-256 比对和清单原子替换。
- 在 Android 真机上检查主屏小组件、通知/闹钟权限、锁屏、进程退出、声音与照片。
- 在 Mac 上完成 iOS 编译、签名和真机验证，并确认 iOS 通知体验。
- 升级或替换 `app_settings` 的旧 Kotlin Gradle Plugin 接入，以适配未来 Flutter 版本。

早期 `0.1.1+2` 的 284 项历史验收结果已过时，不代表当前源码和当前工作树的测试状态。
