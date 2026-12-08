// Antigravity · 反重力流光 —— 外置浮层与完整流光伴侣程序
// 保留 Antigravity 参考程序的默认开场动画（antigravity/intro.mp4）与默认循环壁纸（antigravity/loop.mp4），
// 并完整迁移素材库、音乐播放器、21 项毛玻璃外观控制、输入框莫奈七彩棱镜流光、互动桌宠、推理档位滑条全部功能。
// 不修改 Antigravity.app 的任何安装文件。
//
// Copyright (C) 2026 wynneceles
// 本程序以 GNU GPL v3 发布，见仓库根目录 LICENSE / COPYING。

import Network
import UniformTypeIdentifiers
import AppKit
import AVFoundation
import CoreImage

let targetBundleID = "com.google.antigravity"
let reopenNote = Notification.Name("local.surunlang.baili-antigravity-glow.reopen")
let showSettingsNote = Notification.Name("local.surunlang.baili-antigravity-glow.show-settings")
let refreshInterfaceNote = Notification.Name("local.surunlang.baili-antigravity-glow.refresh-interface")
let legacyReplayNote = Notification.Name("local.antigravity-baili.replay")
let legacyOpenGlowNote = Notification.Name("local.antigravity-baili.open-glow-settings")

// MARK: - 配置（默认参数与参考程序 AntigravityBootAnimation 1.2.0 严格对齐）

struct Config: Codable {
    var playIntro = true
    var loopBackground = true
    var autoTakeover = true
    var fadeStartSeconds = 12.93
    var fadeDurationSeconds = 1.2
    var residualAlpha = 0.25
    var introVolume = 1.0
    var showSubtitles = false
    var subtitleFadeSeconds = 0.5
    var subtitleWidthRatio = 0.6
    var subtitles: [Subtitle] = [
        Subtitle(text: "Where twin stars align, my blades carve a new horizon.", start: 2.68, end: 6.86),
        Subtitle(text: "Ready to rewrite the universe?", start: 8.0, end: 10.2),
    ]

    static let wynneSubtitles: [Subtitle] = [
        Subtitle(text: "Every answer... is already in my hand.", start: 3.2, end: 7.2),
        Subtitle(text: "All I lack... is your question.", start: 8.65, end: 11.6),
    ]

    init() {}

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        let def = Config()
        func get<T: Decodable>(_ k: CodingKeys, _ fallback: T) -> T {
            ((try? c.decodeIfPresent(T.self, forKey: k)) ?? nil) ?? fallback
        }
        let legacyEnabled = ((try? d.container(keyedBy: Legacy.self).decodeIfPresent(Bool.self, forKey: .enabled)) ?? nil)
        playIntro = get(.playIntro, legacyEnabled ?? def.playIntro)
        loopBackground = get(.loopBackground, def.loopBackground)
        autoTakeover = get(.autoTakeover, def.autoTakeover)
        fadeStartSeconds = get(.fadeStartSeconds, def.fadeStartSeconds)
        fadeDurationSeconds = get(.fadeDurationSeconds, def.fadeDurationSeconds)
        residualAlpha = max(0, min(1, get(.residualAlpha, def.residualAlpha)))
        introVolume = max(0, min(1, get(.introVolume, def.introVolume)))
        showSubtitles = get(.showSubtitles, def.showSubtitles)
        subtitleFadeSeconds = get(.subtitleFadeSeconds, def.subtitleFadeSeconds)
        subtitleWidthRatio = get(.subtitleWidthRatio, def.subtitleWidthRatio)
        subtitles = get(.subtitles, def.subtitles)
    }
    private enum Legacy: String, CodingKey { case enabled }

    static var dir: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/BailiAntigravityGlow")
    }
    static var file: URL { dir.appendingPathComponent("config.json") }

    static func load() -> Config {
        guard let data = try? Data(contentsOf: file),
              let c = try? JSONDecoder().decode(Config.self, from: data) else {
            let c = Config(); c.save(); return c
        }
        c.save()
        return c
    }
    func save() {
        try? FileManager.default.createDirectory(at: Config.dir, withIntermediateDirectories: true)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? enc.encode(self).write(to: Config.file)
    }
}

struct Subtitle: Codable { var text: String; var start: Double; var end: Double }

// MARK: - 日志

let logURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Logs/BailiAntigravityGlow.log")

func log(_ msg: String) {
    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
    let line = "\(f.string(from: Date())) \(msg)\n"
    if let h = try? FileHandle(forWritingTo: logURL) {
        h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
    } else {
        try? line.data(using: .utf8)!.write(to: logURL)
    }
}

// MARK: - 进程调试端口与状态探测（支持原图标启动自动无缝接管）

func runProcessCapture(_ executable: String, _ arguments: [String]) -> String {
    let p = Process()
    let out = Pipe()
    p.executableURL = URL(fileURLWithPath: executable)
    p.arguments = arguments
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    do {
        try p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    } catch {
        return ""
    }
}

func detectRemoteDebuggingPort(pid: pid_t) -> Int? {
    guard pid > 0 else { return nil }
    let cmd = runProcessCapture("/bin/ps", ["-p", String(pid), "-o", "command="])
    guard !cmd.isEmpty,
          let regex = try? NSRegularExpression(pattern: #"--remote-debugging-port=(\d+)"#),
          let match = regex.firstMatch(in: cmd, range: NSRange(cmd.startIndex..., in: cmd)),
          let range = Range(match.range(at: 1), in: cmd),
          let port = Int(cmd[range]),
          (1024...65535).contains(port) else {
        return nil
    }
    return port
}

func isShipItUpdaterRunning() -> Bool {
    let myUID = String(getuid())
    let out = runProcessCapture("/bin/ps", ["-axo", "uid=,comm="])
    for raw in out.split(separator: "\n") {
        let line = raw.trimmingCharacters(in: .whitespaces)
        let parts = line.split(maxSplits: 1, whereSeparator: { $0.isWhitespace })
        guard parts.count == 2, String(parts[0]) == myUID else { continue }
        let comm = String(parts[1])
        if comm == "ShipIt" || comm.hasSuffix("/ShipIt") { return true }
    }
    return false
}

func hasLingeringAntigravityMainProcess() -> Bool {
    let myUID = String(getuid())
    let out = runProcessCapture("/bin/ps", ["-axo", "uid=,comm="])
    for raw in out.split(separator: "\n") {
        let line = raw.trimmingCharacters(in: .whitespaces)
        let parts = line.split(maxSplits: 1, whereSeparator: { $0.isWhitespace })
        guard parts.count == 2, String(parts[0]) == myUID else { continue }
        let comm = String(parts[1])
        if comm.hasSuffix("/Antigravity.app/Contents/MacOS/Antigravity") { return true }
    }
    return false
}

// MARK: - 查找 Antigravity 主窗口

struct TargetWindow { let number: Int; let cocoaFrame: NSRect; let coveredByOtherApp: Bool }

func findTargetWindow(pid: pid_t) -> TargetWindow? {
    guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                kCGNullWindowID) as? [[String: Any]] else { return nil }
    var best: (Int, CGRect)?
    for w in list {
        guard (w[kCGWindowOwnerPID as String] as? Int32) == pid,
              (w[kCGWindowLayer as String] as? Int) == 0,
              let num = w[kCGWindowNumber as String] as? Int,
              let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { continue }
        if let a = w[kCGWindowAlpha as String] as? Double, a <= 0 { continue }
        let r = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
        if r.width < 360 || r.height < 240 { continue }
        if best == nil || r.width * r.height > best!.1.width * best!.1.height { best = (num, r) }
    }
    guard let (num, r) = best, let primary = NSScreen.screens.first else { return nil }
    let me = getpid()
    var covered = false
    for w in list {
        if (w[kCGWindowNumber as String] as? Int) == num { break }
        guard let owner = w[kCGWindowOwnerPID as String] as? Int32, owner != pid, owner != me,
              (w[kCGWindowLayer as String] as? Int) == 0,
              let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { continue }
        if let a = w[kCGWindowAlpha as String] as? Double, a <= 0 { continue }
        if CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0).intersects(r) {
            covered = true; break
        }
    }
    let y = primary.frame.height - r.origin.y - r.height
    return TargetWindow(number: num, cocoaFrame: NSRect(x: r.origin.x, y: y, width: r.width, height: r.height),
                        coveredByOtherApp: covered)
}

// MARK: - 视频时间线校验

struct Timeline { let asset: AVAsset; let loopStart: CMTime }

