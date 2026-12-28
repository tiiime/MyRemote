import Foundation

/// 语音会话缓冲：ATVV 流开始 → 清空；音频帧 → 追加；流结束 → 交出整段 PCM。
/// 主线程管理会话，样本读取受锁保护。
final class VoiceCapture {

    private let lock = NSLock()
    private var samples: [Int16] = []
    private var active = false
    private let maxSamples = 16000 * 90   // 90 秒兜底，防异常流无限增长

    func start() {
        lock.lock()
        samples.removeAll(keepingCapacity: true)
        active = true
        lock.unlock()
    }

    /// 录音期间的只读快照，用于实时预览识别。
    func sampleSnapshot() -> [Int16] {
        lock.lock()
        defer { lock.unlock() }
        return active ? samples : []
    }

    func append(_ newSamples: [Int16]) {
        guard !newSamples.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        guard active, samples.count < maxSamples else { return }
        samples.append(contentsOf: newSamples)
    }

    func cancel() {
        lock.lock()
        active = false
        samples.removeAll(keepingCapacity: true)
        lock.unlock()
    }
}
