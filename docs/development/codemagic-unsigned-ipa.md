# Codemagic 云端 macOS 编译未签名 IPA

## 1. 用途

GitHub Actions 的 macOS runner 一直排队、没有分配到机器时，可以改用 Codemagic 的云端 Mac 流水线。它只替代“在 macOS 上运行 Xcode 编译”这一步，后续仍然把未签名 IPA 下载回 Windows，用 Sideloadly 和免费 Apple ID 重签名安装。

本仓库根目录的 `codemagic.yaml` 定义了一个未签名 iOS IPA 流水线：

| 配置项 | 值 | 说明 |
| --- | --- | --- |
| Workflow ID | `ios-unsigned-ipa` | Codemagic 里选择的流水线名称 |
| 构建机 | `mac_mini_m2` | Codemagic 提供的云端 Mac mini |
| Xcode | `latest` | 使用平台预装的最新 Xcode |
| Workspace | `ios/CodaIOS.xcworkspace` | Coda iOS 工程工作区 |
| Scheme | `CodaIOS` | iOS App Scheme |
| 构建脚本 | `Scripts/build-ios-ipa.sh` | 关闭签名，编译 `.app` 并打包 IPA |
| 产物 | `build/ios-ipa/*.ipa` | 构建成功后可在 Codemagic 页面下载 |

## 2. 为什么不需要 Apple 证书

这个流水线**不配置**代码签名证书、描述文件或 Apple Developer Team。`Scripts/build-ios-ipa.sh` 使用：

```sh
CODE_SIGNING_ALLOWED=NO
CODE_SIGN_REQUIRED=NO
CODE_SIGN_IDENTITY=""
CODE_SIGN_ENTITLEMENTS=""
```

因此 CI 产出的是未签名 IPA。真正的免费 Apple ID 签名发生在 Windows 端 Sideloadly，和 GitHub Actions 方案一致。

## 3. 在 Codemagic 中接入

1. 打开 Codemagic，使用 GitHub 账号登录并授权仓库访问。
2. 进入 **Applications → Add application**，选择 GitHub 仓库 `sijinzzz/coda-local-music`。
3. 项目类型选择原生 iOS / Native iOS。
4. 选择 `main` 分支，点击扫描配置文件；Codemagic 应识别到根目录的 `codemagic.yaml`。
5. 选择 workflow `Coda Local iOS unsigned IPA`（ID：`ios-unsigned-ipa`）。
6. 点击 **Start new build** 手动触发一次。

注意：

- 手动启动构建不要求配置 Webhook；Webhook 只用于 push / PR 自动触发。
- 如果仓库在 Codemagic 列表里看不到，去 GitHub 的 Applications 授权页面，把 `sijinzzz/coda-local-music` 的访问权限打开。
- 分支匹配使用 `main`，且配置了 `include: true`；仓库默认分支也必须是 `main`。

## 4. 成功后下载 IPA

构建成功后，在 Codemagic 构建页面的 **Artifacts** 区域下载：

```text
build/ios-ipa/CodaLocal-unsigned-<版本号>.ipa
```

把 IPA 拷到 Windows，再用 Sideloadly 连接 iPhone、填写免费 Apple ID 完成侧载。

## 5. 接入与构建排错

### 5.1 Codemagic 识别不到流水线

依次核对：

1. `codemagic.yaml` 必须在仓库根目录，不能放在 `docs/` 或 `.github/` 下。
2. 当前选择的分支是 `main`，且 `main` 上已经推送最新提交。
3. 仓库选择正确：`sijinzzz/coda-local-music`，不要选成旧的 `sijinzzz/Coda`。
4. Workflow ID 是 `ios-unsigned-ipa`，界面显示名称是 `Coda Local iOS unsigned IPA`。
5. `branch_patterns` 中 `pattern: main` 必须带 `include: true`，否则分支可能被排除。

### 5.2 构建启动后看日志

Codemagic 构建日志按顺序检查：

1. **Show build directory and toolchain**：确认克隆目录、Xcode、Swift 版本可用。
2. **Build unsigned iOS IPA**：这里是 `xcodebuild` 编译和打包日志。
3. 如果 `CodaIOS.app` 未找到，说明 Scheme、Workspace 或编译目标有问题。
4. 如果出现 Swift 类型、引用、Target 归属错误，才是源码编译问题，需要根据日志修改工程。

### 5.3 还没开始编译就排队

如果界面一直显示等待构建机、没有进入工具chain步骤，属于 Codemagic 云端 Mac 容量排队；这和 GitHub Actions runner 未分配是同类问题，不是源码报错。此时可稍后重试，或改用 Bitrise / 远程 Mac。

## 6. 与 GitHub Actions 的关系

- `codemagic.yaml` 和 `.github/workflows/ios-ipa.yml` 互不依赖；Codemagic 配置不会触发 GitHub Actions。
- 如果 Codemagic 也长时间排队，说明云端 Mac 资源仍然紧张，下一步可换成 Bitrise 等其他移动 CI，或租小时级远程 Mac。
- Linux 或 Windows 本地不能可靠编译这套 SwiftUI iOS App；没有必要再尝试 APK 转 IPA。

## 7. 当前构建排查顺序

1. 确认远程 `main` 分支是本地库提交；当前提交包含独立 Bundle ID、显示名称和 `Sources/Coda` 下的本地库源码。
2. 在 Codemagic 选择仓库 `sijinzzz/coda-local-music`、`main` 分支和 workflow `ios-unsigned-ipa`，手动启动构建。
3. 先看工具链步骤是否正常分配到 Mac；如果没有进入 `xcodebuild -version`，属于云端机器排队。
4. 进入 `Build unsigned iOS IPA` 后出现的 Swift 类型、引用、Target 归属错误，再按日志修改正式源码。