func buildTimeline(intro: URL?, loop: URL, repeats: Int = 5000) -> Timeline {
    let comp = AVMutableComposition()
    let vT = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
    let aT = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
    var cursor = CMTime.zero

    func append(_ url: URL, audioEnabled: Bool) {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let sv = asset.tracks(withMediaType: .video).first else { return }
        let vDur = sv.timeRange.duration
        try? vT.insertTimeRange(CMTimeRange(start: sv.timeRange.start, duration: vDur), of: sv, at: cursor)
        if vT.preferredTransform != sv.preferredTransform { vT.preferredTransform = sv.preferredTransform }
        if audioEnabled, let sa = asset.tracks(withMediaType: .audio).first {
            let aDur = CMTimeMinimum(sa.timeRange.duration, vDur)
            try? aT.insertTimeRange(CMTimeRange(start: sa.timeRange.start, duration: aDur), of: sa, at: cursor)
        }
        cursor = cursor + vDur
    }

    if let intro { append(intro, audioEnabled: true) }
    let loopStart = cursor
    for _ in 0..<repeats { append(loop, audioEnabled: false) }
    return Timeline(asset: comp.copy() as! AVComposition, loopStart: loopStart)
}

// MARK: - 无激活透明浮层窗口与视图（彻底杜绝未解码前的黑屏遮挡）

final class PassiveOverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

func makeOverlayPanel(_ frame: NSRect) -> PassiveOverlayPanel {
    let w = PassiveOverlayPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    w.isOpaque = false
    w.backgroundColor = .clear
    w.hasShadow = false
    w.hidesOnDeactivate = false
    w.isReleasedWhenClosed = false
    w.level = .normal
    w.collectionBehavior = [.canJoinAllSpaces, .transient, .fullScreenAuxiliary, .ignoresCycle]
    return w
}

final class PlayerView: NSView {
    let playerLayer = AVPlayerLayer()
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer = CALayer()
        // 绝不使用黑色底色，避免首帧解码前遮黑整个 Antigravity 窗口
        layer!.backgroundColor = NSColor.clear.cgColor
        layer!.cornerRadius = 16
        layer!.masksToBounds = true
        playerLayer.videoGravity = .resizeAspectFill
        playerLayer.frame = bounds
        playerLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        layer!.addSublayer(playerLayer)
    }
    required init?(coder: NSCoder) { fatalError() }
}

final class SkipButtonView: NSView {
    var onClick: (() -> Void)?
    private let label: NSTextField
    init(frame: NSRect, title: String = "跳过动画 ›") {
        label = NSTextField(labelWithString: title)
        super.init(frame: frame)
        wantsLayer = true
        layer!.cornerRadius = frame.height / 2
        layer!.backgroundColor = NSColor(white: 0.08, alpha: 0.72).cgColor
        layer!.borderColor = NSColor(white: 1, alpha: 0.45).cgColor
        layer!.borderWidth = 1
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .white
        label.alignment = .center
        label.frame = NSRect(x: 0, y: (frame.height - 17) / 2, width: frame.width, height: 17)
        addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

final class SubtitleView: NSView {
    let outline = NSTextField(labelWithString: "")
    let fill = NSTextField(labelWithString: "")
    let label = NSView()
    var widthRatio = 0.6
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        label.wantsLayer = true
        label.alphaValue = 0
        for f in [outline, fill] { f.alignment = .center; label.addSubview(f) }
        addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError() }

    func setText(_ text: String) {
        let size = max(18, min(bounds.width * widthRatio / 15.5, bounds.height * 0.09))
        let font = NSFont(name: "BodoniSvtyTwoITCTT-BookIta", size: size)
            ?? NSFontManager.shared.convert(NSFont(name: "Georgia", size: size) ?? .systemFont(ofSize: size), toHaveTrait: .italicFontMask)
        let para = NSMutableParagraphStyle(); para.alignment = .center
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(white: 0, alpha: 0.75)
        shadow.shadowBlurRadius = size * 0.25
        shadow.shadowOffset = .zero
        outline.attributedStringValue = NSAttributedString(string: text, attributes: [
            .font: font, .paragraphStyle: para, .foregroundColor: NSColor.clear,
            .strokeColor: NSColor(white: 0, alpha: 0.9), .strokeWidth: 5.0,
            .shadow: shadow,
        ])
        fill.attributedStringValue = NSAttributedString(string: text, attributes: [
            .font: font, .paragraphStyle: para, .foregroundColor: NSColor.white,
        ])
        layoutLabel()
    }
    func layoutLabel() {
        fill.sizeToFit()
        let w = min(fill.frame.width + 24, bounds.width - 40), h = fill.frame.height + 12
        label.frame = NSRect(x: (bounds.width - w) / 2, y: bounds.height * 0.15 - h / 2, width: w, height: h)
        outline.frame = label.bounds; fill.frame = label.bounds
    }
    override func layout() { super.layout(); layoutLabel() }
}

// MARK: - 启动与外置壁纸浮层

final class Show {
    enum Phase { case intro, revealed, ending, done }

    let pid: pid_t
    var config: Config
    let withIntro: Bool
    let onDone: () -> Void
    var phase = Phase.intro

    let overlay: PassiveOverlayPanel
    let skipWin: PassiveOverlayPanel
    let subWin: PassiveOverlayPanel
    let subView: SubtitleView
    let playerView: PlayerView
    let player = AVPlayer()
    let loopURL: URL
    var loopQueue: AVQueuePlayer?
    var looper: AVPlayerLooper?
    let item: AVPlayerItem
    var subObserver: Any?
    var currentSub = -1
    var tick: Timer?
    var rampTimer: Timer?
    var timeObserver: Any?
    var endObserver: NSObjectProtocol?
    var failObserver: NSObjectProtocol?
    var activateObs: NSObjectProtocol?
    var inLoopAudio = false
    var firstFrameReady = false
    let createdAt = Date()
    var lastTarget = -1
    var lastFrame = NSRect.zero
    var sysAnim = false
    var stableSince = Date()
    var lastOtherActivation = Date.distantPast

    init(pid: pid_t, target: TargetWindow, config: Config, withIntro: Bool,
         introURL: URL, loopURL: URL, onDone: @escaping () -> Void) {
        self.pid = pid; self.config = config; self.withIntro = withIntro; self.onDone = onDone
        self.loopURL = loopURL
        item = AVPlayerItem(url: introURL)

        overlay = makeOverlayPanel(target.cocoaFrame)
        overlay.ignoresMouseEvents = true   // 永不冻结用户对 Antigravity 窗口的操作；仅「跳过动画」按钮接点击
        playerView = PlayerView(frame: NSRect(origin: .zero, size: target.cocoaFrame.size))
        playerView.autoresizingMask = [.width, .height]
        overlay.contentView = playerView

        skipWin = makeOverlayPanel(NSRect(x: 0, y: 0, width: 96, height: 32))
        skipWin.ignoresMouseEvents = false
        let btn = SkipButtonView(frame: NSRect(x: 0, y: 0, width: 96, height: 32), title: "跳过动画 ›")
        skipWin.contentView = btn

        subWin = makeOverlayPanel(target.cocoaFrame)
        subWin.ignoresMouseEvents = true
        subView = SubtitleView(frame: NSRect(origin: .zero, size: target.cocoaFrame.size))
        subView.autoresizingMask = [.width, .height]
        subWin.contentView = subView
        btn.onClick = { [weak self] in self?.skipIntro() }

        playerView.playerLayer.player = player
        player.replaceCurrentItem(with: item)
        player.actionAtItemEnd = .none

        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            self?.beginWallpaper()
        }
        failObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            self?.beginWallpaper()
        }

