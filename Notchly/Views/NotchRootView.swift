import SwiftUI

enum NotchAnimation {
    /// 열기·닫기.
    static let open = Animation.spring(response: 0.42, dampingFraction: 0.82)
    /// 탭 전환 때 크기 변화. 살짝 튕기도록 감쇠를 낮춘다.
    static let resize = Animation.spring(response: 0.38, dampingFraction: 0.72)

    /// 닫힐 때 안의 내용은 노치가 줄어들기 전에 빠르게 사라지게 한다.
    /// (스프링과 같은 속도로 흐려지면 작아진 노치 안에 그래프가 잔상처럼 남는다.)
    static let contentRemoval = AnyTransition.opacity.animation(.easeOut(duration: 0.09))

    /// 닫힌 노치 양옆 내용(알림·라이브 액티비티)은 노치가 넓어진 뒤에 나타나고,
    /// 사라질 때는 노치가 줄어들기 전에 먼저 사라진다.
    static let wingsTransition = AnyTransition.asymmetric(
        insertion: .opacity.combined(with: .scale(scale: 0.85)).animation(.easeOut(duration: 0.18).delay(0.14)),
        removal: .opacity.animation(.easeOut(duration: 0.08))
    )
}

struct NotchRootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let body = model.bodySize
        let top = model.topRadius

        VStack(spacing: NotchGeometry.menuGap) {
            ZStack(alignment: .top) {
                NotchBackground(glass: model.usesGlass, shape: NotchShape(topRadius: top, bottomRadius: model.bottomRadius))
                    .shadow(color: .black.opacity(model.state == .open && model.settings.shadowEnabled ? 0.45 : 0), radius: 14, y: 6)

                // 내용도 검은 노치와 같은 크기의 틀 안에서 같은 모양으로 잘라서,
                // 노치가 넓어지거나 줄어드는 동안 밖으로 삐져나와 보이지 않게 한다.
                content
                    .padding(.horizontal, top)
                    .frame(width: body.width + top * 2, height: body.height, alignment: .top)
                    .clipShape(NotchShape(topRadius: top, bottomRadius: model.bottomRadius))
            }
            .frame(width: body.width + top * 2, height: body.height)
            .contentShape(NotchShape(topRadius: top, bottomRadius: model.bottomRadius))
            .onTapGesture {
                if model.state == .closed { withAnimation(NotchAnimation.open) { model.open() } }
            }
            .onDrop(of: [.fileURL], isTargeted: Binding(
                get: { model.isDropTargeted },
                set: { model.isDropTargeted = $0 }
            )) { providers in
                withAnimation(NotchAnimation.resize) { model.open(tab: .tray) }
                model.tray.add(providers: providers)
                return true
            }

            if model.state == .open {
                BottomMenuView()
                    .transition(
                        .asymmetric(
                            insertion: .offset(y: -18).combined(with: .opacity).combined(with: .scale(scale: 0.85, anchor: .top)),
                            removal: NotchAnimation.contentRemoval
                        )
                    )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(NotchAnimation.open, value: model.state)
        .animation(NotchAnimation.resize, value: model.tab)
        .animation(NotchAnimation.resize, value: model.settings.hiddenTiles)
        .animation(NotchAnimation.resize, value: model.settings.hiddenMediaCards)
        .animation(NotchAnimation.resize, value: model.settings.hiddenFocusCards)
        .animation(NotchAnimation.resize, value: model.settings.hiddenTabs)
        .animation(NotchAnimation.open, value: model.hud)
        .animation(NotchAnimation.open, value: model.liveActivity)
        .animation(NotchAnimation.open, value: model.notchSize)
        .animation(NotchAnimation.resize, value: model.settings.openCornerRadius)
        .animation(NotchAnimation.resize, value: model.settings.notchWidthAdjust)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var content: some View {
        if model.state == .open {
            OpenNotchView()
                .transition(.asymmetric(
                    insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .top)),
                    removal: NotchAnimation.contentRemoval
                ))
        } else if let hud = model.hud {
            if case let .device(device) = hud.kind {
                DeviceHUDView(device: device)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.9, anchor: .top)),
                        removal: NotchAnimation.contentRemoval
                    ))
            } else if case let .claudeDone(project, summary) = hud.kind {
                ClaudeDoneHUDView(project: project, summary: summary)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.9, anchor: .top)),
                        removal: NotchAnimation.contentRemoval
                    ))
            } else if case let .lidReport(report) = hud.kind {
                LidReportHUDView(report: report)
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.9, anchor: .top)),
                        removal: NotchAnimation.contentRemoval
                    ))
            } else {
                HUDWingsView(event: hud)
                    .transition(NotchAnimation.wingsTransition)
            }
        } else if let activity = model.liveActivity {
            LiveActivityWingsView(activity: activity)
                .transition(NotchAnimation.wingsTransition)
        }
    }
}

