# Antigravity · 白璃流光

> 给 Google Antigravity 加一层「白璃流光」外观：开屏动画、循环动态壁纸、毛玻璃界面控制、本地素材库与音乐播放器、输入框七彩棱镜流光、互动桌宠。
> 非官方项目，与 Google 无关；**不修改 `Antigravity.app` 的任何安装文件**。

![Antigravity · 白璃流光 演示](assets/antigravity-demo.gif)

## 安装

### 方式一：一行命令（npm）

```bash
npx antigravity-baili-macos@latest
```

脚本会从本仓库 Release 下载 `Antigravity-Baili-Glow-v1.3.11-arm64.zip` 到当前目录，并用内置 SHA-256 校验。下载后解压、拖进 `/Applications`：

```bash
unzip Antigravity-Baili-Glow-v1.3.11-arm64.zip
mv "Antigravity · 白璃流光.app" /Applications/
xattr -dr com.apple.quarantine "/Applications/Antigravity · 白璃流光.app"   # 首次打开提示「已损坏」时执行
```

`npx antigravity-baili-macos@latest --url` 只打印下载地址；`--out <目录>` 可指定保存位置。

### 方式二：直接下载

**[⬇ 下载 macOS 完整包 v1.3.11（约 143 MB）](https://github.com/surunlang-creator/Antigravity-baili-macos/releases/download/v1.3.11/Antigravity-Baili-Glow-v1.3.11-arm64.zip)**

```
SHA-256: 9d6581bad57a9ee0e0f4e27cc8f6f3167d87690802d6869940359c5b5fa1ac94
```

也可以直接 clone 本仓库，App 就在 `Antigravity · 白璃流光.app`（仓库里是完整包，含全部影片，所以有 146 MB）。

> npm 包（[antigravity-baili-macos](https://www.npmjs.com/package/antigravity-baili-macos)）只包含约 5 KB 的下载脚本，App 本体仍来自上面的 GitHub Release。

## 它是什么

官方 Antigravity 是 Google 的 AI 编程客户端（Electron）。本项目是一个**外置伴侣程序**，分两层工作：

- **Swift 启动器**（`Contents/MacOS/Antigravity-Baili-Launcher`）：在窗口之上播放开屏动画与循环背景，提供菜单栏入口，负责启动/重开/接管官方客户端。
- **外观层注入**（`Contents/Resources/runtime/`）：通过本机回环调试端口（`127.0.0.1`）把一层 CSS/DOM 外观注入 Antigravity 页面——毛玻璃会话栏、流光输入框、素材库、音乐播放器、桌宠。完全退出 Antigravity 后端口自动关闭。

## 功能

**开屏与背景**

- 开屏动画：字幕、跳过按钮、音量可调，可关掉只留背景
- 循环动态壁纸 + 背景不透明度（残留浓度）调节
- 素材库：导入本地图片/视频作背景，搜索、按名称/最近/类型排序，背景视频可开声音并调音量
- 音乐播放器：添加本地音乐、播放进度、音量、上一首/下一首、顺序播放

**窗口内外观（右上角「反重力设置」）**

- 明暗模式：跟随系统 / 暗色 / 亮色；两套主题：暗夜玻璃 / 暖白雾紫
- 20+ 项毛玻璃参数：窗口背景颜色与透明度、内容透明度、玻璃模糊、边框颜色与大小、流光颜色与强度、文字大小与字体颜色、输入框透明度与玻璃强度、左侧会话栏玻璃、右侧浏览器透明度
- 输入框莫奈七彩棱镜流光
- 减少动态效果、重播开场、暂停背景、恢复原外观、恢复反重力默认

**桌宠与入口**

- 「流光 · 桌宠」面板
- 悬浮按钮栏可拖动，双击回到右上角默认位置
- 菜单栏：以完整流光模式启动/重开、刷新流光界面、素材库、流光与桌宠设置、播放一次开屏动画、退出反重力流光监听

## 运行条件

- macOS 13 或更高版本，Apple Silicon（arm64）
- 已安装 [Node.js](https://nodejs.org/)（启动器只在 `/usr/local/bin/node` 或 `/opt/homebrew/bin/node` 查找）
- 本机已安装官方 Antigravity（默认 `/Applications/Antigravity.app`；可用环境变量 `BAILI_ANTIGRAVITY_APP` 指定其他路径）

## 安装

1. 下载上面的 zip 并解压，把 **`Antigravity · 白璃流光.app`** 拖进「应用程序」。
2. 双击打开。首次启动会询问是否开启本机外观层，确认后可按「macOS 账户 + 签名版本」记住。
3. 顶部菜单栏图标 → **流光与桌宠设置…**，按需调整外观、素材库与音乐。
4. 想每次都带完整流光：把 App 固定到程序坞，从它启动；或在菜单里选 **以完整流光模式启动 / 重开…**。

从原图标（`Antigravity.app`）启动时不会开启本机接口，只会保留外置开屏动画与动态壁纸；菜单里的「点原图标启动时自动接管为完整流光模式」可以在这种情况下自动切换。

## 常见问题

**提示「已损坏，无法打开」或「无法验证开发者」**
本 App 只做了本地临时签名（ad-hoc），没有 Apple 公证。到终端执行一次：

```bash
xattr -dr com.apple.quarantine "/Applications/Antigravity · 白璃流光.app"
```

**启动后没有流光输入框和桌宠**
完整外观层需要打开本机调试端口，只在「完整流光模式」下生效。用菜单栏的 **以完整流光模式启动 / 重开…**。

**找不到 Node.js**
启动器只认 `/usr/local/bin/node` 或 `/opt/homebrew/bin/node`，装好 Node 22+ 后确认其中之一存在。

**安全提示 / 端口什么时候关**
完整模式会在 `127.0.0.1` 上开一个调试端口供外观层注入，仅本机可连。**恢复外观不会关闭端口**，要完全退出 Antigravity 才关闭。

**导入的背景和音乐存在哪**
存在 App 自己的数据目录（IndexedDB）里，删除应用数据目录会丢素材。

## 目录结构

```
Antigravity · 白璃流光.app/
├── Contents/
│   ├── Info.plist                      # local.surunlang.baili-antigravity-glow, 1.3.11
│   ├── MacOS/Antigravity-Baili-Launcher # Swift 启动器（arm64，ad-hoc 签名）
│   └── Resources/
│       ├── NativeSource/               # 启动器源码 main.swift + build.sh（GPL-3.0）
│       ├── runtime/                    # Node 外观层与启动素材（MIT）
│       │   ├── launcher.mjs            # 启动、连接、开屏
│       │   ├── integration.mjs         # 注入窗口内的设置/素材库/桌宠
│       │   ├── dsh/                    # 桌宠与面板运行时
│       │   └── *.mp4                   # 开屏与壁纸影片
│       ├── antigravity/                # 开屏与循环影片
│       └── wynneceles/                 # 动画素材与版权说明
└── _CodeSignature/
```

重新编译启动器（需要 Xcode 命令行工具）：

```bash
cd "Antigravity · 白璃流光.app/Contents/Resources/NativeSource"
./build.sh
```

## 授权

| 内容 | 授权 |
| --- | --- |
| 启动器源码 `main.swift` | GNU GPL v3，见 [COPYING](COPYING) |
| `runtime/` 脚本 | MIT，见 [LICENSE](LICENSE) |
| 动画素材（`antigravity/`、`wynneceles/`） | CC BY-NC-ND 4.0：可原样转发分享，**不可商用、不可修改后发布**，详见 App 内 `Resources/wynneceles/LICENSE.md`、`CREDITS.md` |
| 开屏音效 | Freesound CC0 1.0 素材混音；配音由 ElevenLabs 生成 |

第三方与素材声明见 [ASSET-NOTICE.md](ASSET-NOTICE.md) 和 [UPSTREAM.txt](UPSTREAM.txt)。

## 来源与致谢

- 运行时与素材框架：基于 [chenyi380/baili-codex](https://github.com/chenyi380/baili-codex) 的 macOS 适配
- 动画素材：[wynneceles/ai-boot-animations](https://github.com/wynneceles/ai-boot-animations)
- Antigravity 及相关名称属于其各自权利人；本项目非官方，不分发官方客户端、账号或凭据。

---

与 macOS 版 Codex 同类项目：[baili-codex-macos](https://github.com/surunlang-creator/baili-codex-macos)
