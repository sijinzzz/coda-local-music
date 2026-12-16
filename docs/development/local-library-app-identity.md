# 本地音乐版 App 身份与隔离说明

## 目标

这个分支构建出的 iOS App 必须和手机上已经安装的原版 Coda 并存：
两者是两个独立 App，不能覆盖原版，也不能共用原版的本地歌曲、下载缓存、偏好设置或播放记录。

## 当前身份配置

| 项目 | 本地音乐版 | 说明 |
| --- | --- | --- |
| Bundle ID | `wow.caicai.coda.local` | iOS 用它区分 App 沙盒、偏好设置和安装记录 |
| 主屏幕显示名称 | `Coda 本地` | 与原版 Coda 在桌面名称上区分 |
| IPA 文件名 | `CodaLocal-unsigned-<版本号>.ipa` | 云端构建产物命名 |
| App Group | 未启用 | `CodaIOS.entitlements` 中没有共享 App Group |
| Keychain 共享组 | 未启用 | 未配置共享 Keychain access group |

Bundle ID 和显示名称同时写在 `Config/AppIdentity.xcconfig` 与
`Scripts/build-ios-ipa.sh` 的 `xcodebuild` 参数中；CI 构建以脚本传入的构建设置为准。

## 隔离范围

不同 Bundle ID 会让 iOS 为新 App 创建独立沙盒，以下内容天然分开：

- `Documents` 目录中的导入音频和封面；
- `Application Support` 中的本地库元数据；
- `UserDefaults` 偏好设置；
- App 自己的下载缓存、离线数据库和播放队列状态；
- 系统文件 App 中显示的独立 Documents 目录。

原版 Coda 的安装、图标、歌曲记录和本地缓存不会被这个 IPA 覆盖或改写。

## 已接入的本地库源码

| 文件 | 职责 |
| --- | --- |
| `Sources/Coda/Core/Storage/Local/LocalTrackRecord.swift` | 本地歌曲持久化记录模型 |
| `Sources/Coda/Core/Storage/Local/LocalLibraryStore.swift` | 文件导入、SHA256 去重、标签解析、元数据持久化、记录删除 |
| `Sources/Coda/Core/Models/Track+Local.swift` | 本地记录到 Coda `Track` 的构造映射 |
| `Sources/Coda/Features/Pages/LocalLibraryView.swift` | 本地文件页面、导入入口、歌曲面板和播放全部 |
| `Sources/Coda/Core/Player/PlayerService.swift` | 本地文件直连播放分支；本地曲目跳过云端播放上报 |
| `Sources/Coda/Features/Navigation.swift`、`MainWindow.swift`、`SidebarView.swift` | 侧边栏「本地文件」入口和路由 |

## 第一版已知限制

- 队列重启后，`Track.localFileURL` 不参与队列 Codable 持久化；重新从本地库点击播放即可。
- 内嵌封面先保存到本地封面目录；锁屏 Now Playing 封面仍可能不显示。
- 歌曲行删除入口暂未接到现有面板的长按/选择菜单；存储层已提供 `remove(matching:)`。
- App 图标暂时复用上游资源，桌面区分主要依靠显示名称；后续可以再替换独立图标。

## 构建检查点

云端构建完成后，IPA 内 `Info.plist` 应满足：

- `CFBundleIdentifier` 为 `wow.caicai.coda.local`；
- `CFBundleDisplayName` 为 `Coda 本地`；
- `Payload/` 下只有一个独立 `.app` 目录。

侧载安装后，桌面应同时出现原版 Coda 和 `Coda 本地`；打开新版时本地库列表为空，不会先带出原版已下载歌曲。