        if withIntro {
            // alphaValue = 0.01 让 macOS WindowServer 立刻开始硬件解码与合成首帧，而肉眼完全无黑屏闪烁
            overlay.alphaValue = 0.01
            skipWin.alphaValue = 0
            player.volume = Float(config.introVolume)
            player.isMuted = config.introVolume <= 0
            let fadeAt = CMTime(seconds: max(0.5, config.fadeStartSeconds), preferredTimescale: 600)
            timeObserver = player.addBoundaryTimeObserver(forTimes: [NSValue(time: fadeAt)], queue: .main) { [weak self] in
                self?.reveal()
            }
            if config.showSubtitles && !config.subtitles.isEmpty {
                subObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 30), queue: .main) { [weak self] t in
                    self?.updateSubtitle(at: t.seconds)
                }
            }
        } else {
            phase = .revealed
            inLoopAudio = true
            firstFrameReady = true
            overlay.alphaValue = 0.01
            player.volume = 0
        }

        place(target)
        if withIntro {
            overlay.addChildWindow(subWin, ordered: .above)
            overlay.addChildWindow(skipWin, ordered: .above)
        }
        overlay.level = target.coveredByOtherApp ? .normal : .floating
        if overlay.level == .floating {
            overlay.orderFrontRegardless()
        } else {
            overlay.order(.above, relativeTo: target.number)
        }

        if withIntro {
            player.play()
        } else {
            beginWallpaper()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = config.fadeDurationSeconds
                overlay.animator().alphaValue = config.residualAlpha
            }
        }
        log(withIntro ? "开始播放开屏动画，Antigravity 窗口 \(target.number) \(target.cocoaFrame)"
                      : "直接开启循环背景，Antigravity 窗口 \(target.number)")

        tick = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.follow() }
        RunLoop.main.add(tick!, forMode: .common)
        activateObs = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if let self, let app, app.processIdentifier != self.pid, app.processIdentifier != getpid() {
                self.lastOtherActivation = Date()
                if self.overlay.level != .normal {
                    for w in [self.overlay, self.subWin, self.skipWin] { w.level = .normal }
                    if self.lastTarget >= 0 { self.overlay.order(.above, relativeTo: self.lastTarget) }
                }
            }
            self?.follow()
        }
    }

    func place(_ t: TargetWindow) {
        if t.cocoaFrame != lastFrame {
            overlay.setFrame(t.cocoaFrame, display: true)
            subWin.setFrame(t.cocoaFrame, display: true)
            let f = t.cocoaFrame
            skipWin.setFrameOrigin(NSPoint(x: f.maxX - 96 - 18, y: f.maxY - 32 - 48))
            lastFrame = f
        }
    }

    func follow() {
        guard phase != .done else { return }
        guard let t = findTargetWindow(pid: pid) else {
            if overlay.isVisible { overlay.orderOut(nil) }
            sysAnim = true; stableSince = Date()
            if NSRunningApplication(processIdentifier: pid) == nil { finish(fast: true) }
            return
        }

        if phase == .intro && !firstFrameReady {
            if item.status == .failed || Date().timeIntervalSince(createdAt) > 3.2 {
                log("开场首帧超时或解码异常，自动跳过避免遮挡")
                firstFrameReady = true
                skipIntro()
                return
            }
            if playerView.playerLayer.isReadyForDisplay {
                firstFrameReady = true
                overlay.alphaValue = 1.0
                skipWin.alphaValue = 1.0
                log("开场动画首帧已出画面（\(Int(Date().timeIntervalSince(createdAt) * 1000))ms）")
            }
        }

        let mouseDown = NSEvent.pressedMouseButtons & 1 != 0
        if t.cocoaFrame != lastFrame {
            // 启动前 1.2 秒内窗口恢复尺寸不算系统最小化动画，避免刚开窗被误隐藏
            let pastStartup = Date().timeIntervalSince(createdAt) > 1.2
            if pastStartup && !mouseDown && !sysAnim && overlay.isVisible { sysAnim = true }
            if sysAnim { stableSince = Date(); lastFrame = t.cocoaFrame }
        }
        if sysAnim {
            if overlay.isVisible { overlay.orderOut(nil) }
            if Date().timeIntervalSince(stableSince) < 0.18 { return }
            sysAnim = false
            lastFrame = .zero
        }
        place(t)
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1
        let otherJustActivated = frontPID != pid && Date().timeIntervalSince(lastOtherActivation) < 0.3
        let level: NSWindow.Level = !t.coveredByOtherApp && !otherJustActivated ? .floating : .normal
        if overlay.level != level {
            for w in [overlay, subWin, skipWin] { w.level = level }
        }
        let wasVisible = overlay.isVisible
        if level == .normal { overlay.order(.above, relativeTo: t.number) }
        else if !wasVisible { overlay.orderFrontRegardless() }
        if t.number != lastTarget { lastTarget = t.number }
    }

    func skipIntro() {
        guard phase == .intro else { return }
        log("跳过开屏")
        guard config.loopBackground else { finish(fast: true); return }
        hideSubtitles()
        beginWallpaper()
    }

    func beginWallpaper() {
        guard phase != .ending, phase != .done, looper == nil else { return }
        if phase == .intro { reveal(quick: true) }
        guard phase == .revealed else { return }
        player.pause()
        let queue = AVQueuePlayer()
        queue.isMuted = true
        queue.volume = 0
        loopQueue = queue
        looper = AVPlayerLooper(player: queue, templateItem: AVPlayerItem(url: loopURL))
        inLoopAudio = true
        playerView.playerLayer.player = queue
        queue.play()
    }

    func updateSubtitle(at t: Double) {
        guard phase == .intro || phase == .revealed, config.showSubtitles else { return }
        let fade = config.subtitleFadeSeconds
        guard let i = config.subtitles.firstIndex(where: { t >= $0.start && t <= $0.end }) else {
            subView.label.alphaValue = 0; return
        }
        let sub = config.subtitles[i]
        if i != currentSub { currentSub = i; subView.widthRatio = config.subtitleWidthRatio; subView.setText(sub.text) }
        let a = min(1, (t - sub.start) / fade, (sub.end - t) / fade)
        subView.label.alphaValue = CGFloat(max(0, a))
    }

    func hideSubtitles() {
        if let o = subObserver { player.removeTimeObserver(o); subObserver = nil }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.35
            subView.label.animator().alphaValue = 0
        }
    }

    func reveal(quick: Bool = false) {
        guard phase == .intro else { return }
        phase = .revealed
        firstFrameReady = true
        overlay.ignoresMouseEvents = true
        overlay.removeChildWindow(skipWin); skipWin.orderOut(nil)
        if !config.loopBackground {
            finish(fast: false); return
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = quick ? 0.65 : config.fadeDurationSeconds
            overlay.animator().alphaValue = config.residualAlpha
        }
    }

    func apply(_ c: Config) {
        config = c
        guard phase != .ending && phase != .done else { return }
        if phase == .revealed { overlay.alphaValue = c.residualAlpha }
        rampTimer?.invalidate()
        player.volume = inLoopAudio ? 0 : Float(c.introVolume)
        player.isMuted = inLoopAudio || c.introVolume <= 0
    }

    func rampVolume(to target: Float, over seconds: Double, then: (() -> Void)? = nil) {
        rampTimer?.invalidate()
        let start = player.volume, t0 = Date()
        rampTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            let k = min(1, Date().timeIntervalSince(t0) / max(seconds, 0.01))
            self.player.volume = start + (target - start) * Float(k)
            if k >= 1 { timer.invalidate(); then?() }
        }
    }

    func finish(fast: Bool) {
        guard phase != .ending && phase != .done else { return }
        phase = .ending
        overlay.ignoresMouseEvents = true
        let d = fast ? 0.35 : 1.0
        skipWin.orderOut(nil)
        hideSubtitles()
        rampVolume(to: 0, over: d)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = d
            overlay.animator().alphaValue = 0
        }, completionHandler: { [weak self] in self?.teardown() })
    }

    func teardown() {
        guard phase != .done else { return }
        phase = .done
        tick?.invalidate(); rampTimer?.invalidate()
        if let o = timeObserver { player.removeTimeObserver(o) }
        if let o = subObserver { player.removeTimeObserver(o) }
        if let o = endObserver { NotificationCenter.default.removeObserver(o) }
        if let o = failObserver { NotificationCenter.default.removeObserver(o) }
        if let o = activateObs { NSWorkspace.shared.notificationCenter.removeObserver(o) }
        looper?.disableLooping(); loopQueue?.pause(); loopQueue?.removeAllItems()
        playerView.playerLayer.player = nil; looper = nil; loopQueue = nil
        player.pause(); player.replaceCurrentItem(with: nil)
        overlay.removeChildWindow(skipWin); overlay.removeChildWindow(subWin)
        skipWin.orderOut(nil); subWin.orderOut(nil); overlay.orderOut(nil)
        onDone()
    }
}

// MARK: - 菜单滑块与设置窗口

final class MenuSlider: NSSlider {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        guard let window, isEnabled else { return }
        func scrub(_ e: NSEvent) {
            let x = convert(e.locationInWindow, from: nil).x
            let fraction = max(0, min(1, (x - 7) / max(1, bounds.width - 14)))
            doubleValue = minValue + fraction * (maxValue - minValue)
            sendAction(action, to: target)
        }
        scrub(event)
        while let next = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp], until: .distantFuture, inMode: .eventTracking, dequeue: true) {
            scrub(next); if next.type == .leftMouseUp { break }
        }
    }
}

final class SliderRow: NSView {
    let slider: NSSlider
    let valueLabel = NSTextField(labelWithString: "")
    var onChange: ((Double) -> Void)?

    init(title: String, value: Double, max: Double) {
        slider = MenuSlider(value: value, minValue: 0, maxValue: max, target: nil, action: nil)
        super.init(frame: NSRect(x: 0, y: 0, width: 260, height: 46))
        let t = NSTextField(labelWithString: title)
        t.font = .menuFont(ofSize: 13)
        t.frame = NSRect(x: 20, y: 24, width: 170, height: 17)
        valueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        valueLabel.textColor = .secondaryLabelColor
        valueLabel.alignment = .right
        valueLabel.frame = NSRect(x: 190, y: 24, width: 50, height: 17)
        slider.frame = NSRect(x: 18, y: 4, width: 224, height: 20)
        slider.isContinuous = true
        slider.target = self; slider.action = #selector(changed)
        addSubview(t); addSubview(valueLabel); addSubview(slider)
        refreshLabel()
    }
    required init?(coder: NSCoder) { fatalError() }
    func refreshLabel() { valueLabel.stringValue = "\(Int((slider.doubleValue * 100).rounded()))%" }
    @objc func changed() { refreshLabel(); onChange?(slider.doubleValue) }
}

