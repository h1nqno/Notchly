import SwiftUI

struct OpenNotchView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(height: model.notchSize.height)
            ZStack {
                switch model.tab {
                case .home: HomeTabView().transition(tabTransition)
                case .media: MediaTabView().transition(tabTransition)
                case .tray: TrayTabView().transition(tabTransition)
                case .clipboard: ClipboardTabView().transition(tabTransition)
                case .focus: FocusTabView().transition(tabTransition)
                case .shortcuts: ShortcutsTabView().transition(tabTransition)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 14)
        }
        .foregroundStyle(.white)
    }

    /// 탭 내용은 노치 크기가 바뀌는 동안 살짝 확대되며 바뀐다.
    private var tabTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.94)).animation(NotchAnimation.resize.delay(0.05)),
            removal: .opacity.animation(.easeOut(duration: 0.1))
        )
    }

    /// 가운데는 실제 노치에 가려지므로 탭 이름은 왼쪽, 상태는 오른쪽에 둔다.
    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: model.tab.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.5))
                Text(model.tab.title)
                    .font(.system(size: 12, weight: .semibold))
                    .contentTransition(.opacity)
            }
            .padding(.leading, 18)

            Spacer(minLength: model.notchSize.width)

            if model.keepAwake.isActive {
                Image(systemName: FocusCard.keepAwake.symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(model.keepAwake.isReinforced ? .green : .orange)
                    .padding(.trailing, 12)
                    .help("덮어도 계속 실행 중")
            }

            if let device = model.devices.connected {
                HStack(spacing: 4) {
                    Image(systemName: device.symbol)
                        .font(.system(size: 12))
                    if let level = device.summaryLevel {
                        Text("\(level)%")
                            .font(.system(size: 11, weight: .medium).monospacedDigit())
                            .foregroundStyle(level <= 20 ? .red : .white.opacity(0.8))
                    }
                }
                .foregroundStyle(.white.opacity(0.8))
                .padding(.trailing, 12)
                .help(device.name)
            }

            if let level = model.power.level {
                HStack(spacing: 4) {
                    Text("\(level)%")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                    Image(systemName: model.power.isCharging ? "battery.100percent.bolt" : batterySymbol(level))
                        .font(.system(size: 13))
                        .foregroundStyle(model.power.isCharging ? .green : (level <= 20 ? .red : .white))
                }
                .foregroundStyle(.white.opacity(0.8))
                .padding(.trailing, 18)
            }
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
