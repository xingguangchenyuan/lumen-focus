# 应用内更新

刻光没有、也不会有「热更新代码」的能力——Flutter release 版的 Dart 代码是 AOT 编译进原生包的，安装后无法替换。这里实现的是**应用内更新**：检查新版本 → 下载 APK → 交给系统安装器覆盖安装。用户数据（SQLite、设置、壁纸）会保留。

## 为什么不是热更新

| 方案 | 可行性 |
|---|---|
| Flutter `hot reload` | 仅开发调试，用户手机上的包没有 JIT 运行时 |
| CodePush 类热补丁 | Flutter 无官方等价物，商店政策也不允许 |
| **下载新 APK 覆盖安装** | **唯一合规、可用的方案，本仓库采用** |
| iOS 自装包 | 系统禁止，只能跳 App Store / TestFlight |

## 已部署的更新通道

| 项 | 值 |
|---|---|
| 清单地址 | `https://entroaxiom.com/lumen/version.json` |
| 安装包目录 | `https://entroaxiom.com/lumen/`（服务器 `/srv/lumen-focus/releases/`） |
| 当前线上版本 | `0.1.6`，versionCode `8`，`lumen-focus-0.1.6.apk` |
| 反代 | 同机 nginx，`location ^~ /lumen/`，无独立证书（复用 `entroaxiom.com`） |
| 缓存策略 | `version.json` → `no-store`；APK → `public, max-age=3600` |
| 目录列表 | 已关闭（403） |
| 回滚备份 | 发布前的清单保存在服务器 `/srv/lumen-focus/backup/` |

构建命令：

```powershell
pwsh -File tool/build_android.ps1 -Mode test -DartDefines 'UPDATE_BASE_URL=https://entroaxiom.com/lumen'
```

发布一个版本：

```powershell
# 1. 递增 pubspec.yaml 的 version（例如 0.1.6+8），构建
pwsh -File tool/build_android.ps1 -Mode release -DartDefines 'UPDATE_BASE_URL=https://entroaxiom.com/lumen'
# 2. 上传 APK 到 /srv/lumen-focus/releases/（先上传、比对 sha256）
# 3. 备份旧 version.json，再原子替换同目录的新 version.json（sha256 必须与上传文件一致）
```

> 变更 nginx 前的备份位于 `/etc/nginx/conf.d/entroaxiom.conf.bak.<时间戳>`，回滚只需还原该文件并 `sudo systemctl reload nginx`。

### 首次引导：老版本必须手动装一次

应用内更新代码是 **0.1.2 才引入的**。因此：

- 已装 `0.1.1` 的设备**不会**自己弹出更新提示，必须手动安装一次 `0.1.2` 或更新的 APK
- 因为 `0.1.2`、`0.1.3`、`0.1.6` 与 `0.1.1` 使用同一生产密钥签名，**直接覆盖安装即可，数据保留**
- 已装 `0.1.2`（versionCode 3）或 `0.1.3`（versionCode 4）的设备会被 `0.1.6`（versionCode 8）正常提示；从这一版起完全依赖应用内更新

线上 `0.1.6` 的 APK SHA-256 为 `b51ee643cd9f72ce011db7c03534b9205d6a9bafba8bf8a1a3710cdcb9cc7436`，可用 `apksigner verify --print-certs` 核对指纹是否为上表的发布证书。

### 生产签名材料

| 项 | 位置 |
|---|---|
| 密钥库 | `C:\Users\xinguangchenyuan\.lumen-signing\lumen-focus.p12` |
| 密码 | 同目录 `lumen-focus-password.dpapi`（DPAPI，仅当前 Windows 用户可解密，**十六进制文本**编码，明文为 UTF-16LE） |
| 别名 | `lumen-focus` |
| 证书指纹 | `FA:F2:E0:09:5F:1D:EE:E7:03:46:62:4F:39:4E:12:A9:F0:ED:F5:3B:FF:06:CB:2E:DA:91:52:30:8C:E8:AD:C8` |

`android/key.properties` 由上述材料生成，已被 `android/.gitignore` 忽略。换机器时密钥库和密码文件必须一起迁移，否则再也做不出可覆盖安装的更新包。

解密密码（PowerShell，值不落盘）：

```powershell
$hex = (Get-Content "$env:USERPROFILE\.lumen-signing\lumen-focus-password.dpapi" -Raw).Trim()
$bytes = [System.Security.Cryptography.ProtectedData]::Unprotect(
  [Convert]::FromHexString($hex), $null,
  [System.Security.Cryptography.DataProtectionScope]::CurrentUser)
[System.Text.Encoding]::Unicode.GetString($bytes)
```

## 发布侧：你需要做什么

### 1. 在网站上放两个文件

```
https://你的域名/lumen/
├── version.json      # 版本清单
└── lumen-focus.apk   # 发布签名 APK
```

必须 **HTTPS**（本地 `localhost` / `127.0.0.1` 例外，方便调试）。清单里的 `apkUrl` 可以是相对路径，会相对 `version.json` 解析。

### 2. `version.json` 格式