final class SettingsWindow: NSWindowController {
    let intro = NSButton(checkboxWithTitle: "打开 Antigravity 时播放开屏动画", target: nil, action: nil)
    let loop = NSButton(checkboxWithTitle: "保留循环动态壁纸", target: nil, action: nil)
    let takeover = NSButton(checkboxWithTitle: "点原图标启动时自动接管为完整流光模式", target: nil, action: nil)
    var rows: [SliderRow] = []
    weak var app: AppDelegate?

    init(app: AppDelegate) {
        self.app = app
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 458),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "反重力设置"
        w.isReleasedWhenClosed = false
        super.init(window: w)
        intro.target = self; intro.action = #selector(toggled)
        loop.target = self; loop.action = #selector(toggledLoop)
        takeover.target = self; takeover.action = #selector(toggledTakeover)
        let c = app.config
        let rAlpha = SliderRow(title: "背景不透明度", value: c.residualAlpha, max: 1)
        rAlpha.onChange = { [weak app] v in app?.update { $0.residualAlpha = v } }
        let rVol = SliderRow(title: "开屏音量", value: c.introVolume, max: 1)
        rVol.onChange = { [weak app] v in app?.update { $0.introVolume = v } }
        rows = [rAlpha, rVol]
        let b1 = NSButton(title: "播放一次开屏动画", target: app, action: #selector(AppDelegate.previewIntro))
        let b2 = NSButton(title: "打开素材库（背景与音乐）…", target: app, action: #selector(AppDelegate.openBackgroundLibrary))
        let b3 = NSButton(title: "打开流光与桌宠设置…", target: app, action: #selector(AppDelegate.openGlowSettings))
        let b4 = NSButton(title: "关掉外置动画 / 背景", target: app, action: #selector(AppDelegate.stopShow))
        let tip = NSTextField(wrappingLabelWithString: "从顶部菜单栏图标可切换开场与背景预设，或在窗口右上角点击「反重力设置」调节左侧会话栏与输入框毛玻璃。")
        tip.font = .systemFont(ofSize: 11); tip.textColor = .secondaryLabelColor
        for r in rows {
            r.widthAnchor.constraint(equalToConstant: 260).isActive = true
            r.heightAnchor.constraint(equalToConstant: 46).isActive = true
        }
        let stack = NSStackView(views: [intro, loop, takeover] + rows + [b1, b2, b3, b4, tip])
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
        tip.preferredMaxLayoutWidth = 280
        w.contentView = stack
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }

    func refresh() {
        guard let c = app?.config else { return }
        intro.state = c.playIntro ? .on : .off
        loop.state = c.loopBackground ? .on : .off
        takeover.state = c.autoTakeover ? .on : .off
        rows[0].slider.doubleValue = c.residualAlpha
        rows[1].slider.doubleValue = c.introVolume
        rows.forEach { $0.refreshLabel() }
    }
    @objc func toggled() {
        app?.update { $0.playIntro = intro.state == .on }
        app?.refreshMenu()
    }
    @objc func toggledLoop() {
        app?.update { $0.loopBackground = loop.state == .on }
        app?.refreshMenu()
    }
    @objc func toggledTakeover() {
        app?.update { $0.autoTakeover = takeover.state == .on }
        app?.refreshMenu()
    }
}

// MARK: - 本机回环同步通道与流式素材库服务

final class DisplayPreferences {
    let token = UUID().uuidString
    private var listener: NWListener?
    private var clients = [ObjectIdentifier: NWConnection]()
    var onAllClientsDisconnected: (() -> Void)?
    var onReplayRequested: (() -> Void)?
    var port: UInt16? { listener?.port?.rawValue }
    var alpha = 0.25
    var preset = "antigravity"
    var revision = 0
    var libraryRequest = ""
    var glowRequest = ""

    func start() {
        let params = NWParameters.tcp
        params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let ws = NWProtocolWebSocket.Options(); ws.autoReplyPing = true
        ws.maximumMessageSize = 512
        params.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)
        guard let l = try? NWListener(using: params) else { return }; listener = l
        l.newConnectionHandler = { [weak self] c in
            guard let self else { c.cancel(); return }; let id = ObjectIdentifier(c)
            c.stateUpdateHandler = { [weak self] state in
                switch state {
                case .failed, .cancelled:
                    let had = self?.clients.removeValue(forKey: id) != nil
                    if had, self?.clients.isEmpty == true { self?.onAllClientsDisconnected?() }
                default: break
                }
            }
            c.start(queue: .main)
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self, weak c] in if self?.clients[id] == nil { c?.cancel() } }
            c.receiveMessage { [weak self] data, _, _, _ in
                guard let self, data == Data(self.token.utf8) else { c.cancel(); return }
                self.clients[id] = c; self.send(c)
                self.listenClient(c, id: id)
            }
        }
        l.start(queue: .main)
    }

    private func listenClient(_ c: NWConnection, id: ObjectIdentifier) {
        c.receiveMessage { [weak self] data, _, _, err in
            guard let self, err == nil, self.clients[id] != nil else { c.cancel(); return }
            if let data, let cmd = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), cmd == "replay" {
                self.onReplayRequested?()
            }
            self.listenClient(c, id: id)
        }
    }

    private func send(_ c: NWConnection) {
        let payload: [String: Any] = [
            "alpha": alpha,
            "preset": preset,
            "revision": revision,
            "libraryRequest": libraryRequest,
            "glowRequest": glowRequest
        ]
        let data = try! JSONSerialization.data(withJSONObject: payload)
        let ctx = NWConnection.ContentContext(identifier: "appearance", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
        c.send(content: data, contentContext: ctx, isComplete: true, completion: .contentProcessed { e in if e != nil { c.cancel() } })
    }
    func publish() { for c in clients.values { send(c) } }
    var hasConnectedClient: Bool { !clients.isEmpty }
}

final class LibraryDaemon {
    private var proc: Process?
    private var stdinPipe: Pipe?
    var port: Int = 0
    private var waiters: [() -> Void] = []

    func start(token: String) {
        guard let node = ["/usr/local/bin/node", "/opt/homebrew/bin/node"].first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return }
        let script = Bundle.main.resourceURL!.appendingPathComponent("runtime/library-server.mjs").path
        guard FileManager.default.fileExists(atPath: script) else { return }
        let p = Process()
        let inPipe = Pipe(), outPipe = Pipe()
        p.executableURL = URL(fileURLWithPath: node)
        p.arguments = [script]
        var env = ProcessInfo.processInfo.environment
        env["BAILI_UI_KEY"] = token
        p.environment = env
        p.standardInput = inPipe
        p.standardOutput = outPipe
        p.standardError = FileHandle.nullDevice
        outPipe.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data = h.availableData
            guard !data.isEmpty, let line = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  let parsed = Int(line.components(separatedBy: .newlines).first ?? "") else { return }
            h.readabilityHandler = nil
            DispatchQueue.main.async {
                guard let self else { return }
                self.port = parsed
                log("素材库与内置视频流回环服务已就绪 port=\(parsed)")
                let pending = self.waiters; self.waiters.removeAll()
                pending.forEach { $0() }
            }
        }
        do {
            try p.run()
            proc = p
            stdinPipe = inPipe
        } catch {
            log("启动素材库服务失败：\(error.localizedDescription)")
        }
    }

    func whenReady(timeout: TimeInterval = 1.2, _ block: @escaping () -> Void) {
        if port > 0 { block(); return }
        var fired = false
        let fire = { if !fired { fired = true; block() } }
        waiters.append(fire)
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: fire)
    }

    func stop() {
        try? stdinPipe?.fileHandleForWriting.close()
        proc?.terminate()
        proc = nil
    }
}

// MARK: - 单次重播开场动画（彻底修复 alphaValue=0 导致 CoreAnimation 不合成首帧超时失效的 Bug）

final class IntroReplay: NSObject {
    private let window: PassiveOverlayPanel
    private let skipWin: PassiveOverlayPanel
    private let view: PlayerView
    private let player: AVPlayer
    private let item: AVPlayerItem
    private var timer: Timer?
    private let created = Date()
    private var firstFrame = false
    private var closed = false
    private let targetPID: pid_t
    private let finished: () -> Void

