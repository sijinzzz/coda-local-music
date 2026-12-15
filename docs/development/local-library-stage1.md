# 阶段一：本地音乐库（文件导入 → 标签解析 → 列表 → 本地播放）

> 目标：在 Coda 源码基础上新增一个「本地文件」板块，让用户把手机里的音频文件导入 App，
> 形成独立本地歌曲列表，并复用 Coda 现有播放器完成本地播放。网盘（115 等）属于阶段二，本阶段不做。
>
> 本目录下的 `LocalLibraryDraft/` 是代码骨架草稿。当前 Linux 云主机没有 Swift 工具链，
> 无法编译；草稿需在 macOS + Xcode 里按本说明接入、编译和真机验证。

## 1. 阶段一范围

### 做什么
- 从系统「文件」选择音频文件，复制进 App 沙盒目录。
- 读取音频标签（歌名、歌手、专辑、时长、内嵌封面）；标签缺失时用文件名拆分兜底。
- 本地歌曲持久化保存，重启 App 后列表仍在。
- 侧边栏新增「本地文件」页面：歌曲列表、播放全部、单曲播放、移除歌曲、空状态提示。
- 播放走现有播放器链路：队列、进度、后台播放、锁屏/控制中心控制尽量复用，不重写播放器。

### 本阶段不做
- 115 / 阿里云盘 / 夸克等云端接入。
- 在线搜索、在线歌单、歌词下载、评论。
- 本地歌曲的专辑墙、歌手页、歌单管理、播放统计等扩展界面。
- 标签手动编辑、封面替换、APE/WV 等小众格式解码（先支持 mp3 / m4a / aac / flac / wav / ogg）。
- 读取系统音乐 App（Apple Music）里受 DRM 保护的曲目。

## 2. 源码现状地图（已核对 main 分支 v0.1.7）

| 现有文件 | 现有职责 | 本阶段怎么复用 |
| --- | --- | --- |
| `Sources/Coda/Features/Shared/FilePicker.swift` | 统一文件选择器，iOS 走 `UIDocumentPickerViewController`，macOS 走 `fileImporter`，支持多选、复制进沙盒 | 直接复用选择器，传入音频类型；导入完成回调里拿到文件 URL |
| `Sources/Coda/Features/Pages/DownloadedMusicView.swift` | 「我的下载」页面：头部（标题、数量、筛选、排序、选择）、歌曲面板、空状态、删除确认、播放全部 | 作为本地页面的界面模板；列表行、头部按钮、空状态样式照这套结构写 |
| `Sources/Coda/Core/Storage/OfflineStore.swift` | 本地离线音频记录、文件落盘、播放租约（lease）、本地文件 URL 解析、删除 | 推荐复用它保存导入文件并提供本地播放租约；见第 4 节路线 A |
| `Sources/Coda/Core/Storage/OfflineAudio.swift` | 离线音频标识、描述记录、格式枚举、播放租约结构 | 本地文件按同一套记录模型登记；格式枚举补本地扩展名映射 |
| `Sources/Coda/Core/Models/Track.swift` | 统一歌曲模型：歌名、歌手、专辑、时长、封面、平台来源 | 本地歌曲映射成 `Track`；需要给模型补一个“本地来源”标识和本地文件地址 |
| `Sources/Coda/Core/API/Shared/Platform/Models/ProviderModels.swift` | `ProviderSong` 歌曲平台数据模型 | 本地歌曲构造时复用其字段结构；来源标记为本地 |
| `Sources/Coda/Core/API/Shared/Platform/Models/PlatformReferences.swift` | `PlatformTrackReference` 平台引用枚举（netease / qq / kugou / qishui / bodian / plugin） | 新增本地引用分支，或复用 `plugin` 分支承载本地句柄 |
| `Sources/Coda/Core/Storage/MusicProvider.swift` | 平台标识（结构体，`rawValue` 字符串，不是严格枚举） | 增加一个 `local` 常量，改动成本低 |
| `Sources/Coda/Core/Player/PlayerService.swift` | 播放队列、当前曲目、离线租约获取、缓存、后台播放、锁屏联动 | 本地曲目进入现有队列；优先走离线租约拿到本地文件 URL |
| `Sources/Coda/Core/Player/PlaybackQueuePlan.swift` | `PlaySource` 队列来源枚举（playlist / album / artist / daily / cloud / none / qishuiFeed） | 增加 `.local` 来源，便于本地队列在界面和历史记录里区分 |
| `Sources/Coda/Features/Navigation.swift` | `SidebarItem`、`Destination` 枚举与页面路由 switch | 挂载本地页面的导航条目和目标页面 |
| `Sources/Coda/Features/SidebarView.swift` | 侧边栏分组与行（推荐 / 探索 / 音乐库 / 我的下载 / 最近播放 / 音乐云盘） | 在「我的」分组新增「本地文件」行 |
| `Sources/Coda/Features/MainWindow.swift` | 主窗口侧边栏目标页面 switch（`.cloud` → `CloudView()`） | 新增 `.localFiles` 分支返回本地页面 |
| `Sources/Coda/Core/Storage/CodaDirectories.swift` | App 目录辅助（Application Support、Caches） | 本地库元数据放 Application Support；音频文件放 Documents 下的本地库子目录 |

