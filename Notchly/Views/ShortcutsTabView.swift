import SwiftUI

/// 설정에서 고정한 macOS 단축어를 버튼으로 실행한다.
struct ShortcutsTabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let pinned = model.settings.pinnedShortcuts
        if pinned.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "square.stack.3d.up.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(.white.opacity(0.4))
                Text("고정한 단축어가 없어요")
                    .font(.system(size: 12, weight: .semibold))
                Button("설정에서 단축어 고르기") {
                    model.close()
                    SettingsWindowController.shared.show(pane: .shortcuts)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.blue)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(pinned, id: \.self) { name in
                        ShortcutButton(name: name, state: model.shortcuts.states[name]) {
                            model.haptic()
                            model.shortcuts.run(name)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
    }
}

private struct ShortcutButton: View {
    let name: String
    let state: ShortcutsStore.RunState?
    let action: () -> Void
    @State private var hovering = false

    private static let colors: [Color] = [.blue, .purple, .pink, .orange, .green, .teal, .indigo, .red]

    private var tint: Color {
        let hash = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return Self.colors[hash % Self.colors.count]
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(tint.gradient)
                        .frame(width: 44, height: 44)
                    Group {
                        switch state {
                        case .running: ProgressView().controlSize(.small).tint(.white)
                        case .succeeded: Image(systemName: "checkmark")
                        case .failed: Image(systemName: "exclamationmark.triangle.fill")
                        case nil: Image(systemName: "square.stack.3d.up.fill")
                        }
                    }
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                }
                Text(name)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(width: 84)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(hovering ? 0.12 : 0.06)))
            .scaleEffect(hovering ? 1.03 : 1)
        }
        .buttonStyle(.plain)
        .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { hovering = inside } }
        .help(state == .failed ? "실행 실패" : "\(name) 실행")
    }
}
