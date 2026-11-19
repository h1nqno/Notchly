import SwiftUI

struct OpenNotchView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(height: model.notchSize.height)
            Group {
                switch model.tab {
                case .home: HomeTabView()
                case .tray: TrayTabView()
                case .clipboard: ClipboardTabView()
                case .focus: FocusTabView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 14)
        }
        .foregroundStyle(.white)
    }

    /// 가운데는 실제 노치에 가려지므로 탭은 왼쪽, 상태는 오른쪽에 둔다.
    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(NotchTab.allCases) { tab in
                    Button {
                        withAnimation(.snappy(duration: 0.2)) { model.tab = tab }
                    } label: {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 30, height: 22)
                            .background(
                                Capsule().fill(model.tab == tab ? Color.white.opacity(0.18) : .clear)
                            )
                            .foregroundStyle(model.tab == tab ? .white : .white.opacity(0.55))
                    }
                    .buttonStyle(.plain)
                    .help(tab.title)
                }
            }
            .padding(.leading, 14)

            Spacer(minLength: model.notchSize.width)

            HStack(spacing: 10) {
                if let level = model.power.level {
                    HStack(spacing: 4) {
                        Text("\(level)%")
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                        Image(systemName: model.power.isCharging ? "battery.100percent.bolt" : batterySymbol(level))
                            .font(.system(size: 13))
                            .foregroundStyle(model.power.isCharging ? .green : (level <= 20 ? .red : .white))
                    }
                    .foregroundStyle(.white.opacity(0.8))
                }
            }
            .padding(.trailing, 16)
        }
    }

    private func batterySymbol(_ level: Int) -> String {
        level > 75 ? "battery.100percent" : level > 50 ? "battery.75percent" : level > 25 ? "battery.50percent" : "battery.25percent"
    }
}

/// 열린 노치 안에서 쓰는 카드 배경.
struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.07)))
    }
}

extension View {
    func card() -> some View { modifier(CardBackground()) }
}