/// 열린 노치 아래에 떠 있는 탭 메뉴. 선택 표시는 탭 사이를 미끄러지듯 움직인다.
struct BottomMenuView: View {
    @Environment(AppModel.self) private var model
    @Namespace private var selection
    @State private var hovered: NotchTab?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(model.visibleTabs) { tab in
                let isSelected = model.tab == tab
                Button {
                    withAnimation(NotchAnimation.resize) { model.select(tab) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 12, weight: .semibold))
                        if isSelected {
                            Text(tab.title)
                                .font(.system(size: 12, weight: .semibold))
                                .fixedSize()
                                .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .leading)))
                        }
                    }
                    .padding(.horizontal, isSelected ? 12 : 10)
                    .frame(height: NotchGeometry.menuHeight - 8)
                    .foregroundStyle(isSelected ? .white : .white.opacity(hovered == tab ? 0.9 : 0.55))
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(.white.opacity(0.16))
                                .matchedGeometryEffect(id: "selection", in: selection)
                        } else if hovered == tab {
                            Capsule().fill(.white.opacity(0.07))
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    withAnimation(.easeOut(duration: 0.12)) { hovered = inside ? tab : (hovered == tab ? nil : hovered) }
                }
                .help(tab.title)
            }
        }
        .padding(4)
        .frame(height: NotchGeometry.menuHeight)
        .background(Capsule().fill(.black))
        .overlay(Capsule().strokeBorder(.white.opacity(0.08)))
        .shadow(color: .black.opacity(0.4), radius: 10, y: 4)
    }
}

/// 노치 양옆 날개에 좌·우 콘텐츠를 배치하는 공통 레이아웃.
struct WingsLayout<Leading: View, Trailing: View>: View {
    @Environment(AppModel.self) private var model
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    /// 바깥 가장자리 여백.
    private let outer: CGFloat = 6
    /// 실제 노치 가장자리와의 간격(내용이 노치에 가려지지 않도록).
    private let gap: CGFloat = 8

    var body: some View {
        let contentWidth = max(model.wingWidth - outer - gap, 0)
        HStack(spacing: 0) {
            leading
                .frame(width: contentWidth, alignment: .leading)
                .padding(.leading, outer)
            Spacer(minLength: model.closedNotchWidth + gap * 2)
            trailing
                .frame(width: contentWidth, alignment: .trailing)
                .padding(.trailing, outer)
        }
        .frame(height: model.notchSize.height)
        .foregroundStyle(.white)
    }
}

/// 노치 배경. 검정 또는 뒤 화면이 흐리게 비치는 유리.
/// 두 배경을 갈아 끼우지 않고 항상 겹쳐 둔 채 투명도만 바꾼다.
/// 그래서 노치 크기와 같은 스프링으로 함께 움직이고, 열고 닫을 때 끊기지 않는다.
struct NotchBackground: View {
    let glass: Bool
    let shape: NotchShape

    var body: some View {
        ZStack {
            shape.fill(.ultraThinMaterial)
                .opacity(glass ? 1 : 0)
            shape.fill(Color.black.opacity(glass ? 0.45 : 1))
            shape.stroke(
                LinearGradient(colors: [.white.opacity(0.2), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom),
                lineWidth: 1
            )
            .opacity(glass ? 1 : 0)
        }
    }
}