## 3. 推荐目录与新增文件

建议最终接入后的源码布局（草稿在 `LocalLibraryDraft/`，接入时移动到对应位置）：

```
Sources/Coda/
├── Core/
│   ├── Storage/Local/
│   │   ├── LocalTrackRecord.swift      // 本地歌曲持久化记录（Codable）
│   │   └── LocalLibraryStore.swift     // 导入、扫描、标签解析、列表、删除、持久化
│   └── Models/
│       └── Track+Local.swift            // Track 本地来源扩展（可选，按实际模型合并）
└── Features/Pages/
    └── LocalLibraryView.swift          // 本地文件页面（列表 + 导入 + 播放）
```

草稿对应关系：

| 草稿文件 | 接入目标位置 |
| --- | --- |
| `LocalLibraryDraft/LocalTrackRecord.swift` | `Sources/Coda/Core/Storage/Local/LocalTrackRecord.swift` |
| `LocalLibraryDraft/LocalLibraryStore.swift` | `Sources/Coda/Core/Storage/Local/LocalLibraryStore.swift` |
| `LocalLibraryDraft/LocalLibraryView.swift` | `Sources/Coda/Features/Pages/LocalLibraryView.swift` |
| `LocalLibraryDraft/README.md` | 接入步骤说明，不进入编译目标 |

## 4. 播放接入：两条路线对比

### 路线 A：复用 OfflineStore 离线记录（推荐先做）

现有下载歌曲能本地播放，靠的是 `OfflineStore` 保存音频文件并在播放时发放租约、返回本地 URL。
本地导入文件可以走同一套机制，避免改动播放器核心解析逻辑。

流程：
1. 文件复制到 `Documents/LocalLibrary/<sha256>.<扩展名>`。
2. 生成离线标识：`accountScope = "local:imported"`、`source = "local"`、`trackID`（本地自增或哈希映射出的整数）、`quality = "standard"`、`format` 按扩展名、`contentMD5` 为文件 SHA256。
3. 构造 `OfflineAudioDescriptor`（字节数、时长），调用现有 `OfflineStore.importDownload(at:descriptor:name:)` 落盘登记。
4. 本地页面列出这些记录；播放时由现有离线租约链路拿到本地文件 URL，交给播放器。
5. 删除歌曲时同时删除音频文件和元数据记录。

