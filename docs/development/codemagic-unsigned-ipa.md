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
5. 选择 workflow `Coda iOS unsigned IPA`（ID：`ios-unsigned-ipa`）。
6. 点击 **Start new build** 手动触发一次。

## 4. 成功后下载 IPA

构建成功后，在 Codemagic 构建页面的 **Artifacts** 区域下载：

```text
build/ios-ipa/CodaIOS-unsigned-<版本号>.ipa
```

把 IPA 拷到 Windows，再用 Sideloadly 连接 iPhone、填写免费 Apple ID 完成侧载。

## 5. 失败时看哪里

Codemagic 构建日志按顺序检查：

1. **Show Xcode and Swift toolchain**：确认云端 Mac 上 Xcode、Swift 版本可用。
2. **Build unsigned iOS IPA**：这里是 `xcodebuild` 编译和打包日志。
3. 如果 `CodaIOS.app` 未找到，说明 Scheme、Workspace 或编译目标有问题。
4. 如果出现 Swift 类型、引用、Target 归属错误，才是源码编译问题，需要根据日志修改工程。

## 6. 与 GitHub Actions 的关系

- `codemagic.yaml` 和 `.github/workflows/ios-ipa.yml` 互不依赖；Codemagic 配置不会触发 GitHub Actions。
- 如果 Codemagic 也长时间排队，说明云端 Mac 资源仍然紧张，下一步可换成 Bitrise 等其他移动 CI，或租小时级远程 Mac。
- Linux 或 Windows 本地不能可靠编译这套 SwiftUI iOS App；没有必要再尝试 APK 转 IPA。

## 7. 首次排查顺序

1. 先跑当前上游基线，确认 Codemagic 的 Mac 能完成编译和打包。
2. 基线出包后，再把 `LocalLibraryDraft-v2/` 中的本地音乐库草稿接入正式 `Sources` 目录。
3. 第二次云端构建再处理本地库相关的编译报错。