    init(url: URL, target: TargetWindow, pid: pid_t, volume: Double, finished: @escaping () -> Void) {
        self.finished = finished
        targetPID = pid
        item = AVPlayerItem(url: url)
        player = AVPlayer(playerItem: item)
        window = makeOverlayPanel(target.cocoaFrame)
        skipWin = makeOverlayPanel(NSRect(x: target.cocoaFrame.maxX - 96 - 18, y: target.cocoaFrame.maxY - 32 - 48, width: 96, height: 32))
        view = PlayerView(frame: NSRect(origin: .zero, size: target.cocoaFrame.size))
        view.autoresizingMask = [.width, .height]
        super.init()

        window.contentView = view
        window.ignoresMouseEvents = true
        // 关键：alphaValue 必须 > 0（0.01 肉眼完全透明），macOS WindowServer 才会解码并合成 AVPlayerLayer 首帧！
        window.alphaValue = 0.01
        view.playerLayer.player = player

        let skipBtn = SkipButtonView(frame: NSRect(x: 0, y: 0, width: 96, height: 32), title: "跳过动画 ›")
        skipBtn.onClick = { [weak self] in self?.close() }
        skipWin.contentView = skipBtn
        skipWin.ignoresMouseEvents = false
        skipWin.alphaValue = 0
        window.addChildWindow(skipWin, ordered: .above)

        NotificationCenter.default.addObserver(self, selector: #selector(close), name: .AVPlayerItemDidPlayToEndTime, object: item)
        NotificationCenter.default.addObserver(self, selector: #selector(close), name: .AVPlayerItemFailedToPlayToEndTime, object: item)

        window.level = .floating
        skipWin.level = .floating
        window.orderFrontRegardless()

        player.volume = Float(volume)
        player.isMuted = volume <= 0
        player.play()

        let tick = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.refresh() }
        timer = tick; RunLoop.main.add(tick, forMode: .common)
    }

    private func refresh() {
        guard let target = findTargetWindow(pid: targetPID), item.status != .failed else { close(); return }
        window.setFrame(target.cocoaFrame, display: false)
        skipWin.setFrameOrigin(NSPoint(x: target.cocoaFrame.maxX - 96 - 18, y: target.cocoaFrame.maxY - 32 - 48))

        if !firstFrame {
            guard view.playerLayer.isReadyForDisplay else {
                if Date().timeIntervalSince(created) > 5 { log("菜单重播等待首帧超时"); close() }
                return
            }
            firstFrame = true
            log("菜单单次重播首帧已出画面（\(Int(Date().timeIntervalSince(created) * 1000))ms）")
        }

        let level: NSWindow.Level = target.coveredByOtherApp ? .normal : .floating
        if window.level != level {
            window.level = level
            skipWin.level = level
        }
        if target.coveredByOtherApp {
            window.alphaValue = 0.01
            skipWin.alphaValue = 0
            window.order(.above, relativeTo: target.number)
        } else {
            window.alphaValue = 1.0
            skipWin.alphaValue = 1.0
            if !window.isVisible { window.orderFrontRegardless() }
        }
    }

    @objc func close() {
        guard !closed else { return }; closed = true
        timer?.invalidate(); NotificationCenter.default.removeObserver(self)
        player.pause(); view.playerLayer.player = nil
        window.removeChildWindow(skipWin)
        skipWin.orderOut(nil); window.orderOut(nil)
        finished()
    }
}

final class AssetMenuRow: NSView {
    weak var ownerMenu: NSMenu?
    let activate: () -> Void
    let remove: () -> Void
    init(title: String, selected: Bool, owner: NSMenu, activate: @escaping () -> Void, remove: @escaping () -> Void) {
        self.ownerMenu = owner; self.activate = activate; self.remove = remove
        super.init(frame: NSRect(x: 0, y: 0, width: 330, height: 30))
        let label = NSTextField(labelWithString: (selected ? "✓  " : "    ") + title)
        label.font = .menuFont(ofSize: 13)
        label.frame = NSRect(x: 12, y: 6, width: 304, height: 19)
        label.lineBreakMode = .byTruncatingMiddle
        addSubview(label); toolTip = title + " · 右键删除（移到废纸篓）"
        setAccessibilityRole(.button); setAccessibilityLabel(title)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event); return }
        ownerMenu?.cancelTracking(); activate()
    }
    override func rightMouseDown(with event: NSEvent) {
        let point = NSEvent.mouseLocation
        ownerMenu?.cancelTracking()
        DispatchQueue.main.async { [self] in
            let context = NSMenu()
            let item = NSMenuItem(title: "删除（移到废纸篓）", action: #selector(deleteClicked), keyEquivalent: "")
            item.target = self; context.addItem(item)
            context.popUp(positioning: nil, at: point, in: nil)
        }
    }
    @objc private func deleteClicked() { remove() }
}

func trashImportedVideo(_ key: String, in directory: URL) throws {
    guard key == URL(fileURLWithPath: key).lastPathComponent,
          !["antigravity", "baili", "wynneceles"].contains(key),
          ["mp4", "mov", "m4v"].contains(URL(fileURLWithPath: key).pathExtension.lowercased()) else {
        throw NSError(domain: "BailiMedia", code: 1, userInfo: [NSLocalizedDescriptionKey: "不能删除内置素材或无效路径"])
    }
    let url = directory.appendingPathComponent(key)
    let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
    guard values.isRegularFile == true, values.isSymbolicLink != true else {
        throw NSError(domain: "BailiMedia", code: 2, userInfo: [NSLocalizedDescriptionKey: "只能删除导入的视频文件"])
    }
    try FileManager.default.trashItem(at: url, resultingItemURL: nil)
}

