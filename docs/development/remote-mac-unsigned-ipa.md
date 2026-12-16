# 远程 Mac 编译未签名 IPA 步骤（无本地 Mac）

## 1. 适用场景

GitHub Actions 或 Codemagic 都分不到云端 Mac 时，可以租一台远程 Mac 完成编译。远程 Mac 只负责运行 Xcode / `xcodebuild` 生成未签名 IPA；IPA 下载回 Windows 后，仍用 Sideloadly 和免费 Apple ID 重签名安装到 iPhone。

这套流程不需要本地 Mac，也不需要付费 Apple Developer 账号。

## 2. 先选远程 Mac

| 选择项 | 建议 | 原因 |
| --- | --- | --- |
| 机器类型 | 真 macOS 远程桌面或 SSH 实例 | SwiftUI iOS App 必须在 Apple 工具链上编译；Windows/Linux 本地不可替代 |
| Xcode | 优先选预装 Xcode，或允许安装 Xcode / 有管理员权限 | Xcode 体积很大，预装能节省首次等待时间 |
| 使用时长 | 一次性出包选按小时、按天计费的共享 Mac | 专用云 Mac 实例常带最短租期，成本更高，不适合临时跑一次 |
| 文件传输 | 支持下载文件、共享文件夹、云盘或 SCP | IPA 必须从远程 Mac 传回 Windows |
| 系统版本 | macOS 15 或更新版本 | 便于运行当前 Xcode 和 iOS 16+ 工程 |

> 不建议在 Windows 上折腾黑苹果虚拟机：稳定性差、工具链容易缺组件，也不符合 Apple 系统许可的常规使用方式。

## 3. 远程 Mac 上的命令行出包流程

### 3.1 打开终端，确认 Xcode 可用

在远程 Mac 打开 Terminal，执行：

```sh
xcodebuild -version
swift --version
```

如果提示 `xcodebuild: command not found`，先安装 Xcode 或命令行工具：

```sh
xcode-select --install
```

若服务商提供的是管理员账号，也可以从 App Store 安装 Xcode。

### 3.2 拉取仓库

仓库是公开仓库，不需要在远程 Mac 上配置 GitHub Token：

```sh
git clone https://github.com/sijinzzz/coda-local-music.git
cd coda-local-music
```

如果远程 Mac 浏览器下载了源码压缩包，也可以解压后进入对应目录。

### 3.3 确认 Workspace 和 Scheme

```sh
xcodebuild -workspace ios/CodaIOS.xcworkspace -list
```

应能看到 Scheme：`CodaIOS`。

### 3.4 运行现有构建脚本

仓库根目录执行：

```sh
bash Scripts/build-ios-ipa.sh
```

脚本会完成这些事：

1. 使用 `ios/CodaIOS.xcworkspace` 和 `CodaIOS` Scheme；
2. Release 配置、`generic/platform=iOS`；
3. 关闭代码签名：`CODE_SIGNING_ALLOWED=NO`；
4. 编译生成 `CodaIOS.app`；
5. 按 `Payload/CodaIOS.app` 结构打包成 IPA。

### 3.5 查看产物

```sh
ls -lh build/ios-ipa
unzip -l build/ios-ipa/*.ipa
```

成功产物路径类似：

```text
build/ios-ipa/CodaIOS-unsigned-0.0.0.ipa
```

IPA 压缩包里应能看到：

```text
Payload/CodaIOS.app
```

## 4. Xcode 图形界面备用流程

如果远程 Mac 桌面可用，也可以用 Xcode 操作：

1. 在 Xcode 欢迎页选择 **Clone Git Repository**，填入：
   ```text
   https://github.com/sijinzzz/coda-local-music.git
   ```
2. 打开 `ios/CodaIOS.xcworkspace`。
3. 顶部 Scheme 选择 `CodaIOS`。
4. 目标设备选择 `Generic iOS Device`。
5. 菜单 **Product → Build**。
6. 编译成功后，在 DerivedData 的 `Build/Products/Release-iphoneos/` 目录找到 `CodaIOS.app`。
7. 手动打包：

```sh
mkdir -p /tmp/ipa-stage/Payload
cp -R <CodaIOS.app 的实际路径> /tmp/ipa-stage/Payload/
cd /tmp/ipa-stage
zip -rq ~/Desktop/CodaIOS-unsigned.ipa Payload
```

> 未签名侧载包建议用 **Build** 后手动打包；不要依赖需要签名配置的 Archive 流程。

## 5. 把 IPA 传回 Windows

任选一种服务商支持的方式：

| 方式 | 操作 |
| --- | --- |
| 远程桌面共享文件夹 | 把 `build/ios-ipa/*.ipa` 复制到共享目录，Windows 端直接读取 |
| 浏览器下载 | 在远程 Mac 浏览器打开本地文件管理器，下载 IPA 到会话可导出目录 |
| 云盘 | 远程 Mac 上传到网盘，Windows 再下载 |
| SCP | 远程 Mac 支持 SSH 时，在 Windows PowerShell 执行 `scp` 拉取 IPA |

SCP 示例（地址、用户名、路径按远程 Mac 服务商信息替换）：

```sh
scp user@remote-mac:~/coda-local-music/build/ios-ipa/*.ipa ./
```

## 6. Windows 端 Sideloadly 安装

1. iPhone 用数据线连接 Windows，手机上选择信任此电脑。
2. iPhone 开启开发者模式：**设置 → 隐私与安全性 → 开发者模式**。
3. Windows 打开 Sideloadly。
4. 把远程 Mac 产出的 IPA 拖入 Sideloadly。
5. 填写免费 Apple ID，开始签名安装。
6. 安装完成后，如系统提示未信任开发者，到 **设置 → 通用 → VPN 与设备管理** 信任对应描述文件。

免费 Apple ID 侧载限制：App 通常 7 天后需要重新签名；同一免费账号最多同时保留 3 个侧载 App。

## 7. 常见排错

| 现象 | 处理方向 |
| --- | --- |
| `xcodebuild: command not found` | 安装 Xcode 或命令行工具，执行 `xcode-select --install` |
| 找不到 `CodaIOS` Scheme | 先跑 `xcodebuild -workspace ios/CodaIOS.xcworkspace -list`，确认 Workspace 路径和 Scheme |
| `CodaIOS.app not found` | 检查 DerivedData 下 `Build/Products/Release-iphoneos/` 是否生成 App；记录 `xcodebuild` 报错 |
| 提示开发团队 / 描述文件 | 本流程不应配置证书；确认仍使用 `Scripts/build-ios-ipa.sh` 的无签名参数，不要手动开启自动签名 |
| Swift 类型、引用、Target 报错 | 这是源码编译问题，不再是 runner 分配问题；把完整 `xcodebuild` 日志带回修改 |
| 远程 Mac 无法导出文件 | 换共享文件夹、云盘或 SCP；优先选择支持文件下载的服务商 |

## 8. 和其他方案的关系

- `codemagic.yaml` 是云端 CI 方案；远程 Mac 是备用的交互式 macOS 方案。
- 远程 Mac 可以看到完整 Xcode 界面，也能排查模拟器或工程配置问题；缺点是需要付费和远程传输文件。
- 如果后续要长期迭代本地音乐库、115 网盘接入和真机调试，本地二手 Mac mini 会比反复租远程 Mac 更省心。
