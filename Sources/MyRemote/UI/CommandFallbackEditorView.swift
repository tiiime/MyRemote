import SwiftUI
import AppKit

/// 编辑指令模式的兜底方式：所有规则都没命中时，关闭 / 粘贴文字 / 发送到 DSH。
struct CommandFallbackEditorView: View {

    private let onSave: (CommandFallback) -> Void
    private let onCancel: () -> Void

    @State private var kind: CommandFallback.Kind
    @State private var sessionId: String
    @State private var sessionTitle: String
    @State private var message: String
    @State private var sessions: [DSHSessionInfo]

    init(fallback: CommandFallback,
         onSave: @escaping (CommandFallback) -> Void,
         onCancel: @escaping () -> Void) {
        self.onSave = onSave
        self.onCancel = onCancel
        _kind = State(initialValue: fallback.kind)
        _sessionId = State(initialValue: fallback.sessionId)
        _sessionTitle = State(initialValue: fallback.sessionTitle)
        _message = State(initialValue: fallback.message)
        _sessions = State(initialValue: DSHSessionStore.sessions())
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Duo.swan)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    choiceCard
                    detailCard
                }
                .padding(20)
            }
            .scrollIndicators(.never)
            Divider().overlay(Duo.swan)
            footer
        }
        .frame(width: 620, height: 660)
        .background(Duo.polar)
    }

    // MARK: - 头部 / 底部

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Duo.iguana)
                    .frame(width: 40, height: 40)
                Image(systemName: "arrow.uturn.down.circle.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Duo.macaw)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("兜底模式")
                    .font(.duo(20, .heavy))
                    .foregroundStyle(Duo.eel)
                Text("所有指令都没命中时，再按这里的方式处理")
                    .font(.duo(11, .medium))
                    .foregroundStyle(Duo.wolf)
            }
            Spacer()
            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Duo.wolf)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Duo.polar))
                    .overlay(Circle().strokeBorder(Duo.swan, lineWidth: 1.5))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(Duo.white)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if kind == .sendToDSH && !hasDSHTarget {
                Text("发送到 DSH 需要选择或填写一个会话")
                    .font(.duo(10, .medium))
                    .foregroundStyle(Duo.fireAnt)
            }
            Spacer()
            Button("取消", action: onCancel)
                .buttonStyle(DuoSecondaryButtonStyle())
            Button("保存兜底", action: save)
                .buttonStyle(DuoPrimaryButtonStyle())
                .disabled(kind == .sendToDSH && !hasDSHTarget)
                .opacity(kind == .sendToDSH && !hasDSHTarget ? 0.45 : 1)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(Duo.white)
    }

    // MARK: - 方式

    private var choiceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            DuoCardHeader(title: "方式", icon: "bolt.slash.fill", tint: Duo.treeFrog)

            HStack(spacing: 8) {
                ForEach(CommandFallback.Kind.allCases) { option in
                    let style = accent(for: option)
                    Button {
                        kind = option
                        if option == .sendToDSH && sessions.isEmpty {
                            sessions = DSHSessionStore.sessions()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: option.icon)
                                .font(.system(size: 12, weight: .bold))
                            Text(option.label)
                                .font(.duo(12, .heavy))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 38)
                        .foregroundStyle(kind == option ? style.tint : Duo.wolf)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(kind == option ? style.background : Duo.polar)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(kind == option ? style.tint.opacity(0.55) : Duo.swan,
                                              lineWidth: 2)
                        )
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
        }
        .duoCard(padding: 18)
    }

    private func accent(for kind: CommandFallback.Kind) -> (tint: Color, background: Color) {
        switch kind {
        case .off: return (Duo.wolf, Duo.polar)
        case .pasteText: return (Duo.whale, Duo.iguana)
        case .sendToDSH: return (Duo.lily, Duo.beetleLight)
        }
    }

    // MARK: - 说明 / 参数

    @ViewBuilder
    private var detailCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch kind {
            case .off:
                DuoCardHeader(title: "关闭", icon: "slash.circle", tint: Duo.wolf)
                Text("语音没有命中任何指令时，只提示可用的指令，不粘贴、不发送。")
                    .font(.duo(11, .medium))
                    .foregroundStyle(Duo.wolf)
                    .fixedSize(horizontal: false, vertical: true)

            case .pasteText:
                DuoCardHeader(title: "粘贴文字", icon: "doc.on.clipboard", tint: Duo.whale)
                Text("语音没有命中任何指令时，把识别文本投递到当前前台输入框，等同文字输入模式。")
                    .font(.duo(11, .medium))
                    .foregroundStyle(Duo.wolf)
                    .fixedSize(horizontal: false, vertical: true)
                Text("沿用「语音 → 投递方式 → 自动粘贴」开关；关闭自动粘贴时会复制到剪贴板。")
                    .font(.duo(10, .medium))
                    .foregroundStyle(Duo.hare)
                    .fixedSize(horizontal: false, vertical: true)

            case .sendToDSH:
                DuoCardHeader(title: "发送到 DSH", icon: "sparkles", tint: Duo.lily)
                Text("语音没有命中任何指令时，把识别文本投递给指定会话，由会话里的 Agent 处理。")
                    .font(.duo(11, .medium))
                    .foregroundStyle(Duo.wolf)
                    .fixedSize(horizontal: false, vertical: true)

                fieldLabel("会话")
                HStack(spacing: 8) {
                    Picker("", selection: Binding(
                        get: { sessionId },
                        set: { newValue in
                            sessionId = newValue
                            if let session = sessions.first(where: { $0.id == newValue }) {
                                sessionTitle = session.title
                            }
                        }
                    )) {
                        Text(sessionTitle.isEmpty ? localized("按标题解析…")
                                                  : localized("按标题：%@", sessionTitle)).tag("")
                        ForEach(sessions) { session in
                            Text(session.label).tag(session.id)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button("刷新") { sessions = DSHSessionStore.sessions() }
                        .buttonStyle(DuoSecondaryButtonStyle(height: 40))
                }
                if sessionId.isEmpty {
                    fieldLabel("会话标题")
                    DuoTextField(placeholder: "例如 大肥鱼；同名优先 MyRemote 工作区", text: $sessionTitle)
                }
                fieldLabel("消息模板")
                DuoTextField(placeholder: "默认发送识别文本；可用 {{text}} 引用", text: $message)
                Text("留空也会直接发送识别文本；例如填「请处理：{{text}}」会加上前缀。")
                    .font(.duo(10, .medium))
                    .foregroundStyle(Duo.hare)
            }
        }
        .duoCard(padding: 18)
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(.duo(11, .bold))
            .foregroundStyle(Duo.wolf)
    }

    private var hasDSHTarget: Bool {
        !sessionId.isEmpty
            || !sessionTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func save() {
        onSave(CommandFallback(
            kind: kind,
            sessionId: sessionId,
            sessionTitle: sessionTitle.trimmingCharacters(in: .whitespacesAndNewlines),
            message: message
        ))
    }
}
