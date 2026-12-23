# 锁屏一句 (LockScreenQuote)

一个只做两件事的小 App：把一句话和一首诗放到 iPhone 锁屏小组件上。

- **锁屏一句**：小组件（WidgetKit）只显示写死的一句话：“何时忘却营营”，支持锁屏矩形小组件（accessoryRectangular）和行内小组件（accessoryInline）。
- **每日诗词**：App 里内置 40 首唐诗宋词（`poems.json`，不联网），小组件每天自动换一首，按日期轮换（2026-12-24 起第 1 首）；锁屏矩形组件显示标题·作者 + 一句名句，行内组件显示名句；点组件打开 App 看全诗，也可以浏览全部 40 首。每天早上 8 点还会推一条当天的诗句（本地通知，用户拒绝授权也不影响小组件轮换）。
- App 本体没有联网、没有登录。Bundle ID：`app.thunder9421.zebra4733`（与签名描述文件的 App ID 一致，否则装不上）；小组件扩展：`app.thunder9421.zebra4733.widget`。

## 添加小组件

长按锁屏 → 自定 → 锁定屏幕 → 添加小组件 → 选择「锁屏一句」。

## 构建（Codemagic 云端 Mac）

用户没有 Mac，构建走 Codemagic（仓库根目录 `codemagic.yaml` 里的
`lockscreen-quote-ios-unsigned-ipa` 工作流）。产物是未签名 IPA，
需用免费 Apple ID 在电脑上重签名（Sideloadly / AltStore）后再安装。

本地生成 Xcode 工程（需要 XcodeGen）：

```sh
xcodegen generate
```
