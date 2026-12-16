# 网盘接入现状与后续方案

## 本次已落地

- 本地歌曲封面：封面导出文件已经接到 `Track.album.picUrl`，`ImageCache` 支持直接读取沙盒内的 `file://` 封面，不再只走网络图片。
- 网盘占位入口：从「本地文件」页工具栏打开「网盘」面板，里面预留 115 网盘、百度网盘两个板块。
- 登录态槽位：访问令牌、刷新令牌、昵称和过期时间会在后续接入后保存到现有 Keychain 凭证存储；当前还没有调用任何网盘登录或文件接口。

## 当前代码位置

- `Sources/Coda/Features/Pages/LocalLibraryView.swift`：本地库工具栏的网盘入口，负责弹出网盘面板。
- `Sources/Coda/Features/Pages/CloudDriveHubView.swift`：115 网盘、百度网盘占位面板；登录按钮当前禁用，不会发起网络请求。
- `Sources/Coda/Core/Storage/CloudDrive/CloudDriveSession.swift`：网盘 Provider、会话模型和 Keychain 会话存储；只保存后续授权成功后的令牌字段。
- `docs/development/cloud-drive-integration.md`：本说明，记录官方阻塞、长期登录设计和正式接入步骤。

## 现在手机上能验证什么

当前版本只能验证入口和独立面板：进入底部「本地」页，点击工具栏网盘按钮，应看到 115 网盘、百度网盘两个板块。由于还没有 OAuth 客户端、目录浏览、文件元数据映射和签名直链播放，这里不能登录、浏览网盘文件夹或播放网盘音频。

## 当前阻塞点

### 115 网盘

115 开放平台需要开发者入驻和应用审核。公开资料显示 115 API 开放平台曾于 2026 年 8 月暂停服务；正式恢复时间和接口范围要以 `open.115.com` 官方公告为准。

当前不采用网页 Cookie 逆向、模拟网页登录等方式：这类做法接口不稳定，也容易触发账号风控。

### 百度网盘

百度网盘开放平台需要先创建开发者应用，获取 API Key（client_id）和 Secret Key（client_secret），并开通 `netdisk` 文件权限。官方支持授权码、简化模式和设备码等 OAuth 流程；设备码流程适合手机这类弱输入设备，用户可扫码或输入用户码授权。

可先在 App 外按官方流程验证：

1. 向 `https://openapi.baidu.com/oauth/2.0/device/code` 请求设备码和用户码，参数包含 `client_id`、`response_type=device_code`、`scope=basic,netdisk`。
2. 用户打开百度设备码授权页，输入返回的用户码，或扫描返回的二维码完成授权。
3. 轮询 `https://openapi.baidu.com/oauth/2.0/token`，使用 `grant_type=device_token`、设备码、`client_id` 和 `client_secret` 换取 `access_token`、`refresh_token`。
4. 拿到令牌后，再调用网盘文件列表、文件元数据和下载地址接口；音频播放需要使用返回的 `dlink` 或签名直链，链接过期后重新请求。

手机号短信验证码不是第三方 App 通用的官方授权路径；当前可落地的官方路线主要是扫码、授权码或设备码。

客户端通常不适合保存 `client_secret`：打包进 iOS App 后可以被逆向提取。长期落地建议搭配一个轻量后端代理令牌换取；如果只是个人自用，也需要明确知道凭证暴露风险。

## 长期登录设计

后续正式接入时：

1. 授权成功后保存 `refresh_token`、`access_token`、昵称和 `expiresAt`。
2. `access_token` 过期前用 `refresh_token` 换新令牌；刷新成功后回写 Keychain。
3. 退出登录时清除本地令牌和缓存。
4. 令牌失效或被平台撤销时，界面回到重新授权状态。

## 正式接入步骤

1. 百度开放平台创建应用，确认 `netdisk` 权限和回调地址；115 等待官方开放平台恢复并确认可申请应用。
2. 在 App 内实现对应 OAuth 客户端：扫码/设备码授权、令牌保存、令牌刷新。
3. 实现目录浏览：过滤音频格式（mp3、m4a、aac、flac、wav、ogg），文件夹可进入和返回。
4. 实现文件信息到本地 `Track` 的映射：标题、歌手、时长、封面占位。
5. 通过平台返回的下载地址或 `dlink` 接入现有播放器；签名直链过期后重新向平台请求。
6. 真机验证：登录态重启保留、令牌刷新、目录浏览、音频播放、退出登录和失效恢复。

## 不做的内容

- 不抓取或绕过平台登录风控。
- 不在未取得官方接口和应用凭证前伪造可登录状态。
- 不把网盘音频直接混进离线下载目录；网盘文件应保留来源标识。
