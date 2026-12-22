# Android 发布签名

从 `v0.1.1` 开始，GitHub Releases 中的 Android APK 使用刻光专用发布密钥签名。发布版版本名为 `0.1.1`，版本码为 `2`，包名为 `app.lumenfocus.lumen_focus`，最低 Android 7.0（API 24）。

## 公开证书

- 证书主体：`CN=Lumen Focus`
- 公钥：RSA 2048 位
- 证书 SHA-256 指纹：

```text
FA:F2:E0:09:5F:1D:EE:E7:03:46:62:4F:39:4E:12:A9:F0:ED:F5:3B:FF:06:CB:2E:DA:91:52:30:8C:E8:AD:C8
```

公开证书仅用于验证签名，不含私钥。发布私钥、密码和本机加密密码文件不进入 Git 仓库，也不作为 Release 附件。

## 下载与核验

下载 [v0.1.1 Release](https://github.com/xingguangchenyuan/lumen-focus/releases/tag/v0.1.1) 中的 `lumen-focus-0.1.1-android.apk`，并通过 `SHA256SUMS.txt` 核对文件是否完整。

本版本 APK 的 SHA-256：

```text
130001d215521369c9b6952a88742d81ac060a5da89eed727b4184bf488222bb
```

已安装 Android SDK Build Tools 的用户可执行：

```sh
apksigner verify --verbose --print-certs lumen-focus-0.1.1-android.apk
```

应验证成功，且 `Signer #1 certificate SHA-256 digest` 与上述指纹一致。文件 SHA-256 和证书指纹用途不同：前者校验安装包字节，后者标识发布密钥。

## 从测试版迁移

之前的 `0.1.1-test` 使用 Android Debug 测试密钥，无法由此次发布签名直接覆盖。先在「设置 → 数据与备份」导出 JSON，将备份保存到应用外，再卸载测试版、安装发布版并导入备份。

后续 Android 更新应沿用同一发布密钥并递增版本码，以便覆盖安装并保留数据。Android 0.1.2 及更新版本可通过应用内更新通道检查并安装 APK；已装 0.1.1 的设备需手动安装一次较新版本，详见 [应用内更新](app-update.md)。悬浮小窗、顶部胶囊、主屏计时小组件和系统后台提醒仍需在目标真机上验证；iOS 尚未构建发布安装包，更新须通过 App Store 或 TestFlight。
