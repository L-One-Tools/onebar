# OneBar for Mac

本地提示词浮条，适用于 Apple 芯片 Mac。构建目标为 macOS 14 及以上。Mac 版 1.1.0（构建 1）参考 Windows 版 1.1.0-local.2。保留原版图标和 MIT 许可。

<img src="Docs/header.png" width="514" alt="OneBar 分类导航与工具按钮">

<img src="Docs/branch.png" width="392" alt="逐层展开写作提示词">

## 下载 Mac 测试版

前往 [GitHub Releases](https://github.com/L-One-Tools/l-one-tools-releases/releases/tag/onebar-macos-v1.1.0-beta.1)，下载 `OneBar-1.1.0-arm64.dmg`。本版采用本地签名，未经 Apple 公证。也可以按下面的步骤自行构建。

## 从源码构建

在 Apple 芯片 Mac 上使用 Apple Command Line Tools 和 macOS SDK。以下命令从仓库根目录运行，先进入 `macOS` 目录。构建过程无需第三方软件包。

```sh
cd macOS
bash Scripts/build.sh
open dist/OneBar.app
```

生成的应用位于 `macOS/dist/OneBar.app`。退出应用后，可在同一个终端中运行窗口测试，制作并校验磁盘映像。窗口测试需要图形会话。最后一步只读挂载 DMG，在临时用户目录中启动映像内的应用，完成后推出映像。

```sh
bash Scripts/test.sh
bash Scripts/dmg.sh
bash Scripts/verify-dmg.sh
```

## 安装和使用

1. 打开下载或构建的 `OneBar-1.1.0-arm64.dmg`，将 OneBar 拖到 Applications，推出磁盘映像，再从“应用程序”启动。也可以直接复制 `dist/OneBar.app`。两个版本内容相同，只需选择一种方式。
2. 将指针移到主显示器顶部、系统菜单栏下方的小横条。点分类展开，再点一次收起。单击文件即可复制全文，切回目标应用用 ⌘V 粘贴。拖动文件按钮可将原文件作为附件拷出，右键可在 Finder 中定位。
3. 点击文件夹按钮打开工作流目录。新建文件夹作为分类，添加 UTF-8 的 .md 或 .txt 文件。更新目录后点刷新。文件内容在每次复制时重新读取。分类过多时用鼠标滚轮或触控板横向浏览，分支过长时上下滚动。
4. 图钉可固定浮条。点击齿轮或菜单栏中的 OneBar 图标打开设置。可更换工作流目录与显示器，更改自动回收、关闭行为和程序坞、菜单栏入口。至少保留一个入口。应用处于前台时支持 ⌘, 打开设置、⌘R 刷新、⌘O 打开目录、⌘Q 退出。
5. “登录时打开”通过系统的 SMAppService 管理，默认不请求启用。安装到“应用程序”后再启用。此项立即生效，可在“系统设置 → 通用 → 登录项与扩展”查看或关闭。其他设置点“保存设置”后生效。

脚本生成的应用使用本地临时签名，未使用 Developer ID 签名或经 Apple 公证。通过网络转发后可能受系统安全检查限制。运行无需终端、脚本服务、.NET、浏览器或联网。

## 文件与行为

- 首次运行在 `~/Library/Application Support/OneBar/Workflows` 建立通用示例。已有目录不会被覆盖。切换目录仅更改引用，不合并或搬运工作流。用户偏好保存在系统 UserDefaults 的 `com.l-one.onebar.mac` 域。
- 按 Finder 风格自然排序，文件夹在前。文件夹隐藏数字前缀，文件保留序号，支持根目录文件。隐藏文件、符号链接和应用包会跳过。支持 UTF-8、带 BOM 的 UTF-16 和 UTF-32。
- 每层单独展开，深度不受五级色阶限制。默认离开后等待 333 毫秒，再用总计 333 毫秒从最深层依次收回，主导航最后消失。中途返回恢复，开启系统“减弱动态效果”时跳过动画。
- 卸载时如启用了登录项，先将它关闭，再退出并把应用移到废纸篓。工作流目录和个人偏好单独保留。

## 项目结构

`Sources/` 为 Swift 源码，`Resources/` 包含图标、应用信息与通用示例，`Tests/` 包含独立的 AppKit 测试。测试使用临时工作流、独立偏好域和临时剪贴板。构建产物输出到 `dist/`，不执行安装。来源核对与测试边界见 [验证记录](VERIFICATION.md)。
