import SwiftUI

/// 집중 탭: 맥북을 덮어도 작업이 계속 돌게 하는 실행 버튼.
struct KeepAwakeCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let keepAwake = model.keepAwake
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: FocusCard.keepAwake.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(keepAwake.isActive ? .green : .white.opacity(0.5))
                Text(FocusCard.keepAwake.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
            }

            TimelineView(.periodic(from: .now, by: 10)) { context in
                status(now: context.date)
            }
            .font(.system(size: 10))
            .foregroundStyle(.white.opacity(0.5))

            Spacer(minLength: 0)

            Button {
                withAnimation(.snappy) { keepAwake.isActive ? keepAwake.stop() : keepAwake.start() }
                model.haptic()
            } label: {
                Label(keepAwake.isActive ? "중지" : "실행", systemImage: keepAwake.isActive ? "stop.fill" : "play.fill")
                    .font(.system(size: 12, weight: .bold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 26)
                    .background(Capsule().fill(keepAwake.isActive ? .white.opacity(0.15) : .green))
                    .foregroundStyle(keepAwake.isActive ? .white : .black)
            }
            .buttonStyle(.plain)
        }
        .card()
    }

    @ViewBuilder
    private func status(now: Date) -> some View {
        let keepAwake = model.keepAwake
        VStack(alignment: .leading, spacing: 3) {
            if keepAwake.notice == .restoreFailed {
                Text("잠자기를 되돌리지 못했어요. 설정 → 집중에서 권한을 제거해 주세요.")
                    .foregroundStyle(.red)
            } else if let startedAt = keepAwake.startedAt {
                Text("\(Self.duration(now.timeIntervalSince(startedAt)))째 실행 중")
                    .monospacedDigit()
                    .foregroundStyle(.green)
                if keepAwake.sleptSeconds >= 1 {
                    Text("도중에 \(Self.duration(keepAwake.sleptSeconds)) 잠들었어요")
                        .foregroundStyle(.orange)
                }
                if keepAwake.isAuthorizing {
                    Text("암호 창에서 허용해 주세요")
                } else if keepAwake.isReinforced {
                    if let report = keepAwake.lastReport, report.isUninterrupted {
                        Text("마지막으로 덮은 \(Self.duration(report.closedFor)) 동안\n끊기지 않았어요")
                    } else if keepAwake.sleptSeconds < 1 {
                        Text("덮어도 화면만 꺼지고\n작업은 계속돼요")
                    }
                } else {
                    Button { Task { await keepAwake.requestPermission() } } label: {
                        Text("도중에 잠들 수 있어요\n\(Text("권한 허용하기").underline())")
                            .multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.orange)
                }
            } else if keepAwake.notice == .lowBattery {
                Text("배터리가 \(KeepAwakeStore.batteryFloor)% 이하라 껐어요. 충전기를 연결하고 실행하세요.")
                    .foregroundStyle(.orange)
            } else {
                Text("맥북을 덮어도 화면만 꺼지고 잠들지 않아요")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let total = Int(max(seconds, 0))
        if total < 60 { return "\(total)초" }
        let minutes = total / 60
        return minutes < 60 ? "\(minutes)분" : "\(minutes / 60)시간 \(minutes % 60)분"
    }
}