```json
{
  "versionCode": 8,
  "versionName": "0.1.6",
  "apkUrl": "lumen-focus-0.1.6.apk",
  "sha256": "b51ee643cd9f72ce011db7c03534b9205d6a9bafba8bf8a1a3710cdcb9cc7436",
  "notes": ["重复任务提醒改由系统接续", "修复任务向下拖动排序"],
  "mandatory": false
}
```

| 字段 | 类型 | 说明 |
|---|---|---|
| `versionCode` | int > 0 | **必填**，必须大于已安装包的 versionCode 才会提示 |
| `versionName` | string | **必填**，展示用，≤ 40 字符 |
| `apkUrl` | string | **必填**，HTTPS 绝对地址或相对路径 |
| `sha256` | 64 位小写十六进制 | **必填**，下载后逐字节校验，不匹配即删除 |
| `notes` | string \| string[] | 可选，更新说明，最多 12 条、每条 ≤ 500 字符 |
| `mandatory` | bool | 可选，默认 `false`。为 `true` 时不显示「忽略此版本」 |

`sha256` 生成：

```powershell
(Get-FileHash lumen-focus-0.1.2.apk -Algorithm SHA256).Hash.ToLowerInvariant()
```

### 3. 签名必须一致

系统只允许**同签名**的 APK 覆盖安装。用 [Android 发布签名](android-signing.md) 里的生产密钥构建，否则用户会遇到 `INSTALL_FAILED_UPDATE_INCOMPATIBLE`。测试签名包只能覆盖测试签名包。

## 客户端侧：构建时注入地址

地址是**编译期常量**（`--dart-define`），不读远端配置、不写死进仓库：

```powershell
flutter build apk --release \
  --dart-define=UPDATE_BASE_URL=https://你的域名/lumen
```

用本机脚本构建时同样可以传：

```powershell
pwsh -File tool/build_android.ps1 -Mode test
```

> 不带 `UPDATE_BASE_URL` 的构建会**完全关闭**更新检查：不联网、不显示入口报错。这是默认安全状态。

## 运行行为

| 场景 | 行为 |
|---|---|
| 启动 | 静默检查，24 小时内最多一次；失败只记日志，不打扰用户 |
| 手动检查 | 「我的 → 关于 Lumen Focus → 检查更新」，总是给出结果 |
| 发现新版本 | 底部抽屉展示版本号、更新说明、下载按钮 |
| 下载中 | 进度条 + 百分比，可关闭抽屉（下载继续） |
| 下载完成 | 校验 SHA-256 → 「立即安装」→ 系统安装器 |
| 未授权安装 | 提示并跳转「安装未知应用」开关；返回时重新读取权限，授权后恢复「立即安装」，不会自动反复跳设置或弹出安装器 |
| 取消系统安装 | 保留已下载且校验通过的 APK，可再次点击安装，不把“已唤起安装器”当成“安装完成” |
| 重新尝试下载 | 先重新核对本地 APK 的大小限制与当前版本清单的 SHA-256；匹配则直接复用，不重复传输，损坏或不同内容则重新下载 |
| 忽略此版本 | 记入本地，同一版本不再提示（`mandatory` 时不可忽略） |
| 网络失败 | 抽屉内错误提示 + 重试按钮 |

## 安全约束

实现里固化了这几条，改动时请勿放宽：

1. **拒绝明文下载**：`apkUrl` 必须是 HTTPS（`localhost` 除外），防止中间人替换安装包。
2. **强制校验和**：`sha256` 必填，不匹配立即删除临时文件并报错。
3. **大小上限**：清单 ≤ 64 KB，安装包 ≤ 512 MB，流式下载超限即中止。
4. **不持久化远端配置**：更新地址只能来自编译期常量。
5. **先写临时文件再改名**：校验通过才落到最终文件名，避免半包被安装。

## 已知取舍

- **新增了 `INTERNET` 权限**：release 清单此前没有该权限（纯离线）。这是应用内更新的必要前提，与 README 里「无运行时内容下载」的表述冲突，已在 README 中更新说明。
- **iOS 未实现**：`ApkInstaller` 在非 Android 平台没有实现，`UPDATE_BASE_URL` 对 iOS 构建无意义。
- **未做增量更新**：每次下载完整 APK（当前约 90 MB）。
- **未做后台静默下载**：只在用户打开抽屉并点「下载更新」后下载，避免偷跑流量。

## 相关代码

- 清单解析、下载与校验：[`lib/core/app_update.dart`](../lib/core/app_update.dart)
- 状态机、节流与忽略版本：[`lib/features/settings/providers/update_provider.dart`](../lib/features/settings/providers/update_provider.dart)
- 更新抽屉 UI：[`lib/features/settings/view/update_sheet.dart`](../lib/features/settings/view/update_sheet.dart)
- 原生安装通道：[`MainActivity.kt`](../android/app/src/main/kotlin/app/lumenfocus/lumen_focus/MainActivity.kt)
- 测试：[`test/settings/app_update_test.dart`](../test/settings/app_update_test.dart)
