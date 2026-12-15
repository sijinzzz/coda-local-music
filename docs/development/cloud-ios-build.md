# 云端 Mac 编译 iOS IPA 方案（无本地 Mac）

## 1. 结论

不买 Mac 也能把 Coda 编成 IPA：GitHub Actions 的 `macos-26` 自带 Xcode，
在云端 Mac 上跑 `xcodebuild` 编译出**未签名 IPA**；下载回 Windows 后，用
Sideloadly 接 iPhone，以免费 Apple ID 重新签名安装。

本仓库已准备好两个配套文件：

| 文件 | 作用 |
| --- | --- |
| `.github/workflows/ios-ipa.yml` | 手动触发的云端编译流水线，编译完成后上传 IPA 产物 |
| `Scripts/build-ios-ipa.sh` | 在 macOS runner 上构建 `CodaIOS.app`，打包成 `Payload/*.ipa` |

> 这套流水线还没在真实 runner 上跑过；云主机是 Linux，只能做脚本语法和 YAML 校验。
> 首次编译出现的报错，需要把 Actions 日志拉回来逐条改。

## 2. 流程划分

```
本地云主机（准备代码、提交、改报错）
        │  git push 到 GitHub 公开仓库
        ▼
GitHub Actions macOS runner（Xcode 26.3，云端 Mac）
        │  xcodebuild 编译 CodaIOS，关闭本地签名
        ▼
未签名 IPA 工件（Actions 页面下载）
        │  拷到 Windows
        ▼
Sideloadly：免费 Apple ID 重签名 + 数据线安装到 iPhone
```

## 3. 哪些事我能做，哪些必须你配合

| 事项 | 我这边能否完成 | 说明 |
| --- | --- | --- |
| 写编译脚本、workflow、接入文档 | 已完成 | 即本目录两个文件 |
| 整理提交内容、把 v2 草稿归位到 `Sources/Coda` | 可以 | 草稿进入 target 后再让云端编译 |
| 根据编译日志改 Swift 代码 | 可以 | 你把 Actions 报错贴回来，或授权我读取日志 |
| 登录你的 GitHub 账号、创建仓库、推送代码 | **需要你的授权** | 云主机当前没有 GitHub 登录态；要么走浏览器设备码 `gh auth login`，要么你提供 Personal Access Token |
| 触发 Actions、下载 IPA | 需要账号在仓库里操作 | 登录后我可以用 `gh` 代跑；你也可以在网页上手动点 Run workflow |
| Windows 上 Sideloadly 签名、连 iPhone 安装 | 必须在你的电脑/手机上做 | 免费 Apple ID：安装的 App 7 天后需重新签名，同一账号最多侧载 3 个 App |

## 4. 首次操作步骤

### 4.1 仓库与授权（二选一）

**方式 A：设备码登录（推荐）**

在云主机终端执行 `gh auth login`，选择 GitHub.com → HTTPS → 浏览器设备码登录；
把网页上显示的一次性验证码输入你的手机或电脑浏览器，授权完成后即可推送和触发流水线。

**方式 B：自建仓库 + Token**

你在 github.com 新建仓库（建议 Public），生成一个有 `repo` 权限的 Personal Access Token，
把远端地址交给云主机推送。

仓库建议公开的原因：

- Coda 本体是 AGPL-3.0-or-later，修改后分发本就要求开源源码；
- 公开仓库的 GitHub Actions 免费额度包含 macOS runner；私有仓库的 macOS 分钟按更高倍率扣费，容易超额。

### 4.2 推送代码

仓库根目录执行（远端地址替换成你的仓库）：

```sh
git init
git add .
git commit -m "Coda with local-library drafts; add macOS CI IPA pipeline"
git branch -M main
git remote add origin https://github.com/<你的账号>/<仓库名>.git
git push -u origin main
```

### 4.3 触发云端编译

GitHub 仓库页面：**Actions → iOS Unsigned IPA → Run workflow**。
首次先编译未改动的上游 Coda，确认流水线本身能出包；基线绿色之后，再把
`LocalLibraryDraft-v2/` 里的草稿文件按 `README-接入说明-v2.md` 归位，提交后重新跑流水线。

### 4.4 下载并侧载

1. Actions 运行完成后，在运行页面底部 **Artifacts** 下载 `CodaIOS-unsigned-ipa` 压缩包。
2. Windows 上打开 Sideloadly，IPA 拖入，填免费 Apple ID，数据线连 iPhone，开始签名安装。
3. iPhone「设置 → 通用 → VPN 与设备管理」里信任对应的开发者描述文件。

## 5. 编译顺序建议

不要一上来就把本地库草稿加进编译，否则基线报错和草稿报错混在一起难排查：

1. **基线编译**：只提交上游源码 + 流水线文件，确认 `xcodebuild` 能出 `.app` 和 IPA。
2. **接入 v2 草稿**：按接入说明新增 `LocalTrackRecord`、`LocalLibraryStore`、
   `LocalLibraryView`、`Track+Local`，再改 `PlayerService` 和导航锚点。
3. **第二次云端编译**：拉日志修类型、引用、target 归属问题。
4. **真机验证**：按 v2 README 第四节清单测导入、去重、播放、切歌、后台/锁屏、飞行模式。

## 6. 已知限制

- 云端 runner 没有 Xcode GUI，不能点模拟器调试；所有判断来自 `xcodebuild` 日志和产物。
- IPA 在 CI 阶段不签名；真正签名发生在 Sideloadly 一侧，免费证书 7 天过期需续签。
- 本地曲目 `localFileURL` 不参与队列持久化，App 重启后需重新从本地库点播放（阶段一已知项）。
- 115 网盘板块尚未动工；云端编译流水线同样适用于阶段二产物。
