# 刻光 · Lumen Focus

基于《番茄钟 App 前端执行方案》的 Flutter 手机应用。任务与专注记录保存在设备数据库，无账号或业务云同步；应用可在启动时检查你自建站点上的版本清单，用户主动更新时再下载 APK（可在构建时关闭）；不会上传任务或专注数据。Android 已配置系统备份／迁移排除规则，具体执行受系统和厂商影响；iOS 系统备份由设备设置管理。提供 Android、iOS 工程；Web 仅用于开发验收预览。

当前源码版本 **0.1.7+9**（Android versionCode `9`），更新内容见 [0.1.7 发布说明](docs/release-v0.1.7.md)。Android 正式签名安装包通过应用内更新渠道分发（`https://entroaxiom.com/lumen/`，发布步骤见 [应用内更新](docs/app-update.md)）；历史 `v0.1.1` Release 页面保留。证书指纹、校验方法和测试版迁移步骤见 [Android 发布签名](docs/android-signing.md)。签名私钥、密码和机器本地构建产物不纳入 Git 仓库。

## 快速开始

建议使用项目实际验证的 Flutter 3.50 / Dart 3.14，Android SDK 36、JDK 21。Android 最低 API 24，iOS 最低版本以工程和插件要求为准（13+）。依赖版本由 `pubspec.lock` 固定。

```sh
flutter pub get
flutter run
```

通用环境可直接使用 `flutter` 命令，不必设置上述本机路径。首次运行依次介绍专注节律、选择壁纸、设置每日目标；每一步均可跳过。允许通知不是使用应用的前提。

## 已实现的主要功能

- 专注／短休息／长休息、精确截止时间、暂停继续、严格模式、自动阶段、轮次管理、持久化恢复和幂等结算；活动专注中可快速记下想法，内容保存进本次会话且不打断计时。
- 刻度表盘、端点拖动、滑动切换、长按放弃、双击沉浸、常亮和防烧屏位移、评分与备注。
- 四个保留状态的标签页；任务、清单、子任务、优先级、日期、重复规则、提醒、排序、侧滑、删除前确认与删除撤销。任务页摘要展示当日未完成项、预估番茄、今日已完成专注番茄和目标进度。支持标题／备注跨日期搜索、按完成月份分组（每批 100 项）、多选移动清单／调整日期，以及下次重复规则日期。
- 日／周／月／年统计、24 小时时段图、清单占比、年度热力图、专注时间线与手动补记。
- 四种目标、定时计划、连续达成、徽章和每天一次的达成庆祝。
- 14 张内置壁纸及缩略图、相册裁剪、专注／休息独立背景、预处理模糊、实时预览、自动取色与对比度处理。
- 10 种本地声音独立混音、可保存一键切换的声音场景、主音量、休息暂停、3 种提示声、滴答开关。
- 时间预设、显示／语言／主题设置、权限入口、JSON 备份导入导出、带输入确认的数据清空。
- 全应用交互振动统一遵守实时开关，关闭当次操作立即静音；开源许可按组件归类、名称优先搜索、按需展开完整可选中文本。
- 本地预约通知、Android 常驻计时通知及暂停／继续、iOS 通知和相册原生配置。
- Android 后台计时显示：「设置 → 显示 → 后台计时显示」可选择顶部胶囊或悬浮小窗；主屏还可放置计时小组件，显示阶段、剩余时间和可选任务名，点击打开专注页。新安装默认使用顶部胶囊，首次引导会一并引导授权；胶囊和悬浮窗需要「显示在其他应用上层」权限，未授权不影响原有计时与提醒，随时可改回关闭。小组件不需要该权限。

原方案的完成程度、验收证据和待真机事项见 [验收与差异](docs/acceptance.md)。应用内更新的发布方式、`version.json` 格式与安全约束见 [应用内更新](docs/app-update.md)。

## 构建与检查

本机 Android 构建脚本（Windows）可以按本机安装情况用参数指定 Flutter、Android SDK、JDK 与 Pub 缓存路径；不传时使用作者本机的默认路径。通用环境可直接使用 Flutter 命令，不必设置这些路径。

```powershell
pwsh -File tool/build_android.ps1 -Mode test
```

