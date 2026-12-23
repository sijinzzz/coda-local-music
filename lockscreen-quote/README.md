# 锁屏一句 (LockScreenQuote)

一个只做一件事的小 App：把一句话放到 iPhone 锁屏小组件上。

- App 本体只显示这句话和添加小组件的方法，没有联网、没有登录、没有设置。
- 小组件（WidgetKit）只显示写死的一句话：“何时忘却营营”，支持锁屏矩形小组件（accessoryRectangular）和行内小组件（accessoryInline）。
- Bundle ID：`com.zhang.lockscreenquote`；小组件扩展：`com.zhang.lockscreenquote.widget`。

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