// MARK: - AppDelegate

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var config = Config.load()
    var statusItem: NSStatusItem!
    var introItem: NSMenuItem!
    var loopItem: NSMenuItem!
    var takeoverItem: NSMenuItem!
    var stopItem: NSMenuItem!
    var introVolRow: SliderRow!
    var alphaRow: SliderRow!
    var show: Show?
    var waiting: Timer?
    var settings: SettingsWindow?
    var launchingFull = false

    var targetRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: targetBundleID).isEmpty }

    func syncIcon() {
        let v = true
        guard let si = statusItem, si.isVisible != v else { return }
        let d = UserDefaults.standard
        if v { d.set(d.object(forKey: Self.savedPosKey) ?? Self.defaultPos, forKey: Self.posKey) }
        si.isVisible = v
    }

    static let posKey = "NSStatusItem Preferred Position main"
    static let savedPosKey = "iconPosition"
    static let defaultPos = 294
    let previewOnly = CommandLine.arguments.contains("--preview") || CommandLine.arguments.contains("--replay")
    let loopOnlyPreview = CommandLine.arguments.contains("--loop-only")

    var catalogs = [String: NSMenu]()
    let displayPrefs = DisplayPreferences()
    let libraryDaemon = LibraryDaemon()
    var pendingSave: DispatchWorkItem?
    var handoffID = UUID().uuidString
    var fullLaunch = false
    var relaunchFullOnTerminate = false
    var autoTakeoverPendingActivate = false
    var autoTakeoverHistory: [Date] = []
    var skipAutoTakeoverUntil = Date.distantPast
    var takeoverWatchdog: DispatchWorkItem?
    var pendingFullUntil = Date.distantPast
    let builtinOrder = ["antigravity", "baili", "wynneceles"]
    let names = [
        "antigravity": "Antigravity · 原版（默认）",
        "baili": "白璃 · 原版",
        "wynneceles": "wynneceles · 淡紫龙娘"
    ]

    func folder(_ role: String) -> URL { Config.dir.appendingPathComponent("Media/" + role) }
    func selected(_ role: String) -> String { UserDefaults.standard.string(forKey: "preset." + role) ?? "antigravity" }

    func mediaURL(_ role: String) -> URL {
        let key = selected(role), resources = Bundle.main.resourceURL!
        if key == "baili" {
            return resources.appendingPathComponent(role == "intro" ? "runtime/startup.mp4" : "runtime/wallpaper.mp4")
        }
        if key == "wynneceles" {
            return resources.appendingPathComponent("wynneceles/" + role + ".mp4")
        }
        if key == URL(fileURLWithPath: key).lastPathComponent && key != "antigravity" {
            let file = folder(role).appendingPathComponent(key)
            if FileManager.default.fileExists(atPath: file.path) { return file }
        }
        return resources.appendingPathComponent("antigravity/" + role + ".mp4")
    }

    var introURL: URL { mediaURL("intro") }
    var loopURL: URL { mediaURL("loop") }

    func populate(_ role: String) {
        guard let menu = catalogs[role] else { return }; menu.removeAllItems()
        let local = ((try? FileManager.default.contentsOfDirectory(atPath: folder(role).path)) ?? [])
            .filter { ["mp4", "mov", "m4v"].contains(URL(fileURLWithPath: $0).pathExtension.lowercased()) }
        for key in builtinOrder + local.sorted() {
            let displayName = names[key] ?? (key.count > 37 ? String(key.dropFirst(37)) : key)
            let row = item(displayName, #selector(selectAsset(_:)), menu)
            row.representedObject = [role, key]; row.state = key == selected(role) ? .on : .off
            if names[key] == nil {
                row.view = AssetMenuRow(title: displayName, selected: key == selected(role), owner: menu,
                    activate: { [weak self, weak row] in if let row { self?.selectAsset(row) } },
                    remove: { [weak self] in self?.deleteImportedAsset(role: role, key: key) })
            }
        }
        menu.addItem(.separator())
        item(role == "intro" ? "添加开场视频（MOV / MP4 / M4V）…" : "添加本地背景视频…", #selector(addAsset(_:)), menu).representedObject = role
    }

    @objc func selectAsset(_ sender: NSMenuItem) {
        guard let args = sender.representedObject as? [String] else { return }
        let role = args[0], key = args[1]
        UserDefaults.standard.set(key, forKey: "preset." + role)
        populate(role)
        if role == "loop" {
            displayPrefs.preset = key; displayPrefs.revision += 1; displayPrefs.publish()
            if !displayPrefs.hasConnectedClient, show != nil { previewLoop() }
        }
    }

    func deleteImportedAsset(role: String, key: String) {
        guard ["intro", "loop"].contains(role) else { return }
        do {
            try trashImportedVideo(key, in: folder(role))
            if selected(role) == key {
                UserDefaults.standard.set("antigravity", forKey: "preset." + role)
                if role == "loop" {
                    displayPrefs.preset = "antigravity"; displayPrefs.revision += 1; displayPrefs.publish()
                }
            }
            populate(role)
            log("已将导入素材移到废纸篓：\(key)")
        } catch { NSAlert(error: error).runModal() }
    }

    @objc func addAsset(_ sender: NSMenuItem) {
        guard let role = sender.representedObject as? String else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.quickTimeMovie, .mpeg4Movie] + [UTType(filenameExtension: "m4v")].compactMap { $0 }
        panel.title = role == "intro" ? "选择开场视频" : "选择背景视频"
        panel.allowsMultipleSelection = true
        NSApp.activate(ignoringOtherApps: true); guard panel.runModal() == .OK else { return }
        do {
            try FileManager.default.createDirectory(at: folder(role), withIntermediateDirectories: true)
            for file in panel.urls {
                let asset = AVURLAsset(url: file)
                guard asset.isPlayable && !asset.tracks(withMediaType: .video).isEmpty else {
                    let alert = NSAlert(); alert.messageText = "无法播放：" + file.lastPathComponent; alert.runModal(); continue
                }
                let key = UUID().uuidString + "-" + file.lastPathComponent
                try FileManager.default.copyItem(at: file, to: folder(role).appendingPathComponent(key))
                UserDefaults.standard.set(key, forKey: "preset." + role)
                if role == "loop" {
                    displayPrefs.preset = key; displayPrefs.revision += 1; displayPrefs.publish()
                }
            }
        } catch { NSAlert(error: error).runModal() }
        populate(role)
    }

    @objc func promptRelaunchInFullMode() {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: targetBundleID).first else {
            openFull()
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "当前为原图标启动的纯净模式"
        alert.informativeText = "从原图标启动时不会开启本机接口，因此仅保留外置开场动画与动态壁纸，不加载窗口内的流光输入框、桌宠与反重力设置。\n\n是否现在退出并以「完整流光模式」重新打开？\n（提示：平时直接将「Antigravity · 白璃流光」固定到程序坞点击打开，即可每次默认带完整流光与桌宠。）"
        alert.addButton(withTitle: "以完整流光模式重开")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        relaunchFullOnTerminate = true
        _ = app.terminate()
    }

    @objc func openBackgroundLibrary() {
        if targetRunning && !displayPrefs.hasConnectedClient {
            promptRelaunchInFullMode()
            return
        }
        displayPrefs.libraryRequest = UUID().uuidString
        displayPrefs.publish()
        if targetRunning { openOfficial() } else { openFull() }
    }

    @objc func openGlowSettings() {
        if targetRunning && !displayPrefs.hasConnectedClient {
            promptRelaunchInFullMode()
            return
        }
        displayPrefs.glowRequest = UUID().uuidString
        displayPrefs.publish()
        if targetRunning { openOfficial() } else { openFull() }
    }

    @objc func relaunchOrOpenFullAction() {
        if !targetRunning {
            openFull()
        } else if displayPrefs.hasConnectedClient {
            openOfficial()
        } else if let app = NSRunningApplication.runningApplications(withBundleIdentifier: targetBundleID).first,
                  let existingPort = detectRemoteDebuggingPort(pid: app.processIdentifier) {
            attachToRunningProcess(port: existingPort)
            openOfficial()
        } else {
            promptRelaunchInFullMode()
        }
    }

    @objc func refreshInterfaceAction() {
        if targetRunning && !displayPrefs.hasConnectedClient {
            promptRelaunchInFullMode()
            return
        }
        refreshInterface()
    }

    func refreshInterface() {
        guard targetRunning, let port = displayPrefs.port else { return }
        let sessionFile = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Antigravity-Baili-Glow/session.json")
        guard FileManager.default.fileExists(atPath: sessionFile.path) else { return }
        libraryDaemon.whenReady { [weak self] in
            guard let self else { return }
            let task = Process()
            let node = ["/usr/local/bin/node", "/opt/homebrew/bin/node"].first { FileManager.default.isExecutableFile(atPath: $0) }
            guard let node else { return }
            task.executableURL = URL(fileURLWithPath: node)
            task.arguments = [Bundle.main.resourceURL!.appendingPathComponent("runtime/refresh-interface.mjs").path]
            var env = ProcessInfo.processInfo.environment
            env["BAILI_NATIVE_INTRO"] = "1"; env["BAILI_NATIVE_PRESET"] = self.selected("loop")
            env["BAILI_UI_PORT"] = String(port); env["BAILI_UI_KEY"] = self.displayPrefs.token
            env["BAILI_LIB_PORT"] = String(self.libraryDaemon.port)
            env["BAILI_UI_ALPHA"] = String(self.config.residualAlpha); task.environment = env
            do { try task.run() } catch { log("刷新界面失败：\(error.localizedDescription)") }
        }
    }

    @objc func openOfficial() {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: targetBundleID).first,
              let url = app.bundleURL else { return }
        app.unhide()
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.createsNewApplicationInstance = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
            if let error { log("重新打开窗口失败 \(error.localizedDescription)") }
        }
    }

    private func runLauncherSync(_ args: [String]) -> Int32 {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/zsh")
        task.arguments = [Bundle.main.resourceURL!.appendingPathComponent("legacy-launcher.zsh").path] + args
        do { try task.run(); task.waitUntilExit(); return task.terminationStatus }
        catch { return 1 }
    }

    private func attachToRunningProcess(port: Int) {
        libraryDaemon.whenReady { [weak self] in
            guard let self, let uiPort = self.displayPrefs.port else { return }
            let node = ["/usr/local/bin/node", "/opt/homebrew/bin/node"].first { FileManager.default.isExecutableFile(atPath: $0) }
            guard let node else { return }
            let script = Bundle.main.resourceURL!.appendingPathComponent("runtime/attach-running.mjs").path
            guard FileManager.default.fileExists(atPath: script) else { return }
            let task = Process()
            task.executableURL = URL(fileURLWithPath: node)
            task.arguments = [script, "--port", String(port)]
            var env = ProcessInfo.processInfo.environment
            self.handoffID = UUID().uuidString
            env["BAILI_HANDOFF_ID"] = self.handoffID
            env["BAILI_ATTACH_PORT"] = String(port)
            env["BAILI_NATIVE_INTRO"] = "1"
            env["BAILI_NATIVE_PRESET"] = self.selected("loop")
            env["BAILI_UI_PORT"] = String(uiPort)
            env["BAILI_LIB_PORT"] = String(self.libraryDaemon.port)
            env["BAILI_UI_KEY"] = self.displayPrefs.token
            env["BAILI_UI_ALPHA"] = String(self.config.residualAlpha)
            task.environment = env
            do {
                try task.run()
            } catch {
                log("挂载已有调试端口失败：\(error.localizedDescription)")
            }
        }
    }

    private func requestCleanExitForTakeover(app: NSRunningApplication, pid: pid_t) {
        takeoverWatchdog?.cancel()
        let watchdog = DispatchWorkItem { [weak self] in
            guard let self, self.relaunchFullOnTerminate else { return }
            log("自动接管等待原进程退出超时，取消本次重拉")
            self.relaunchFullOnTerminate = false
            self.autoTakeoverPendingActivate = false
        }
        takeoverWatchdog = watchdog
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.0, execute: watchdog)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
            if !app.isTerminated {
                _ = kill(pid, SIGTERM)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            if !app.isTerminated {
                _ = app.terminate()
                _ = kill(pid, SIGTERM)
            }
        }
    }

    private func launchPureOfficialFallback() {
        let candidates = [
            ProcessInfo.processInfo.environment["BAILI_ANTIGRAVITY_APP"],
            "/Applications/Antigravity.app",
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Antigravity.app").path
        ].compactMap { $0 }
        guard let path = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }) else { return }
        skipAutoTakeoverUntil = Date().addingTimeInterval(15)
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = true
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: cfg, completionHandler: nil)
    }

    private func spawnFullProcess() {
        pendingFullUntil = Date().addingTimeInterval(35)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let waitDeadline = Date().addingTimeInterval(5.0)
            while Date() < waitDeadline && hasLingeringAntigravityMainProcess() {
                Thread.sleep(forTimeInterval: 0.08)
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.libraryDaemon.whenReady { [weak self] in
                    guard let self else { return }
                    let p = Process()
                    p.executableURL = URL(fileURLWithPath: "/bin/zsh")
                    p.arguments = [Bundle.main.resourceURL!.appendingPathComponent("legacy-launcher.zsh").path]
                    var env = ProcessInfo.processInfo.environment
                    self.handoffID = UUID().uuidString
                    env["BAILI_HANDOFF_ID"] = self.handoffID
                    env["BAILI_NATIVE_INTRO"] = "1"
                    env["BAILI_NATIVE_PRESET"] = self.selected("loop")
                    env["BAILI_UI_PORT"] = self.displayPrefs.port.map(String.init) ?? ""
                    env["BAILI_LIB_PORT"] = String(self.libraryDaemon.port)
                    env["BAILI_UI_KEY"] = self.displayPrefs.token
                    env["BAILI_UI_ALPHA"] = String(self.config.residualAlpha)
                    p.environment = env
                    self.pendingFullUntil = Date().addingTimeInterval(35)
                    self.launchingFull = false
                    do { try p.run() } catch {
                        self.pendingFullUntil = .distantPast
                        self.autoTakeoverPendingActivate = false
                        NSAlert(error: error).runModal()
                    }
                }
            }
        }
    }

    @objc func openFull() {
        if targetRunning { openOfficial(); return }
        guard pendingFullUntil <= Date(), !launchingFull else { return }
        launchingFull = true
        // 在后台线程执行校验，绝不阻塞 AppKit 主线程导致卡顿
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let status = self.runLauncherSync(["--check-consent"])
            DispatchQueue.main.async {
                if status == 0 {
                    self.spawnFullProcess()
                } else if status == 2 {
                    NSApp.activate(ignoringOtherApps: true)
                    let alert = NSAlert()
                    alert.messageText = "启用完整反重力流光并记住选择？"
                    alert.informativeText = "完整模式使用本机回环调试端口（127.0.0.1）加载反重力设置、素材库、音乐播放器、毛玻璃控制与输入框棱镜桌宠，不修改 Antigravity.app 的任何文件。完全退出 Antigravity 后端口自动关闭。"
                    alert.addButton(withTitle: "启用"); alert.addButton(withTitle: "取消")
                    guard alert.runModal() == .alertFirstButtonReturn else {
                        self.launchingFull = false
                        if self.autoTakeoverPendingActivate {
                            self.autoTakeoverPendingActivate = false
                            self.launchPureOfficialFallback()
                        }
                        return
                    }
                    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                        guard let self else { return }
                        let ok = self.runLauncherSync(["--remember-risk", "--accept-local-debug-risk"]) == 0
                        DispatchQueue.main.async {
                            if ok { self.spawnFullProcess() }
                            else { self.launchingFull = false }
                        }
                    }
                } else {
                    self.launchingFull = false
                }
            }
        }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        if previewOnly || loopOnlyPreview {
            guard startOnCurrentWindow(withIntro: !loopOnlyPreview, exitWhenDone: true) else {
                log("没找到正在运行的 Antigravity 窗口"); exit(1)
            }
            return
        }

        try? FileManager.default.createDirectory(at: Config.dir, withIntermediateDirectories: true)
        let lockFD = open(Config.dir.appendingPathComponent(".lock").path, O_CREAT | O_RDWR, 0o644)
        guard lockFD >= 0 else { NSApp.terminate(nil); return }
        if flock(lockFD, LOCK_EX | LOCK_NB) != 0 {
            if !CommandLine.arguments.contains("--resident") {
                let note: Notification.Name
                if CommandLine.arguments.contains("--settings") { note = showSettingsNote }
                else if CommandLine.arguments.contains("--replay") { note = legacyReplayNote }
                else { note = reopenNote }
                DistributedNotificationCenter.default().postNotificationName(note, object: nil, userInfo: nil, deliverImmediately: true)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { exit(0) }
            return
        }

        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: reopenNote, object: nil, queue: .main) { [weak self] _ in self?.relaunchOrOpenFullAction() }
        dnc.addObserver(forName: showSettingsNote, object: nil, queue: .main) { [weak self] _ in self?.openSettings() }
        dnc.addObserver(forName: refreshInterfaceNote, object: nil, queue: .main) { [weak self] _ in self?.refreshInterface() }
        dnc.addObserver(forName: legacyReplayNote, object: nil, queue: .main) { [weak self] _ in self?.previewIntro() }
        dnc.addObserver(forName: legacyOpenGlowNote, object: nil, queue: .main) { [weak self] _ in self?.openGlowSettings() }

        displayPrefs.alpha = config.residualAlpha
        displayPrefs.preset = selected("loop")
        displayPrefs.onReplayRequested = { [weak self] in self?.previewIntro() }
        displayPrefs.onAllClientsDisconnected = { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                guard let self, self.targetRunning, !self.displayPrefs.hasConnectedClient else { return }
                self.refreshInterface()
            }
        }
        displayPrefs.start()
        libraryDaemon.start(token: displayPrefs.token)
        setupMenu()

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appLaunched(_:)),
            name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appTerminated(_:)),
            name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        syncIcon()

        if !CommandLine.arguments.contains("--resident") && !CommandLine.arguments.contains("--settings") {
            if targetRunning {
                relaunchOrOpenFullAction()
                if config.loopBackground && show == nil && !displayPrefs.hasConnectedClient {
                    _ = startOnCurrentWindow(withIntro: false, exitWhenDone: false)
                }
            } else {
                openFull()
            }
        } else if targetRunning && !displayPrefs.hasConnectedClient,
                  let runningApp = NSRunningApplication.runningApplications(withBundleIdentifier: targetBundleID).first,
                  let existingPort = detectRemoteDebuggingPort(pid: runningApp.processIdentifier) {
            log("常驻启动发现运行中的 Antigravity 已开启调试端口 port=\(existingPort)，自动恢复流光连接")
            attachToRunningProcess(port: existingPort)
        }
        log("常驻启动，开屏=\(config.playIntro) 循环背景=\(config.loopBackground)")
        if CommandLine.arguments.contains("--settings") { openSettings() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        libraryDaemon.stop()
    }

    func setupMenu() {
        let d = UserDefaults.standard
        if CommandLine.arguments.contains("--reset-icon") { d.removeObject(forKey: Self.savedPosKey) }
        if d.object(forKey: Self.savedPosKey) == nil { d.set(d.object(forKey: Self.posKey) ?? Self.defaultPos, forKey: Self.savedPosKey) }
        d.set(d.object(forKey: Self.savedPosKey)!, forKey: Self.posKey)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.autosaveName = "main"
        statusItem.behavior = []
        statusItem.isVisible = true
        statusItem.button?.image = NSImage(systemSymbolName: "sparkles.tv", accessibilityDescription: "反重力设置")
            ?? NSImage(systemSymbolName: "sparkles", accessibilityDescription: "反重力设置")
        let m = NSMenu(); m.delegate = self; m.autoenablesItems = false

        for (role, title) in [("intro", "下次开场动画"), ("loop", "默认循环背景")] {
            let entry = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let submenu = NSMenu(title: title); entry.submenu = submenu; m.addItem(entry)
            catalogs[role] = submenu; populate(role)
        }
        m.addItem(.separator())
        item("以完整流光模式启动 / 重开…", #selector(relaunchOrOpenFullAction), m)
        item("素材库 · 循环背景与音乐…", #selector(openBackgroundLibrary), m)
        item("流光与桌宠设置…", #selector(openGlowSettings), m)
        item("刷新流光界面", #selector(refreshInterfaceAction), m)
        m.addItem(.separator())

        let h1 = NSMenuItem(title: "打开 Antigravity 时", action: nil, keyEquivalent: ""); h1.isEnabled = false
        m.addItem(h1)
        introItem = item("播放开屏动画", #selector(toggleIntro), m)
        loopItem = item("保留循环背景", #selector(toggleLoop), m)
        takeoverItem = item("点原图标时自动接管完整流光", #selector(toggleAutoTakeover), m)
        m.addItem(.separator())

        alphaRow = SliderRow(title: "背景不透明度", value: config.residualAlpha, max: 1)
        alphaRow.onChange = { [weak self] v in self?.update { $0.residualAlpha = v } }
        addView(alphaRow, m)

        introVolRow = SliderRow(title: "开屏音量", value: config.introVolume, max: 1)
        introVolRow.onChange = { [weak self] v in self?.update { $0.introVolume = v } }
        addView(introVolRow, m)
        m.addItem(.separator())

        let h2 = NSMenuItem(title: "现在，在 Antigravity 窗口上", action: nil, keyEquivalent: ""); h2.isEnabled = false
        m.addItem(h2)
        item("播放一次开屏动画", #selector(previewIntro), m)
        item("开启外置循环背景", #selector(previewLoop), m)
        stopItem = item("关掉外置动画 / 背景", #selector(stopShow), m)
        m.addItem(.separator())
        item("反重力设置窗口…", #selector(openSettings), m)
        item("退出反重力流光监听", #selector(quitHelper), m)

        statusItem.menu = m
        refreshMenu()
    }

    @discardableResult
    func item(_ title: String, _ sel: Selector, _ m: NSMenu) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: sel, keyEquivalent: ""); i.target = self; m.addItem(i); return i
    }
    func addView(_ v: NSView, _ m: NSMenu) { let i = NSMenuItem(); i.isEnabled = true; i.view = v; m.addItem(i) }

    func menuWillOpen(_ menu: NSMenu) { refreshMenu() }

    func refreshMenu() {
        settings?.refresh()
        introItem.state = config.playIntro ? .on : .off
        loopItem.state = config.loopBackground ? .on : .off
        takeoverItem.state = config.autoTakeover ? .on : .off
        stopItem.isEnabled = show != nil || menuReplay != nil
        alphaRow.slider.doubleValue = config.residualAlpha; alphaRow.refreshLabel()
        introVolRow.slider.doubleValue = config.introVolume; introVolRow.refreshLabel()
    }

    func update(_ change: (inout Config) -> Void) {
        change(&config)
        show?.apply(config)
        displayPrefs.alpha = config.residualAlpha; displayPrefs.publish()
        pendingSave?.cancel()
        let save = DispatchWorkItem { [weak self] in self?.config.save(); self?.pendingSave = nil }
        pendingSave = save; DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: save)
    }

    @objc func toggleIntro() { update { $0.playIntro.toggle() }; refreshMenu() }
    @objc func toggleLoop() {
        update { $0.loopBackground.toggle() }
        if !config.loopBackground, show?.phase == .revealed { show?.finish(fast: true) }
        refreshMenu()
    }
    @objc func toggleAutoTakeover() { update { $0.autoTakeover.toggle() }; refreshMenu() }

    var menuReplay: IntroReplay?
    @objc func previewIntro() {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: targetBundleID).first else {
            openFull()
            return
        }
        if app.isHidden { app.unhide() }
        app.activate(options: [])
        let pid = app.processIdentifier
        if let target = findTargetWindow(pid: pid) {
            menuReplay?.close()
            menuReplay = IntroReplay(url: introURL, target: target, pid: pid, volume: config.introVolume) { [weak self] in
                self?.menuReplay = nil
                self?.refreshMenu()
            }
            refreshMenu()
        } else {
            openOfficial()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self, let target = findTargetWindow(pid: pid) else { return }
                self.menuReplay?.close()
                self.menuReplay = IntroReplay(url: self.introURL, target: target, pid: pid, volume: self.config.introVolume) { [weak self] in
                    self?.menuReplay = nil
                    self?.refreshMenu()
                }
                self.refreshMenu()
            }
        }
    }

    @objc func previewLoop() { show?.teardown(); _ = startOnCurrentWindow(withIntro: false, exitWhenDone: false) }
    @objc func stopShow() { menuReplay?.close(); show?.finish(fast: true) }
    @objc func quitHelper() { NSApp.terminate(nil) }

    @objc func openSettings() {
        config = Config.load()
        if settings == nil { settings = SettingsWindow(app: self) }
        settings!.refresh()
        settings!.window?.center()
        NSApp.activate(ignoringOtherApps: true)
        settings!.showWindow(nil)
        settings!.window?.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        relaunchOrOpenFullAction(); return true
    }

    @discardableResult
    func startOnCurrentWindow(withIntro: Bool, exitWhenDone: Bool) -> Bool {
        guard show == nil,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: targetBundleID).first,
              let t = findTargetWindow(pid: app.processIdentifier) else { return false }
        start(pid: app.processIdentifier, target: t, withIntro: withIntro, exitWhenDone: exitWhenDone)
        return true
    }

    @objc func appLaunched(_ n: Notification) {
        guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.bundleIdentifier == targetBundleID else { return }
        let pid = app.processIdentifier
        var isFull = pendingFullUntil > Date()
        pendingFullUntil = .distantPast
        syncIcon()
        config = Config.load()

        if !isFull {
            if let existingPort = detectRemoteDebuggingPort(pid: pid) {
                log("检测到 Antigravity pid=\(pid) 已带调试端口 port=\(existingPort)，免重启直接挂载完整流光")
                isFull = true
                attachToRunningProcess(port: existingPort)
            } else if config.autoTakeover && Date() >= skipAutoTakeoverUntil && !isShipItUpdaterRunning() {
                let now = Date()
                autoTakeoverHistory.removeAll { now.timeIntervalSince($0) > 60 }
                if autoTakeoverHistory.count < 2 {
                    autoTakeoverHistory.append(now)
                    log("检测到从原图标启动 pid=\(pid)（无调试接口），启动自动接管切换至完整流光模式")
                    waiting?.invalidate()
                    show?.teardown()
                    relaunchFullOnTerminate = true
                    autoTakeoverPendingActivate = true
                    requestCleanExitForTakeover(app: app, pid: pid)
                    return
                } else {
                    log("60 秒内自动接管已触发 2 次，本次降级为外置壁纸模式避免循环重启")
                }
            }
        }

        fullLaunch = isFull
        log("检测到 Antigravity 启动 pid=\(pid)，完整流光=\(fullLaunch) 开屏=\(config.playIntro) 循环背景=\(config.loopBackground) 自动接管=\(config.autoTakeover)")
        guard config.playIntro || config.loopBackground || fullLaunch else { return }
        show?.teardown()
        let withIntro = config.playIntro

        let deadline = Date().addingTimeInterval(35)
        waiting?.invalidate()
        waiting = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            if let t = findTargetWindow(pid: pid) {
                timer.invalidate()
                if self.autoTakeoverPendingActivate {
                    self.autoTakeoverPendingActivate = false
                    app.activate(options: [.activateIgnoringOtherApps])
                }
                self.start(pid: pid, target: t, withIntro: withIntro, exitWhenDone: false)
            } else if Date() > deadline || app.isTerminated {
                timer.invalidate(); log("等不到 Antigravity 主窗口，放弃这次")
            }
        }
    }

    @objc func appTerminated(_ n: Notification) {
        guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.bundleIdentifier == targetBundleID else { return }
        let delay: TimeInterval = relaunchFullOnTerminate ? 0.15 : 0.35
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, !self.targetRunning else { return }
            self.takeoverWatchdog?.cancel()
            self.takeoverWatchdog = nil
            let shouldRelaunch = self.relaunchFullOnTerminate
            self.relaunchFullOnTerminate = false
            self.displayPrefs.libraryRequest = ""
            self.displayPrefs.glowRequest = ""
            self.pendingFullUntil = .distantPast
            self.waiting?.invalidate()
            self.menuReplay?.close()
            self.show?.teardown()
            self.syncIcon()
            if shouldRelaunch {
                self.openFull()
            }
        }
    }

    func start(pid: pid_t, target: TargetWindow, withIntro: Bool, exitWhenDone: Bool) {
        var s: Show!
        var visual = config
        let introSelection = selected("intro")
        if introSelection == "wynneceles" || introSelection.lowercased().hasSuffix("白璃_intro.mov") {
            visual.showSubtitles = true
            visual.subtitles = Config.wynneSubtitles
            visual.fadeStartSeconds = 11.4
        } else if introSelection == "antigravity" {
            visual.fadeStartSeconds = config.fadeStartSeconds
        } else {
            visual.showSubtitles = false
            visual.fadeStartSeconds = introURL.durationForIntro
        }
        if fullLaunch { visual.loopBackground = true }

        s = Show(pid: pid, target: target, config: visual, withIntro: withIntro,
                 introURL: introURL, loopURL: loopURL) { [weak self] in
            if self?.show === s { self?.show = nil }
            self?.refreshMenu(); self?.syncIcon()
            if exitWhenDone { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { exit(0) } }
        }
        show = s
        if fullLaunch && !exitWhenDone {
            let expected = handoffID
            let marker = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/Antigravity-Baili-Glow/presented-run.txt")
            let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self, weak s] t in
                guard let self, let s, self.show === s, self.handoffID == expected else { t.invalidate(); return }
                let ready = (try? String(contentsOf: marker, encoding: .utf8)) == expected || self.displayPrefs.hasConnectedClient
                guard s.phase == .revealed, ready else { return }
                t.invalidate(); log("Antigravity 背景画面和流光层已就绪，完成无缝交接"); s.finish(fast: true)
            }
            RunLoop.main.add(timer, forMode: .common)
        }
    }
}

extension URL {
    var durationForIntro: Double { let t = AVURLAsset(url: self).duration.seconds; return t.isFinite ? max(0, t - 0.2) : 16 }
}

if CommandLine.arguments.contains("--check-media") {
    let root = Bundle.main.resourceURL!
    for intro in ["antigravity/intro.mp4", "runtime/startup.mp4", "wynneceles/intro.mp4"] {
        for loop in ["antigravity/loop.mp4", "runtime/wallpaper.mp4", "wynneceles/loop.mp4"] {
            let t = buildTimeline(intro: root.appendingPathComponent(intro), loop: root.appendingPathComponent(loop), repeats: 2)
            guard t.loopStart.seconds > 0, t.asset.duration.seconds > t.loopStart.seconds, !t.asset.tracks(withMediaType: .video).isEmpty else { exit(2) }
            print(intro, loop, String(format: "%.3f", t.loopStart.seconds), String(format: "%.3f", t.asset.duration.seconds))
        }
    }
    exit(0)
}
if CommandLine.arguments.contains("--refresh-interface") {
    DistributedNotificationCenter.default().postNotificationName(refreshInterfaceNote, object: nil, userInfo: nil, deliverImmediately: true)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
