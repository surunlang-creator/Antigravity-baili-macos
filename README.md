# Antigravity · 白璃流光（macOS）

把官方 [Antigravity](https://antigravity.google/) 变成「反重力流光」形态的 macOS 外置伴侣程序：开屏动画、循环动态壁纸、毛玻璃外观控制、本地素材库与音乐播放器、输入框七彩棱镜流光、互动桌宠、推理档位滑条。

**非官方外观项目**，与 Google / Antigravity 官方无关；不修改 `Antigravity.app` 的任何安装文件。

## 下载与安装

仓库内已包含完整 App（`Antigravity · 白璃流光.app`，约 146 MB，体积主要来自内置影片）：

```bash
git clone https://github.com/surunlang-creator/Antigravity-baili-macos.git
```

然后把 `Antigravity · 白璃流光.app` 拖到「应用程序」，双击打开即可。

> 页面右上角 **Code → Download ZIP** 下载的是整包源码＋App；只想拿 App 的话，clone 后取 app 即可。

## 运行条件

- macOS 13 或更高版本，Apple Silicon（arm64）
- 已安装 [Node.js](https://nodejs.org/)（本机实测 v24；启动器只在 `/usr/local/bin/node` 或 `/opt/homebrew/bin/node` 查找）
- 本机已安装官方 Antigravity（默认 `/Applications/Antigravity.app`，可用环境变量 `BAILI_ANTIGRAVITY_APP` 指定其他路径）

## 使用

1. 双击「Antigravity · 白璃流光」。首次启动会播放开屏动画并接手动态壁纸。
2. 菜单栏图标 → **流光与桌宠设置…**：背景强度、明暗模式、面板透明度、素材库、音乐播放等。
3. 菜单栏图标 → **以完整流光模式启动 / 重开…**：加载窗口内的棱镜输入框、桌宠与外观控制。
4. 菜单栏图标 → **刷新流光界面** / **退出反重力流光监听**：重载或停止接管。

首次需要开启官方客户端的本机调试端口，程序会要求确认，确认后可按 macOS 账户 + 签名版本记住。

## 功能

- 保留官方参考程序的开屏动画（`antigravity/intro.mp4`）与循环壁纸（`antigravity/loop.mp4`）
- 21 项毛玻璃外观控制、输入框莫奈七彩棱镜流光
- 本地素材库（图片 / 视频封面 / 音乐）与播放进度、音量、顺序／循环／随机
- 互动桌宠、推理档位滑条
- 从原图标启动时可自动接管为完整流光模式
- 状态目录：`~/Library/Application Support/Antigravity-Baili-Glow`；日志：`~/Library/Logs/Antigravity-Baili`

## 目录结构

```
Antigravity · 白璃流光.app/
├── Contents/
│   ├── Info.plist              # bundle: local.surunlang.baili-antigravity-glow, 1.3.11
│   ├── MacOS/
│   │   └── Antigravity-Baili-Launcher   # Swift 启动器（arm64，ad-hoc 签名）
│   └── Resources/
│       ├── NativeSource/       # 启动器源码 main.swift + build.sh（GPL-3.0）
│       ├── runtime/            # Node 运行时脚本与启动素材（MIT）
│       ├── antigravity/        # 开屏与循环影片
│       └── wynneceles/         # 动画素材与版权说明
└── ...
```

重新编译启动器：`cd "Contents/Resources/NativeSource" && ./build.sh`（需要 Xcode 命令行工具）。

## 授权

| 内容 | 授权 |
| --- | --- |
| 启动器源码 `main.swift` | GNU GPL v3，见 [COPYING](COPYING) |
| `runtime/` 脚本 | MIT，见 [LICENSE](LICENSE) |
| 动画素材（`antigravity/`、`wynneceles/`） | CC BY-NC-ND 4.0，不可商用、不可修改后发布，详见 App 内 `Resources/wynneceles/LICENSE.md` 与 `CREDITS.md` |
| 开屏音效 | Freesound CC0 1.0 混音，配音由 ElevenLabs 生成 |

第三方与素材声明见 [ASSET-NOTICE.md](ASSET-NOTICE.md)、[UPSTREAM.txt](UPSTREAM.txt)。

## 来源

- 运行时与素材框架：基于 [chenyi380/baili-codex](https://github.com/chenyi380/baili-codex) 的 macOS 适配
- 动画素材：[wynneceles/ai-boot-animations](https://github.com/wynneceles/ai-boot-animations)
- Antigravity 相关名称属于其各自权利人；本项目非官方，不分发官方客户端、账号或凭据。
