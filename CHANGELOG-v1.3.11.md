# v1.3.11

Antigravity · 白璃流光 首个公开版本。

## 下载

- `Antigravity-Baili-Glow-v1.3.11-arm64.zip`（143 MB）
- SHA-256：`9d6581bad57a9ee0e0f4e27cc8f6f3167d87690802d6869940359c5b5fa1ac94`

## 包含

- Swift 启动器 1.3.11（arm64，ad-hoc 签名）：开屏动画、循环背景、菜单栏控制、完整流光模式接管
- 外观层（Node 运行时）：反重力设置、素材库、音乐播放器、输入框七彩棱镜流光、流光 · 桌宠
- 内置素材：`antigravity/intro.mp4`、`antigravity/loop.mp4`、`runtime/startup.mp4`、`runtime/wallpaper.mp4`
- 启动器源码 `Contents/Resources/NativeSource/main.swift`（GPL-3.0）与 `runtime/`（MIT）

## 要求

- macOS 13+，Apple Silicon
- Node.js（`/usr/local/bin/node` 或 `/opt/homebrew/bin/node`）
- 已安装官方 Antigravity（默认 `/Applications/Antigravity.app`）

## 已知限制

- 本地临时签名、未做 Apple 公证：从浏览器下载后首次打开若提示「已损坏」，执行
  `xattr -dr com.apple.quarantine "/Applications/Antigravity · 白璃流光.app"`
- 完整外观层依赖本机回环调试端口（127.0.0.1）；恢复外观不会关闭端口，完全退出 Antigravity 后关闭
- 仅提供 arm64 构建
