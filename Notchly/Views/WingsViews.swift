import SwiftUI

/// 볼륨·밝기·전원·블루투스·타이머 알림.
struct HUDWingsView: View {
    let event: HUDEvent

    var body: some View {
        WingsLayout {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
                .contentTransition(.symbolEffect(.replace))
        } trailing: {
            trailing
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch event.kind {
        case let .volume(level, muted):
            LevelBar(value: muted ? 0 : Double(level))
        case let .brightness(level):
            LevelBar(value: Double(level))
        case let .power(level, charging):
            Text(charging ? "\(level)% 충전" : "\(level)%")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(charging ? .green : .white)
        case let .bluetooth(name, connected):
            Text(connected ? name : "연결 해제")
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
                .truncationMode(.tail)
        case .device, .claudeDone, .lidReport:
            EmptyView()
        case let .downloadDone(name):
            Text(name)
                .font(.system(size: 11, weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
        case .timerFinished:
            Text("완료")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.orange)
        }
    }

    private var symbol: String {
        switch event.kind {
        case let .volume(level, muted):
            if muted || level == 0 { return "speaker.slash.fill" }
            return level < 0.33 ? "speaker.wave.1.fill" : level < 0.66 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        case let .brightness(level):
            return level < 0.5 ? "sun.min.fill" : "sun.max.fill"
        case let .power(level, charging):
            if charging { return "battery.100percent.bolt" }
            return level > 75 ? "battery.100percent" : level > 50 ? "battery.75percent" : level > 25 ? "battery.50percent" : "battery.25percent"
        case let .bluetooth(name, _):
            return name.localizedCaseInsensitiveContains("airpods") ? "airpods" : "headphones"
        case let .device(device):
            return device.symbol
        case .downloadDone:
            return "checkmark.circle.fill"
        case .claudeDone:
            return "sparkle"
        case .lidReport:
            return FocusCard.keepAwake.symbol
        case .timerFinished:
            return "timer"
        }
    }

    private var tint: Color {
        switch event.kind {
        case let .power(_, charging): charging ? .green : .white
        case .timerFinished: .orange
        case .downloadDone: .green
        case let .bluetooth(_, connected): connected ? .blue : .gray
        default: .white
        }
    }
}

struct LevelBar: View {
    let value: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                // 아주 작은 값도 보이게 최소 4pt로 채우되, 0(음소거 등)이면 비운다.
                let clamped = min(max(value, 0), 1)
                Capsule().fill(.white)
                    .frame(width: clamped > 0 ? max(4, proxy.size.width * clamped) : 0)
            }
        }
        .frame(height: 5)
        .animation(.easeOut(duration: 0.15), value: value)
    }
}

/// 재생 중인 음악이나 진행 중인 타이머를 닫힌 노치 양옆에 표시.
struct LiveActivityWingsView: View {
    @Environment(AppModel.self) private var model
    let activity: LiveActivity

    var body: some View {
        switch activity {
        case .media:
            WingsLayout {
                ArtworkView(image: model.media.artwork, size: model.notchSize.height - 10, radius: 5)
            } trailing: {
                EqualizerView(isAnimating: model.media.isPlaying, levels: model.spectrum.levels)
                    .frame(width: 18, height: 12)
            }
        case .timer:
            WingsLayout {
                Image(systemName: "timer")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.orange)
            } trailing: {
                Text(model.timers.soonest.map { TimersStore.format($0.remaining(at: model.timers.now)) } ?? "")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.orange)
                    .lineLimit(1)
                    .fixedSize()
            }
        case .claude:
            ClaudeStatusWings()
        case .download:
            WingsLayout {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.blue)
                    .symbolEffect(.pulse)
            } trailing: {
                if let download = model.downloads.primary {
                    if let fraction = download.fraction {
                        ZStack {
                            Circle().stroke(.white.opacity(0.2), lineWidth: 2.5)
                            Circle()
                                .trim(from: 0, to: fraction)
                                .stroke(.blue, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .animation(.linear(duration: 0.5), value: fraction)
                        }
                        .frame(width: 16, height: 16)
                        .help("\(download.name) \(Int(fraction * 100))%")
                    } else {
                        Text(DownloadsMonitor.formatBytes(download.bytes))
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.blue)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .help(download.name)
                    }
                }
            }
        }
    }
}

/// 재생 중임을 보여 주는 막대. 실제 소리 값(levels)이 있으면 그걸 쓰고,
/// 없으면(권한 없음·꺼 둠) 장식용 애니메이션으로 움직인다.
struct EqualizerView: View {
    var isAnimating: Bool
    var levels: [Float] = []
    var color: Color = .white

    var body: some View {
        if !levels.isEmpty {
            HStack(alignment: .center, spacing: 2) {
                ForEach(levels.indices, id: \.self) { i in
                    Capsule()
                        .fill(color)
                        .frame(maxWidth: .infinity)
                        .frame(height: 3 + 9 * CGFloat(levels[i]))
                }
            }
            .frame(maxHeight: .infinity)
            .animation(.linear(duration: 1.0 / 30), value: levels)
        } else {
            fallback
        }
    }

    private var fallback: some View {
        TimelineView(.animation(minimumInterval: 1 / 12, paused: !isAnimating)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    let phase = sin(t * (5 + Double(i) * 1.7) + Double(i) * 1.3)
                    Capsule()
                        .fill(color)
                        .frame(maxWidth: .infinity)
                        .frame(height: isAnimating ? 4 + 8 * abs(phase) : 3)
                }
            }
            .frame(maxHeight: .infinity)
        }
    }
}

struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    var radius: CGFloat = 8

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    LinearGradient(colors: [.purple.opacity(0.7), .blue.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.45, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// AirPods 등 오디오 기기가 연결되면 노치 아래로 펼쳐져 기기와 배터리를 보여 준다.
struct DeviceHUDView: View {
    @Environment(AppModel.self) private var model
    let device: AudioDevice

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: model.notchSize.height)
            HStack(spacing: 14) {
                Image(systemName: device.symbol)
                    .font(.system(size: 34, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .frame(width: 52)
                    .symbolEffect(.bounce, value: device.address)
                VStack(alignment: .leading, spacing: 2) {
                    Text(device.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Text("연결됨")
                        .font(.system(size: 11))
                        .foregroundStyle(.green)
                }
                Spacer(minLength: 8)
                if device.hasBattery {
                    HStack(spacing: 10) {
                        if let left = device.left { BatteryRing(label: "왼쪽", level: left) }
                        if let right = device.right { BatteryRing(label: "오른쪽", level: right) }
                        if let single = device.single, device.left == nil, device.right == nil {
                            BatteryRing(label: "배터리", level: single)
                        }
                        if let caseLevel = device.caseLevel { BatteryRing(label: "케이스", level: caseLevel) }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
                } else {
                    Text("배터리 확인 중…")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            .padding(.horizontal, 20)
            .frame(maxHeight: .infinity)
            .animation(.snappy, value: device)
        }
        .foregroundStyle(.white)
    }
}

private struct BatteryRing: View {
    let label: String
    let level: Int

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                Circle().stroke(.white.opacity(0.15), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: CGFloat(level) / 100)
                    .stroke(level <= 20 ? Color.red : .green, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(level)")
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
            }
            .frame(width: 32, height: 32)
            Text(label)
                .font(.system(size: 8))
                .foregroundStyle(.white.opacity(0.5))
        }
    }
}

/// Claude Code 작업이 끝났을 때 노치 아래로 펼쳐지는 알림.
struct ClaudeDoneHUDView: View {
    @Environment(AppModel.self) private var model
    let project: String
    let summary: String
    private let accent = Color(red: 0.85, green: 0.47, blue: 0.34)

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: model.notchSize.height)
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(accent.opacity(0.18))
                    Image(systemName: "sparkle")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(accent)
                        .symbolEffect(.bounce, value: project + summary)
                }
                .frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("Claude Code 작업 완료")
                            .font(.system(size: 13, weight: .semibold))
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.green)
                    }
                    Text(project)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                    if !summary.isEmpty {
                        Text(summary)
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.6))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .frame(maxHeight: .infinity)
        }
        .foregroundStyle(.white)
    }
}

/// Claude Code 작업 상태: 작업 중이면 경과 시간, 확인이 필요하면 빨간 표시.
struct ClaudeStatusWings: View {
    @Environment(AppModel.self) private var model
    private let accent = Color(red: 0.85, green: 0.47, blue: 0.34)

    var body: some View {
        let sessions = model.claudeSessions
        let waiting = sessions.waiting
        WingsLayout {
            HStack(spacing: 4) {
                Image(systemName: waiting.isEmpty ? "sparkle" : "exclamationmark.bubble.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(waiting.isEmpty ? accent : .red)
                    .symbolEffect(.pulse, isActive: waiting.isEmpty)
                    .contentTransition(.symbolEffect(.replace))
                let count = sessions.sessions.count
                if count > 1 {
                    Text("\(count)")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
        } trailing: {
            if let first = waiting.first {
                Text("확인 필요")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.red)
                    .lineLimit(1)
                    .fixedSize()
                    .help("\(first.project): \(messageText(first))")
            } else if let first = sessions.working.first {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(ClaudeSessionsStore.elapsed(since: first.since, now: context.date))
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(accent)
                        .lineLimit(1)
                        .fixedSize()
                }
                .help("\(first.project) 작업 중")
            }
        }
    }

    private func messageText(_ session: ClaudeSessionsStore.Session) -> String {
        if case let .waiting(message) = session.state, !message.isEmpty { return "권한 확인: " + message }
        return "권한 확인을 기다리고 있어요"
    }
}

/// 맥북을 덮었다가 열었을 때: 그동안 작업이 끊기지 않았는지 보여 준다.
struct LidReportHUDView: View {
    @Environment(AppModel.self) private var model
    let report: KeepAwakeStore.LidReport

    var body: some View {
        let ok = report.isUninterrupted
        let tint: Color = ok ? .green : .orange
        VStack(spacing: 0) {
            Color.clear.frame(height: model.notchSize.height)
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(tint.opacity(0.18))
                    Image(systemName: FocusCard.keepAwake.symbol)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(tint)
                }
                .frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(ok ? "덮어 둔 동안 계속 실행됐어요" : "덮어 둔 동안 잠든 적이 있어요")
                            .font(.system(size: 13, weight: .semibold))
                        Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(tint)
                    }
                    Text("덮은 시간 \(KeepAwakeCard.duration(report.closedFor)) · 잠든 시간 \(ok ? "없음" : KeepAwakeCard.duration(report.slept))")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .frame(maxHeight: .infinity)
        }
        .foregroundStyle(.white)
    }
}