需要小改的现有代码：
- `OfflineAudio.swift` 的 `validate()` 目前只认可 `netease` / `kugou` / 自定义音源来源，需要把 `local` 加入合法来源判断。
- `OfflineAudioFormat` 补本地扩展名到格式的映射（ogg / wav 已存在，核对即可）。
- `Track` / `ProviderSong` 增加本地来源标识，保证本地曲目不会被当成在线平台曲目去请求网络音源。

优点：后台播放、锁屏、缓存、失败换源等现成能力直接继承；播放器核心改动最小。
代价：离线记录模型原本为下载设计，本地字段（歌手、专辑、封面路径）需要在记录或配套元数据里补充。

### 路线 B：给 PlayerService 增加本地文件音源分支（阶段一再评估）

在曲目解析处识别“本地曲目”，直接使用本地文件 URL 构造播放资源，不经过离线租约。

优点：模型更直观，本地文件和下载缓存职责分开。
代价：要改播放器音源解析、缓存判定、离线历史记录等多处；回归风险高，不适合第一版。

**结论：阶段一走路线 A；路线 B 留到本地列表稳定后再考虑重构。**

## 5. 数据模型设计（LocalTrackRecord）

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `localID` | String（UUID） | 本地记录稳定标识，持久化主键，不随文件名变化 |
| `fileHash` | String | 文件 SHA256，用于去重和离线标识 |
| `fileName` | String | 沙盒内保存的音频文件名 |
| `title` | String | 歌名（标签优先，否则文件名拆分） |
| `artist` | String | 歌手（标签优先，否则文件名拆分） |
| `album` | String | 专辑名，缺失为空字符串 |
| `durationMS` | Int | 时长，毫秒 |
| `coverRelativePath` | String? | 内嵌封面导出后的本地相对路径；无封面为 nil |
| `fileExtension` | String | 音频扩展名（mp3 / m4a / flac / wav / ogg / aac） |
| `importedAt` | Date | 导入时间，用于排序 |
| `trackID` | Int | 映射给 Coda `Track.id` 的整数；由 UUID 哈希生成并在记录内保存，避免冲突 |

元数据持久化文件：`Application Support/LocalLibrary/library.json`，记录数组 + 版本号。

### 文件名拆分兜底规则
标签里没有歌手/歌名时，按常见格式拆分文件名（去掉扩展名后）：
- `歌手 - 歌名` → 前半歌手，后半歌名。
- `歌名 - 歌手` → 按上一种的反向约定处理；拆不开时整段作为歌名，歌手留空。
- 去掉括号备注：`(Live)`、`(伴奏)`、`(Remix)`、`[歌词版]` 等保留在歌名里，不强行删除。

## 6. 导入与解析流程

1. 页面持有一个 `FilePicker`，调用 `present`，允许类型：`.mp3`、`.m4a`、`.aac`、`.flac`、`.wav`、`.ogg`（UTType 可用 `.audio` 兜底），多选开启，`asCopy: true`。
2. 选择完成后，逐个 URL：
   - 读取文件字节计算 SHA256；哈希已存在则跳过，避免重复导入。
   - 复制到 `Documents/LocalLibrary/<fileHash>.<ext>`。
   - 用 `AVAsset(url:)` 异步读取时长和 common metadata：title、artist、albumName；封面从 metadata artwork 数据导出为 JPEG，存到封面缓存目录。
   - 标签缺失时走文件名拆分。
   - 写入 `LocalTrackRecord`，刷新列表。
3. 列表按导入时间倒序（或沿用现有 `MusicLibrarySort` 排序能力）。
4. 播放：选中曲目交给 `PlayerService.play(tracks:source:)`，`source` 用新增的 `.local`；本地文件由离线租约链路解析出 URL。
5. 删除：移除音频文件、封面文件、元数据记录；正在播放的本地曲目被删除时，沿用现有“本地文件不可用”的提示处理。

## 7. 需要修改的现有文件清单（接入时逐项核对）

