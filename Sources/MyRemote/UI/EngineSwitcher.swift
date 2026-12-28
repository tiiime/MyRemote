import SwiftUI

struct EngineSwitcher: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        HStack(spacing: 6) {
            ForEach(DictationEngine.allCases, id: \.rawValue) { engine in
                let chosen = model.config.dictationEngine == engine
                let tint = engine == .weType ? Duo.treeFrog : Duo.whale
                Button { model.services.chooseEngine(engine) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: engine == .weType ? "bubble.left.and.bubble.right.fill" : "waveform")
                        Text(engine.title)
                        if chosen { Image(systemName: "checkmark").font(.duo(10, .heavy)) }
                    }
                    .font(.duo(12, .bold))
                    .foregroundStyle(chosen ? tint : Duo.wolf)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .background(chosen ? (engine == .weType ? Duo.seaSponge : Duo.iguana) : Duo.white,
                                in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(chosen ? tint : Duo.swan, lineWidth: 1.5))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(engine.title)
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .help(engine == .weType ? localized("切到文字输入，使用微信输入法和 BlackHole 2ch") : localized("切到文字输入，使用本地离线模型"))
            }
        }
        .disabled(model.snapshot.capturing || model.snapshot.transcribing)
    }
}
