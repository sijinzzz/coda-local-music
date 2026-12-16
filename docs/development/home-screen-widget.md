# iOS 桌面小组件（WidgetKit）

## 已实现内容

- 新增 `CodaLocalWidget` Widget Extension，样式参考 Salt Player 横版小组件：
  - 左侧方形封面；
  - 右侧显示歌名、歌手；
  - 下方居中排列上一首、播放/暂停、下一首按钮。
- 主 App 在曲目切换、播放/暂停状态变化以及启动时，把歌名、歌手、封面、播放状态写入共享 UserDefaults。
- 本地封面会复制到 App Group 共享容器的 `Library/Caches/WidgetCovers/`，供扩展进程读取。
- 小组件背景使用封面提取的主色调生成暗色渐变；封面以模糊背景形式铺底，信息区叠在暗色渐变之上。
- 小组件按钮通过 `codalocal://player/toggle`、`codalocal://player/next`、`codalocal://player/previous` 深链回到主 App；App 启动后执行对应播放控制。

## 关键文件

- `ios/CodaLocalWidget/CodaLocalWidget.swift`：WidgetBundle、TimelineProvider、小组件视图。
- `ios/CodaLocalWidget/Info.plist`：WidgetKit Extension 声明。
- `ios/CodaLocalWidget/CodaLocalWidget.entitlements`：App Group 权限。
- `Sources/Coda/Core/Widget/WidgetPlaybackStore.swift`：主 App 写入小组件状态和封面副本。
- `Sources/iOS&iPadOS/CodaIOSApp.swift`：处理小组件深链。
- `Sources/Coda/Features/IOSMainWindow.swift`：订阅播放器状态并刷新小组件。
- `ios/project.yml`：新增 Widget Extension Target，并嵌入主 App 的 `PlugIns` 目录。

## 当前限制

1. **App Group 需要签名描述文件支持。** 主 App 和 Widget Extension 都声明了 `group.wow.caicai.coda.local`。共享状态和封面容器依赖该 App Group；若描述文件未授予该群组，主 App 与扩展进程会各自拿到独立的 UserDefaults，小组件只能显示空占位。正式签名安装时，开发者账号对应的描述文件必须包含该 App Group；免费 Apple ID / Sideloadly 侧载环境下，共享容器能否稳定授权需要真机验证。未签名 IPA 在 Sideloadly 重签时也可能丢弃描述文件中未声明的群组权限。
2. **未接入 App Intent 直接控播。** 目前按钮是 `Link` 深链：点击后打开主 App，再由主 App 执行播放/暂停/上下首。若要在桌面不打开 App 就直接控播，需要后续增加 `AppIntent` 和 Intent 处理逻辑。
3. **小组件刷新依赖主 App 写入状态。** 扩展进程不能直接访问 `PlayerService`；时间线默认每 15 分钟自动刷新一次，曲目切换或播放状态变化时主 App 会调用 `WidgetCenter.reloadAllTimelines()`。
4. **只提供 systemMedium 和 systemSmall。** 参考图为宽横版，主要适配 `systemMedium`；`systemSmall` 为兜底尺寸。

## 构建注意

`ios/project.yml` 是 XcodeGen 清单。Codemagic 流程先安装 XcodeGen 并执行 `xcodegen generate`，再编译 `CodaIOS` Scheme；Widget Extension 会作为依赖产物嵌入 `CodaIOS.app/PlugIns/`。
