import SwiftUI

struct NotchRootView: View {
    @Environment(AppModel.self) private var model

    private let spring = Animation.spring(response: 0.42, dampingFraction: 0.82)

    var body: some View {
        let body = model.bodySize
        let top = model.topRadius

        ZStack(alignment: .top) {
            NotchShape(topRadius: top, bottomRadius: model.bottomRadius)
                .fill(.black)
                .shadow(color: .black.opacity(model.state == .open ? 0.45 : 0), radius: 14, y: 6)

            content
                .padding(.horizontal, top)
                .clipShape(NotchShape(topRadius: top, bottomRadius: model.bottomRadius))
        }
        .frame(width: body.width + top * 2, height: body.height)
        .contentShape(NotchShape(topRadius: top, bottomRadius: model.bottomRadius))
        .onTapGesture {
            if model.state == .closed { withAnimation(spring) { model.open() } }
        }
        .onDrop(of: [.fileURL], isTargeted: Binding(
            get: { model.isDropTargeted },
            set: { model.isDropTargeted = $0 }
        )) { providers in
            withAnimation(spring) { model.open(tab: .tray) }
            model.tray.add(providers: providers)
            return true
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(spring, value: model.state)
        .animation(spring, value: model.hud)
        .animation(spring, value: model.liveActivity)
        .animation(spring, value: model.notchSize)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private var content: some View {
        if model.state == .open {
            OpenNotchView()
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
        } else if let hud = model.hud {
            HUDWingsView(event: hud)
                .transition(.opacity)
        } else if let activity = model.liveActivity {
            LiveActivityWingsView(activity: activity)
                .transition(.opacity)
        }
    }
}

/// 노치 양옆 날개에 좌·우 콘텐츠를 배치하는 공통 레이아웃.
struct WingsLayout<Leading: View, Trailing: View>: View {
    @Environment(AppModel.self) private var model
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 0) {
            leading
                .frame(width: model.wingWidth, alignment: .leading)
                .padding(.leading, 6)
            Spacer(minLength: model.notchSize.width - 12)
            trailing
                .frame(width: model.wingWidth, alignment: .trailing)
                .padding(.trailing, 6)
        }
        .frame(height: model.notchSize.height)
        .foregroundStyle(.white)
    }
}
