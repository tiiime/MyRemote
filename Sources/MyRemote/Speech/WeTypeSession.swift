import AppKit
import Carbon

enum DictationEngine: String, Codable, CaseIterable {
    case senseVoice, weType
    var title: String { self == .weType ? localized("微信语音") : "SenseVoice" }
    func usesWeType(in mode: VoiceMode) -> Bool { self == .weType && mode == .input }
}

/// One physical push-to-talk session. All state transitions run on the main queue.
/// WeType inserts text itself. No clipboard readback or local ASR on this path.
final class WeTypeSession {
    private static let inputID = "com.tencent.inputmethod.wetype.pinyin"
    // Shared across consecutive utterances. Never switch input sources between
    // Fn-up and the asynchronous IMK commit in the foreground editor.
    private static var priorSource: TISInputSource?
    private var target: pid_t?
    private let bridge: BlackHoleBridge
    private var pending = [Int16]()
    private var keyUp: CGEvent?
    private var streaming = false
    private var ended = false
    private var done = false
    private var started = false
    private var callback: ((String?) -> Void)?
    private var lastAudio = ProcessInfo.processInfo.systemUptime

    init(device: String) { bridge = BlackHoleBridge(deviceNamePrefix: device) }

    private static func identifier(_ source: TISInputSource) -> String {
        guard let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return "" }
        return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
    }

    static func leaveDictation() {
        defer { priorSource = nil }
        guard let priorSource,
              identifier(TISCopyCurrentKeyboardInputSource().takeRetainedValue()) == inputID,
              !IsSecureEventInputEnabled() else { return }
        _ = TISSelectInputSource(priorSource)
    }

    private var selected: Bool {
        Self.identifier(TISCopyCurrentKeyboardInputSource().takeRetainedValue()) == Self.inputID
    }

    private var focused: Bool {
        target != nil && NSWorkspace.shared.frontmostApplication?.processIdentifier == target
    }

    private func after(_ delay: Double, _ action: @escaping (WeTypeSession) -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, !self.done else { return }
            action(self)
        }
    }

    func begin(completion: @escaping (String?) -> Void) {
        guard !started, !done else { return }
        started = true
        callback = completion
        guard AXIsProcessTrusted(), CGPreflightPostEventAccess() else {
            return finish(localized("请为 MyRemote 开启辅助功能权限"))
        }
        guard bridge.isDeviceAvailable else { return finish(localized("BlackHole 2ch 不在线")) }
        guard let sources = TISCreateInputSourceList(nil, false)?.takeRetainedValue() as? [TISInputSource],
              let source = sources.first(where: { Self.identifier($0) == Self.inputID }) else {
            return finish(localized("请先在系统输入法中启用微信输入法"))
        }
        target = NSWorkspace.shared.frontmostApplication?.processIdentifier
        guard focused, !IsSecureEventInputEnabled() else { return finish(localized("请先选中普通文本输入框")) }
        let switching = !selected
        if switching {
            let previous = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
            guard TISSelectInputSource(source) == noErr else { return finish(localized("无法切换到微信输入法")) }
            Self.priorSource = previous
            Log.info("微信语音：切换输入法，连续输入期间保持选中")
        }
        // Bind the virtual device before requesting input so concurrent capture
        // startup does not race output selection. Keep all samples until Fn is held.
        bridge.streamStarted(sampleRate: 16000)
        after(switching ? 0.50 : 0.08) { $0.press(retries: 10) }
        after(90) { $0.finish(localized("微信语音已达到 90 秒上限")) }
    }

    private func press(retries: Int) {
        guard focused, !IsSecureEventInputEnabled() else { return finish(localized("输入窗口已切换")) }
        guard selected else {
            guard retries > 0 else { return finish(localized("微信输入法未就绪")) }
            return after(0.05) { $0.press(retries: retries - 1) }
        }
        guard bridge.isRunningNow else { return finish(localized("BlackHole 启动失败，请稍后再试")) }
        guard let down = Self.fn(true), let up = Self.fn(false) else {
            return finish(localized("无法生成 Fn 按键"))
        }
        Log.info("微信语音已就绪，开始转发遥控器音频")
        keyUp = up
        down.post(tap: .cghidEventTap)
        // Buffer from the first BLE frame while WeType recognises the Fn hold.
        after(0.52) { s in
            guard s.focused, s.selected, s.bridge.isRunningNow else {
                return s.finish(localized("微信输入法或 BlackHole 未就绪"))
            }
            s.streaming = true
            s.bridge.write(s.pending)
            s.pending.removeAll()
            if s.ended { s.drain() }
        }
        monitor()
    }

    private func monitor() {
        guard keyUp != nil else { return }
        guard focused, selected, !IsSecureEventInputEnabled() else {
            return finish(localized("微信语音已停止，输入环境发生变化"))
        }
        if !ended, ProcessInfo.processInfo.systemUptime - lastAudio > 3 {
            return finish(localized("遥控器音频中断"))
        }
        after(0.25) { $0.monitor() }
    }

    static func fn(_ down: Bool) -> CGEvent? {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_Function), keyDown: down)
        event?.type = .flagsChanged
        event?.flags = down ? .maskSecondaryFn : []
        return event
    }

    func append(_ samples: [Int16]) {
        guard !done, !ended, !samples.isEmpty else { return }
        lastAudio = ProcessInfo.processInfo.systemUptime
        if streaming { bridge.write(samples) }
        else if pending.count + samples.count <= 48000 { pending.append(contentsOf: samples) }
        else { finish(localized("微信语音启动超时")) }
    }

    func end() {
        guard !done, !ended else { return }
        ended = true
        if !streaming && pending.isEmpty { return finish(nil) }
        if streaming { drain() }
    }

    private func drain() {
        after(3) { s in if s.keyUp != nil { s.finish(localized("音频输出超时")) } }
        waitForTail()
    }

    private func waitForTail() {
        if bridge.hasBufferedAudio { return after(0.025) { $0.waitForTail() } }
        after(0.20) { s in
            s.finish(nil)
        }
    }

    func cancel() { finish(nil) }

    private func release() {
        if let up = keyUp {
            up.post(tap: .cghidEventTap)
            Log.info("微信语音 Fn 已释放")
        }
        keyUp = nil
        bridge.stopNow()
    }

    private func finish(_ error: String?) {
        guard !done else { return }
        done = true
        release()
        pending.removeAll()
        let completion = callback
        callback = nil
        completion?(error)
    }
}