`test` 明确生成优化测试 APK，使用测试身份并在文件名、版本后缀和 Manifest 标识，不等同于正式发布。`debug` 供开发；`release` APK 或 `release -Artifact aab` 必须提供真实生产密钥，缺失或 Android Debug 身份会拒绝构建，不自动回退。可用独立属性文件 `-SigningProperties`，或配置 `LUMEN_RELEASE_STORE_FILE`、`LUMEN_RELEASE_STORE_PASSWORD`、`LUMEN_RELEASE_KEY_ALIAS`、`LUMEN_RELEASE_KEY_PASSWORD`；密钥和密码应在仓库外安全管理。脚本退出时还原调用进程的全部相关环境变量。

脚本默认路径均来自本机已验证安装，也可以通过参数替换。JNI 需要 CMake 与 Ninja；本机复用了 Visual Studio 的 CMake 4.2.3 / Ninja 1.12.1，并将 CMake 路径写入被版本库忽略的 Android 本地配置。Kotlin 增量缓存已在项目内关闭，避免 Windows 跨盘／中文路径缓存键失败。

通用检查命令：

```powershell
flutter analyze
flutter test test artifacts/audit/review_regressions_test.dart --concurrency=1
flutter build apk --debug
# 正式发布包：必须先配置真实生产签名，缺密钥会明确失败。
flutter build apk --release
```

Android 各库模块统一用已安装的 SDK 36 编译，保留各自的 `minSdk`，避免音频插件单独要求下载 SDK 35。通知插件使用 22.3.3 系列以匹配 SDK 36；所用预约、权限、设置跳转和自定义提示音 API 均保留。Android 仓库沿用了本机已有 Flutter 项目的 Maven 镜像配置；可以根据自己的网络删除镜像并保留官方仓库。

中文目录启用了 `android.overridePathCheck=true`。发布 AOT 编译器仍有 Unicode 路径限制，因此脚本会把源码同步到 Flutter 相邻的受保护英文构建目录，保留独立缓存，成功后将 APK 复制回原工程的构建输出；原目录仍是编辑源。同步只允许在匹配项目所有权标记的目录内进行，不修改全局 Flutter SDK 或包缓存。

### 数据模型修改

编辑 `lib/data/database.dart`，增加数据库版本及迁移，再生成代码：

```powershell
dart run build_runner build --force-jit --build-filter=lib/data/database.g.dart
```

Windows 中文路径下，生成器 AOT 模式曾报文件写入错误；这里显式使用 JIT。生成文件已保留在源码中，普通运行不需再次生成。

### 双语文案

文案位于 `lib/l10n/app_zh.arb` 与 `app_en.arb`，执行 `flutter gen-l10n`。共享扩展 `context.l10n` 提供生成接口；新增文案优先使用有语义的键和 ICU 占位符。`tool/extract_localizations.py` 与 `tool/migrate_dynamic_localizations.dart` 仅用于冻结代码后的批量迁移，不要在其他人编辑同一文件时运行。

### Web 开发预览

```powershell
flutter build web --no-web-resources-cdn
python tool/serve_preview.py
# 浏览器打开 http://127.0.0.1:8765
```

Web 使用 SQLite Wasm，必须通过 HTTP 服务访问，不能双击 HTML。预览服务提供所需隔离响应头。浏览器不能代替手机验证锁屏通知、前台服务、常亮、系统裁剪和音频焦点。Web 相册图片仅保留于当前会话，手机端图片会持久化。

## 扩展方式

目录和可替换接口见 [架构说明](docs/architecture.md)。页面只读取 provider／仓库接口；平台提醒、计时副作用和壁纸存储均有单独边界。新增功能时不需要重写四个主页面。

## 资源

刻光的应用代码采用 [GPL-3.0](LICENSE) 授权。底栏和液态玻璃基于 FlClash v0.9.6 使用的 [prism_ui](https://github.com/chen08209/prism_ui/tree/be311026e8951345a39a9152559aa924fd9dc021)，本地适配说明见 [NOTICE](packages/prism_ui/NOTICE)。

壁纸来源、授权和原始声音生成方式见 `tool/media/README.md` 与 `media_manifest.json`。字体授权随 `assets/fonts/` 保存。应用图标可通过 `tool/create_app_icons.py` 重建。