| 文件 | 修改内容 |
| --- | --- |
| `Core/Storage/MusicProvider.swift` | 增加 `static let local = MusicProvider(known: "local")` |
| `Core/API/Shared/Platform/Models/PlatformReferences.swift` | 增加本地引用分支（如 `.local(handle: String)`），或确认复用 `.plugin(local, data)` 可行 |
| `Core/Models/Track.swift` | 增加本地曲目构造入口；可选字段：本地文件相对路径、是否本地曲目 |
| `Core/Storage/OfflineAudio.swift` | `validate()` 接受 `local` 来源；核对格式枚举覆盖本地扩展名 |
| `Core/Player/PlaybackQueuePlan.swift` | `PlaySource` 增加 `.local` |
| `Features/Navigation.swift` | `SidebarItem` 增加 `localFiles`；`Destination` 增加 `localFiles`；路由 switch 返回 `LocalLibraryView()` |
| `Features/SidebarView.swift` | 「我的」分组新增一行「本地文件」，图标建议 `folder.fill` / `music.note.list` |
| `Features/MainWindow.swift` | 侧边栏 switch 增加 `case .localFiles: LocalLibraryView()` |
| `Core/Storage/Local/LocalLibraryStore.swift`（新增） | 导入、去重、标签解析、持久化、列表、删除 |
| `Features/Pages/LocalLibraryView.swift`（新增） | 页面 UI：头部导入按钮、播放全部、歌曲面板、空状态、选择删除 |

## 8. 界面结构（对照 DownloadedMusicView）

- **页面头部**：标题「本地文件」、歌曲数量、导入按钮、播放全部；筛选/排序可先沿用现有组件，没有就先做简单列表。
- **歌曲行**：封面（无内嵌封面时显示音符占位图标）、歌名、歌手、时长；点击单曲播放，长按或选择模式移除。
- **空状态**：图标 + 「还没有导入本地歌曲」+ 说明「从文件 App 选择音频导入后，会在这里显示」+ 导入按钮。
- **选择模式**：全选、移除所选；移除前弹确认，提示歌曲文件会从 App 本地库删除。
- **封面背景**：复用现有 `musicLibraryArtworkBackground` 取色背景能力即可。

## 9. 编译、测试与环境约束

### 环境现状
- 当前云主机是 Linux，未安装 `swiftc` / Xcode，不能编译 iOS App，也不能生成 IPA。
- iOS 工程在 `ios/CodaIOS.xcodeproj`，macOS 主程序由 SwiftPM `swift build`；最终 IPA 必须在 macOS + Xcode（或 GitHub Actions macOS runner）里用 `xcodebuild` 打包签名。

### 接入后在 Xcode 里的验证清单
1. 编译通过：新增文件进入 `CodaCore` target，无类型/引用错误。
2. 导入 mp3、m4a、flac、wav 各一首；标签和封面显示正确。
3. 标签缺失的文件，文件名拆分结果正确。
4. 重复导入同一文件不会产生第二条记录。
5. 单曲播放、播放全部、上下首、进度拖动正常。
6. 切后台、锁屏后继续播放，控制中心能显示歌名并控制。
7. 重启 App 后本地列表仍在；删除歌曲后文件和记录都清除。
8. 导入的本地曲目不会触发在线音源请求（离线状态下仍可播放）。

### 许可证提醒
Coda 主仓库为 AGPL-3.0-or-later。个人侧载自用不受影响；若修改后的 App 分发给他人或作为网络服务提供，修改源码需按 AGPL 开源。本地草稿代码接入后同样受该许可证约束。

## 10. 待确认的开放问题（不阻塞阶段一开工）

- 本地曲目是否需要和在线下载缓存合并显示，还是始终独立成页：建议阶段一独立成页，阶段四再考虑合并。
- 封面缓存目录是否复用现有 `ImageCache`：能复用就复用，否则在 LocalLibrary 目录下建 `covers/` 子目录。
- 本地歌曲是否参与「最近播放」记录：建议参与，来源标记为 `.local`。
