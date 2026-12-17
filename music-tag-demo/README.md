# MusicTag — 验证版 v1

识别歌曲信息、匹配专辑封面和歌词、导出带新标签的歌曲副本。
原文件不动，只写副本。不写回原文件，不用 App Group，不用 Widget。

## 这版能做什么

1. **选歌**：三种入口
   - 多选歌曲文件（主入口）
   - 单选一首歌（点一首歌就自动回来，不用按右上角「打开」——之前真机验证过，多选/文件夹选择器点「打开」经常没反应）
   - 选文件夹（单层枚举）
2. **识别**：用 AVFoundation 读本地元数据（标题/歌手/专辑/时长），读不到就从文件名解析（先去掉 `[51ape.com]` 这类方括号前缀，再按 `歌手 - 歌名` 切分）。
3. **匹配**：按“歌手 歌名”调网易云搜索（免 key，`music.163.com/api/cloudsearch/pc`），取前 5 条候选，默认第一条；拿到 id 后取歌词（网易云 `api/song/lyric`），拿不到再试 LRCLIB；封面取网易云 `al.picUrl` 的 500 像素版。匹配一首一首串行做，不并发。
4. **看/改**：列表显示封面缩略图、歌手 - 歌名、专辑、匹配状态、歌词有无；点进详情可改标题/歌手/专辑、可换候选、可看歌词全文、可按改好的重新匹配。
5. **导出副本**：写到 App 的 `Documents/MusicTagExport/`，文件名 `歌手 - 歌名.扩展名`，导出完弹出分享（可存到文件 App）。
   - MP3：新 ID3v2.3 标签（TIT2/TPE1/TALB/USLT/APIC，UTF-16 编码，中文不乱码）
   - FLAC：重建 VORBIS_COMMENT（TITLE/ARTIST/ALBUM/LYRICS）+ PICTURE 封面块，音频帧原样
   - APE/WAV/M4A 等：原样复制改名，旁边再出同名 `.cover.jpg` 和 `.lrc`
6. **书签**：每首歌单独存一份书签（UserDefaults），杀掉重开后能继续识别和导出，不用重新选歌。

## 构建（Codemagic 云端 Mac）

仓库根目录的 `codemagic.yaml` 加一个 `music-tag-ios-unsigned-ipa` 工作流（本目录的 `codemagic.yaml` 就是现成的），或把本目录作为独立 Codemagic 应用：

```bash
xcodegen generate
xcodebuild -project MusicTag.xcodeproj -scheme MusicTag \
  -configuration Release -sdk iphoneos \
  -archivePath build/MusicTag.xcarchive archive \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""
```

产物：`build/MusicTag-unsigned.ipa`（未签名）。

## 安装

用 Sideloadly / AltStore / SideStore 以免费 Apple ID 重签名后安装。
注意：Codemagic 的 `api.codemagic.io/artifacts/...` 下载链接在手机浏览器里直接点会报 `FORBIDDEN`（要带 API token），要先用带凭证的接口把 IPA 下下来，再经 Muse 内置存储转一个可直接下载的链接发给用户。

## 怎么测

1. 先选 1 首 MP3（比如张杰 - 量身订做）：看列表里歌手/专辑/封面/歌词是否对上，点详情改个标题再保存。
2. 再选 1 首 FLAC：同样看识别，然后点「导出带标签的副本」。
3. 分享出来的副本用另一个播放器/标签软件打开，检查 MP3 和 FLAC 的标题、歌手、专辑、歌词、封面是否都写进去了。
4. 杀掉 App 重开：不用重新选歌，列表还在，导出还能用。

## 已知没把握的地方

- ID3v2.3 和 FLAC 的字节写入是在本机手写的，没有 Mac/Swift 工具链，没法在本地编译和运行验证，只能等 Codemagic 编译 + 真机测。重点看：MP3 导出后能不能播、标签中文是否乱码、FLAC 导出后能不能播、封面是否显示。
- 网易云是非官方接口，随时可能变；搜不到或没歌词时日志里会写明，LRCLIB 只做歌词备用。
- 多选/文件夹选择器点「打开」没反应是之前真机上反复出现的问题，单选是绕开它的路；如果单选也失败，问题不在选择器实现，而在文件夹位置本身。
