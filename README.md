# Pin

Pin 是一款适用于 macOS 13 及以上版本的输入法锁定工具。界面使用简体中文，支持浅色和深色外观，无第三方依赖。

## 使用

1. 打开 Pin，点选要锁定的输入法。按快捷键、切换窗口或应用导致输入法改变时，Pin 会尝试自动切回。
2. 关闭「锁定输入法」即可自由切换。再次打开开关时，Pin 会优先使用上次的选择。
3. 点击「完成」收起面板。需要完全隐藏时，关闭「在菜单栏显示」。从应用程序文件夹或聚焦搜索再次打开 Pin 就能调出面板。
4. 需要自动运行时，打开「登录时启动」。如系统要求批准，可从面板进入系统设置。登录后会沿用上次的锁定和菜单栏设置。
5. 「退出 Pin」会停止后台运行，保留下次启动使用的设置。

## 工作方式

通过 macOS Text Input Source Services 读取已启用、可选择的键盘输入源，订阅系统通知。切换应用、切换空间和从睡眠中唤醒后也会复查。空闲时没有定时轮询。Pin 不读取按键、输入内容和剪贴板，也不需要辅助功能或输入监控授权。

锁定以系统输入源 ID 为准。部分输入法内部的中英文模式共用一个 ID，Pin 无法区分。密码框等场景可能限制可用输入源。遇到系统持续拒绝或其他程序反复切换时，Pin 会限制重试，保留原目标，等待新的系统事件或手动重试。输入源被移除后，可在系统中重新添加，或直接在 Pin 中选择其他输入法。

## 开发

可用 Xcode 打开 Package.swift。在 Mac 上使用 Swift 5.9 或更高版本运行以下命令。

```sh
swift test
bash Tools/build.sh
```

打包脚本生成当前 CPU 架构的 dist/Pin.app，默认使用本机临时签名，未做公证。可用 SIGN_IDENTITY 指定签名身份。要更换输出位置，请传入一个尚未包含 Pin.app 的目录，例如 `bash Tools/build.sh dist/next`。测试登录项时应使用已签名的完整应用包。

常规单元测试使用模拟输入法。下面的实机测试需要至少两个已启用的输入源，会短暂切换系统输入法并尝试恢复。测试时请暂停打字，确保没有其他输入法锁定工具正在干预。省略最后一行的 --test-restore 可只读查看当前输入源。

```sh
mkdir -p .build
swiftc -parse-as-library Sources/Pin/InputSource.swift Sources/Pin/InputLock.swift Tools/LiveCheck.swift -o .build/keyboard-check
.build/keyboard-check --test-restore
```
