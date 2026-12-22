# 应用内更新与发布

更新来源为公开仓库 `saturdayxql/hnd-charge-app` 的 GitHub 最新正式 Release，不需要自建服务器或客户端访问令牌。草稿与预发布版本不用于更新。

## 用户流程

设置 → 检查更新 → 阅读版本、更新说明与 APK 大小 → 下载更新（进度、取消、失败重试）→ 完整性核验 → 安装更新 → 安卓系统安装确认。

Android 8.0 及以上首次安装时按需打开本应用的未知来源安装授权；返回应用后继续安装。Android 7.x 使用系统安全设置中的未知来源开关。下载缓存为应用私有目录，不申请外部存储权限。下载失败时可直接用浏览器打开同一 APK 的下载地址。

下载完毕及调用安装器前，原生接口均校验文件大小、SHA-256、包名、显示版本、严格递增的内部版本号和长期签名。安装通过只读 FileProvider URI 调用系统界面，不进行静默安装。完成的下载会保存到缓存，进程重启后再次校验才可继续安装；未完成下载不恢复断点。

## 每次正式发布

1. 在 `pubspec.yaml` 提高显示版本和内部版本号，例如从 `1.0.0+2` 更新到 `1.1.0+3`（示例，不代表已确定下一版）。同一显示版本不要重复使用不同 Release 标签；应用内比较以内部版本号为准。
2. 完成测试和真机验收。由维护者自行提交、推送待发布源码。
3. 使用现有长期密钥构建单 arm64 release APK。签名密码只在本机输入，不写入源码或公开文件。保留调试符号。
4. 确定 APK 最终文件名，再运行以下 PowerShell 7 命令（版本、文件路径及上一内部版本号按实际替换）：

```powershell
& '.\scripts\New-UpdateManifest.ps1' `
  -ApkPath '你的APK完整路径.apk' `
  -VersionName '1.1.0' -VersionCode 3 -PreviousVersionCode 2 `
  -AndroidSdk $env:ANDROID_HOME
```

脚本先读取 APK 实际版本、架构、最低系统版本及签名，确认无误后在 APK 所在目录生成 `update.json` 和 `SHA256SUMS.txt`。生成后如重建、改名或替换 APK，必须重新生成清单。

5. 在 GitHub 创建标签为 `v1.1.0` 的正式 Release（按实际版本替换）。更新说明写在 Release 正文，APP 会展示该正文。
6. 同一 Release 附加三个资源：**最终命名的 APK、update.json、SHA256SUMS.txt**。APP 不读取自动生成的源码 ZIP/TAR，也不会猜测缺失的校验值。
7. 建议先在草稿中上传齐全、核对后再发布，确保新版本可见时 APK 与清单同时可用。
8. 在装有较早版、同包名且同长期签名的手机上，验证发现更新、下载、取消重试、权限拒绝/允许及最终覆盖安装。不能用同内部版本号的 APK 验证更新安装。

## update.json 格式

```json
{
  "schemaVersion": 1,
  "packageName": "io.github.saturdayxql.henongcharge",
  "versionName": "1.1.0",
  "versionCode": 3,
  "releaseTag": "v1.1.0",
  "abi": "arm64-v8a",
  "minSdk": 24,
  "apkName": "henong-charge-v1.1.0-arm64-v8a.apk",
  "sizeBytes": 123456,
  "sha256": "由脚本填入的64位十六进制SHA256"
}
```

以上大小和哈希是格式示例，不可直接发布。下载 URL 来自该 Release 中同名 APK 资源，并限定为本仓库的 HTTPS 地址；下载跳转仅接受 GitHub 官方资源域名。

## 兼容边界

- 现有不带设置页的旧版本须手动安装一次带此功能的新版本，之后才能使用应用内更新。
- 早期 `v1.0.0` 没有 `update.json`；当其不高于当前显示版本时可判定未发现更新。若较新的正式版本缺少有效清单，检查会明确失败，不进行未经校验的应用内安装。
- GitHub 限流、网络失败、连接或下载超时均保留重试入口，不在 APK 中嵌入 GitHub Token。
- 本轮测试构建脚本仍固定 `1.0.0+2`，用于手动覆盖验收设置页；正式发布必须先提高版本，并使用相应正式构建流程。
- Android 系统权限页与安装器行为需真机验证；普通 Flutter 组件测试无法替代系统安装流程验证。
