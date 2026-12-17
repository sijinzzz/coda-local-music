# Coda 本地音乐：文件夹直读验证方案（不复制）

用户决定：不接受沙盒复制导入。只做文件夹书签引用，直接读原路径播放。

## 验证目标（只验一条链，不碰 Coda 主工程）

选文件夹 → 回调触发 → 生成 security-scoped bookmark → 重启后解析 bookmark → 枚举音频文件 → 原路径播放 → 杀掉 App 再打开仍能播

任何一步失败，都以屏幕日志为准，不再换封装盲改。

## 最小 Demo 设计

- 单屏 SwiftUI App，一个按钮「选择音乐文件夹」，一个日志区，一个歌曲列表，一个播放按钮
- 选择器必须用 UIKit：
  - `UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)`
  - delegate 用强引用持有，不能让 SwiftUI 的临时 coordinator 被释放
  - 只允许选文件夹，不允许单选文件，避免和之前音频导入器混淆
- 回调里按顺序记日志并显示在屏幕上：
  1. `documentPicker:didPickDocumentsAt:` 是否触发，拿到几个 URL
  2. `startAccessingSecurityScopedResource()` 返回 true/false
  3. `bookmarkData(options: .withSecurityScope)` 是否生成，长度多少
  4. `stopAccessingSecurityScopedResource()` 是否调用
  5. bookmark 存入 UserDefaults，重启后 `resolveBookmarkData` 是否成功
  6. `FileManager.enumerator` 是否枚举到音频文件（mp3/m4a/aac/flac/wav/ogg）
  7. `AVPlayer` 用原 fileURL 是否出声，锁屏/后台是否继续
- 元数据用 `AVAsset` 在后台线程读，不在主线程逐首读整文件
- 不写 `library.json`，不复制文件，不改 Coda 播放器

## 通过标准

- 选 3 首歌的文件夹：回调日志完整，列表出现 3 首，点一首能出声
- 杀掉 App 重启：不重新选文件夹，列表还在，能直接播
- 子目录：先只测一层，递归扫描作为第二步，不混在第一次验证里

## 失败标准（出现任一即停，拿日志分析）

- 点「打开」无回调、无日志
- 文件夹无法选中
- bookmark 生成失败或重启后解析失败
- 枚举到 0 个文件
- 能列表但播不出声

失败后不再换选择器封装，先看日志定位是 delegate、权限、bookmark 还是 File Provider 的问题。

## 测试条件（已确认，2026-12-17）

- iPhone，iOS 27.3
- 音乐文件夹在文件 App「我的 iPhone」里
- 约 600 首歌，没有子文件夹，单层平铺
- 用户不接受沙盒复制，必须文件夹书签引用、原路径播放

## 需要用户提供的测试条件

- ~~iPhone 型号和 iOS 版本~~ 已确认：iOS 27.3
- ~~音乐文件夹位置：文件 App 里「我的 iPhone」还是 iCloud 云盘，还是第三方 App 的文件夹~~ 已确认：「我的 iPhone」
- ~~文件夹里大概多少首歌，有没有子文件夹，格式主要是哪些~~ 已确认：约 600 首，无子文件夹；格式按 mp3 / m4a / aac / flac / wav / ogg 过滤
- 之前失败时用的就是这个文件夹吗（待确认）

## 构建方式

用户没有 Mac，Demo 仍走 Codemagic / GitHub Actions 云端 Mac 打未签名 IPA，Sideloadly / AltStore / SideStore 重签名安装。

## Demo 工程（已创建，见 README.md）

独立 App `FolderBookmarkDemo`（Bundle ID `com.zhang.folderbookmarkdemo`），XcodeGen `project.yml` + `codemagic.yaml`，Swift 源码在 `FolderBookmarkDemo/` 下。未在本机编译（无 Mac / Swift 工具链），需在 Codemagic 上第一次构建验证。
