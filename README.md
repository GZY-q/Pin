# Pin · Mac 输入法锁定工具

[产品官网](https://gzy-q.github.io/Pin/) · [下载安装包](https://github.com/GZY-q/Pin/releases/latest) · [常见问题](https://gzy-q.github.io/Pin/#faq)

切换应用后，Mac 输入法总是自动切回英文？Pin 可以固定你常用的输入法。点一下菜单栏里的锁，选择微信输入法、系统拼音或英文键盘。每当 macOS 改变输入源，Pin 就会尝试自动切回你的选择。

**Pin — macOS Input Source Lock** is a lightweight menu bar app for Apple silicon. Choose a keyboard layout or input method once. Pin restores it when macOS switches input sources as you move between apps or documents.

Pin 是一款原生菜单栏输入法锁定工具，仅支持搭载 Apple 芯片并运行 macOS 13 或更高版本的 Mac，无第三方依赖。

<img src="docs/menu.png" alt="Pin 菜单中已勾选微信输入法" width="260">

## 安装

从 [GitHub Releases](https://github.com/GZY-q/Pin/releases/latest) 下载以 `arm64.zip` 结尾的安装包，解压后将 `Pin.app` 拖入「应用程序」并打开。Pin 在菜单栏显示锁形图标，不占用程序坞。

当前版本使用本机临时签名，未经过 Apple 公证。如果 macOS 阻止打开下载的应用，可以按下方开发步骤从源码构建。

## 使用

1. 点菜单栏的锁，选择输入法即可锁定。勾号标记锁定目标。选「不锁定」恢复自由切换。
2. 在「设置」中可开启「登录时启动」或关闭「在菜单栏显示」。隐藏后，从应用程序文件夹或聚焦搜索重新打开 Pin，菜单会出现在鼠标旁。
3. 选择「退出 Pin」停止后台运行。下次启动会沿用之前的选择。

## 常见问题

### Mac 如何锁定微信输入法或固定英文键盘？

在 Pin 菜单里勾选「微信输入法」即可。想在写代码时固定英文输入，可以选择「美国」或「ABC」键盘。菜单只列出系统中已启用的输入源。

### 能禁止 Mac 自动切换输入法吗？

Pin 在检测到切换后恢复选定的输入源，因此可能会短暂看到输入法变化。锁定期间，手动按快捷键切换也会触发恢复。需要临时换输入法时，先选择「不锁定」。

## 工作方式

通过 macOS Text Input Source Services 读取已启用、可选择的键盘输入源，订阅系统通知。切换应用、切换空间和从睡眠中唤醒后也会复查。空闲时没有定时轮询。Pin 不读取按键、输入内容和剪贴板，也不需要辅助功能或输入监控授权。

锁定以系统输入源 ID 为准。部分输入法内部的中英文模式共用一个 ID，Pin 无法区分。密码框等场景可能限制可用输入源。遇到系统持续拒绝或其他程序反复切换时，Pin 会限制重试，保留原目标，等待新的系统事件或手动重试。输入源被移除后，可在系统中重新添加，或直接在 Pin 中选择其他输入法。

## 开发

可用 Xcode 打开 Package.swift。在 Mac 上使用 Swift 5.9 或更高版本运行以下命令。

```sh
swift test
bash Tools/build.sh
```

打包脚本生成并核验单架构 ARM64 的 dist/Pin.app，默认使用本机临时签名，未做公证。可用 SIGN_IDENTITY 指定签名身份。要更换输出位置，请传入一个尚未包含 Pin.app 的目录，例如 `bash Tools/build.sh dist/next`。测试登录项时应使用已签名的完整应用包。

常规单元测试使用模拟输入法。下面的实机测试需要至少两个已启用的输入源，会短暂切换系统输入法并尝试恢复。测试时请暂停打字，确保没有其他输入法锁定工具正在干预。省略最后一行的 --test-restore 可只读查看当前输入源。

```sh
mkdir -p .build
swiftc -parse-as-library Sources/Pin/InputSource.swift Sources/Pin/InputLock.swift Tools/LiveCheck.swift -o .build/keyboard-check
.build/keyboard-check --test-restore
```
