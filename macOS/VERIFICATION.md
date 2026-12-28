# OneBar for Mac 构建与验证

Mac 版 1.1.0（构建 1）在 Apple 芯片 Mac 上验证，系统为 macOS 27.2.1，编译器为 Swift 6.4.4。使用 Apple Command Line Tools 和系统工具。

## 功能基准

以 [Windows 版 1.1.0-local.2](https://github.com/L-One-Tools/onebar/commit/10ca2a4cc69a1e181f76cc31786d7e9cff8345c4) 为参考，沿用原图标、分支色系和按深度回收的时间分配。Mac 版使用 Swift、AppKit、SwiftUI 和 ServiceManagement，支持根目录提示词，切换到空目录不会自动复制文件。

## 本机测试

| 检查 | 结果 |
|---|---|
| 优化构建、Info.plist、图标、签名 | 通过。arm64 Mach-O，启用 Hardened Runtime，codesign 严格校验通过。本地 ad hoc 签名，无 Developer ID 和公证。 |
| 启动与安装包 | DMG 校验通过。只读挂载后确认 Applications 链接，逐文件比较与 dist 中的应用一致。直接运行映像内的发布程序，在隔离的用户目录建立 8 个示例，检查后结束进程并推出映像。未安装。 |
| 目录与复制 | 通过。检查目录排序、序号、根目录、隐藏文件、符号链接、UTF-8 BOM、UTF-16、示例目录保护和独立剪贴板全文比对。 |
| 窗口与设置 | 通过。用 AppKit 创建真实窗口，调用悬停回调和按钮操作，检查两级展开、固定、返回恢复、九层目录、130 个文件的窗口边界、设置窗口、偏好持久化与时间范围。 |
| 计时 | 通过。模拟 0、2、5、9 层时钟检查深层优先，所有层级共享 333 毫秒动画。双层 AppKit 窗口使用真实事件循环测得约 688 毫秒，含 333 毫秒等待和调度误差。 |
| 拖放 | 独立粘贴板的文件 URL 写入与读取通过。测试时系统记录一次 sandbox_extension_consume 权限警告。尚未验证第三方接收应用端到端拖放。 |

未实测登录时自启动、实体多屏切换、其他系统版本或跨机器分发。系统工具在本机对 hdiutil 的部分命令提示弃用，本次创建、验证、挂载与推出均成功。

## 测试窗口截图

![主导航](Docs/header.png)

![分支](Docs/branch.png)

![设置](Docs/settings.png)
