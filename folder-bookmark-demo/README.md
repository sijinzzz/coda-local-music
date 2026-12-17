# FolderBookmarkDemo

最小验证 Demo：只验证一件事——**iPhone 上选一个音乐文件夹，用 security-scoped 书签引用原路径播放，不复制文件。**

不碰 Coda 主工程，不复制 Coda 仓库的任何代码。这是一个从零写的独立 App。

- App 名：FolderBookmarkDemo
- Bundle ID：`com.zhang.folderbookmarkdemo`（独立，不会覆盖手机上已装的原版 Coda）
- 部署目标：iOS 16.0
- 测试条件（已确认）：iPhone，iOS 27.3；音乐文件夹在文件 App「我的 iPhone」里；约 600 首歌；没有子文件夹，单层平铺

## 验证链（屏幕日志会按顺序记录每一步）

```
选择音乐文件夹
  → documentPicker:didPickDocumentsAt: 回调触发
  → startAccessingSecurityScopedResource()
  → bookmarkData(withSecurityScope) 生成并存入 UserDefaults
  → 用刚保存的书签重新解析并单层枚举（mp3/m4a/aac/flac/wav/ogg）
  → 后台异步读元数据，每 20 首批量更新 UI
  → AVPlayer 用原 fileURL 播放（AVAudioSession playback，后台/锁屏继续）
  → 杀掉 App 重启：自动解析书签，不用重新选文件夹，直接播
```

## 文件结构

```
project.yml                  XcodeGen 工程定义（改这里，不要手改 .pbxproj）
codemagic.yaml               Codemagic 构建：xcodegen + xcodebuild archive，打未签名 IPA
README.md                    本文件
VERIFICATION_PLAN.md         验证方案、通过/失败标准
FolderBookmarkDemo/
  FolderBookmarkDemoApp.swift  入口，持有唯一的 FolderBookmarkStore
  ContentView.swift            单屏 UI：状态卡、正在播放、选文件夹按钮、日志区、歌曲列表
  FolderBookmarkStore.swift    验证链总控：选文件夹、书签、枚举、元数据、播放
  FolderPickerDelegate.swift   UIDocumentPickerDelegate 单例（强持有，绝不是 SwiftUI 临时 coordinator）
  Logger.swift                 屏幕日志（带时间戳，可复制）
  Song.swift                   歌曲模型：id 用文件路径，避免整数 ID 碰撞
  MetadataLoader.swift         AVAsset 后台读 title/artist/duration，每 20 首一批
  PlayerService.swift          AVPlayer 原路径播放 + AVAudioSession + 锁屏 Now Playing
  Info.plist                   UIBackgroundModes=audio 等
```

## 关键设计（针对之前失败的点）

- **Delegate 强持有**：`FolderPickerDelegate.shared` 是单例，App 生命周期内一直存在。之前“点打开没反应”的一个可能原因就是 delegate 被临时 coordinator 释放。
- **只选文件夹**：`UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)`，不选单个文件，不和之前的音频导入器混淆。
- **书签是唯一持久化**：只存 `bookmarkData` 到 UserDefaults，不存原始 URL、不存文件路径、不写 `library.json`。
- **600 首不卡 UI**：枚举只做单层 `contentsOfDirectory`，先显示文件名；元数据在后台 `Task` 里读，每 20 首回主线程更新一次；绝不 `Data(contentsOf:)` 整文件读入内存。
- **播放时重新解析书签**：枚举时开的 security scope 在枚举完就关了，播放时重新解析书签、重新 `startAccessing`，播完保持 scope 直到换文件夹。

## 在 Codemagic 上构建

1. 把这个文件夹推到一个 GitHub 仓库（公开或私有都可以，Codemagic 能读到就行）。
2. 在 Codemagic 里添加该应用，选 iOS，工作流选 `ios-unsigned-ipa`（`codemagic.yaml` 已定义）。
3. 点 **Start new build**，或 push 一次触发构建。
4. 构建成功后，在 Artifacts 里下载：
   - `FolderBookmarkDemo-unsigned.ipa`（未签名）
   - `build/xcodebuild-archive.log`（构建日志，出错时先看它）
5. 如果构建失败：不要只修第一条 `error:` 就重推。先把日志里全部 `error:` 一次性列出来，修完再推一次。

本地有 Mac 的话也可以直接跑（不需要 Codemagic）：

```bash
brew install xcodegen
xcodegen generate
open FolderBookmarkDemo.xcodeproj
```

## 重签名安装（免费 Apple ID）

未签名 IPA 不能直接装，必须用自己的 Apple ID 重签，三种工具任选其一：

- **Sideloadly**（电脑端，Windows / Mac）：把 iPhone 连电脑，拖入 IPA，用 Apple ID 签名安装。
- **AltStore**：电脑装 AltServer，手机装 AltStore，通过它安装 IPA。
- **SideStore**：手机端自签，不依赖电脑常驻服务。

装完后第一次打开若提示“不受信任的开发者”，去 **设置 → 通用 → VPN 与设备管理** 里信任自己的 Apple ID。

## 真机测试清单

按顺序测，任何一步失败都先点「复制日志」把日志发回来，不要直接换方案：

- [ ] 1. 打开 App，日志里应有 “App 启动：UserDefaults 里没有书签” 或 “找到已保存的书签”
- [ ] 2. 点「选择音乐文件夹」，在文件 App 里选「我的 iPhone」下的音乐文件夹（约 600 首，无子文件夹），点「打开」
- [ ] 3. 日志里应依次出现：回调触发、拿到 1 个 URL、`startAccessing=…`、bookmark 生成成功及长度、书签已存入、解析书签成功、枚举完成、过滤完成（音频约 600 首）
- [ ] 4. 列表出现歌曲，先显示文件名，元数据分批补上标题/歌手/时长，UI 不卡
- [ ] 5. 点一首歌，能出声；锁屏后继续播；按暂停/播放正常
- [ ] 6. 杀掉 App（上滑关闭），重新打开：不用重新选文件夹，列表还在，点一首直接播
- [ ] 7. 如果第 3 步出现 “点打开没反应 / 无回调 / 书签失败 / 枚举 0 首”，把完整日志复制出来发回

## 通过 / 失败标准

- **通过**：上面 1–6 全过。
- **失败**：任一步失败即停，以屏幕日志为准定位是 delegate、权限、书签还是 File Provider 的问题，不再换选择器封装盲改。

## 已知风险（未编译，无法保证）

- 本机没有 Mac / Swift 工具链，**没有编译过**，不能保证一次构建通过；`project.yml` / `codemagic.yaml` 的语法、XcodeGen 版本、Codemagic 的 `xcode: latest` 镜像都需要在云端第一次构建时验证。
- iOS 27.3 下 `UTType.folder` + `UIDocumentPickerViewController(asCopy: false)` 的文件夹选择行为、以及「我的 iPhone」本地文件夹的 File Provider 行为，是本次验证真正要测的不确定点；之前在旧版本上连续失败的正是这一环。
- FLAC 元数据：`AVAsset.commonMetadata` 能读大部分 FLAC 的标题/歌手，但个别文件可能读不到，会回退显示文件名，不影响播放。
- 免费签名下 App Group 不可用，但本 Demo 不用 App Group、不做小组件，所以不受影响。
