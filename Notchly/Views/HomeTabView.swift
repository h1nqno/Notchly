import SwiftUI

/// 홈 탭: CPU, 메모리, 네트워크, 전력, Claude 사용 한도를 한눈에.
struct HomeTabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let tiles = model.settings.visibleTiles
        HStack(spacing: 10) {
            if tiles.isEmpty {
                Text("설정 → 홈에서 표시할 타일을 켜세요")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            ForEach(tiles) { tile in
                Group {
                    switch tile {
                    case .cpu: CPUTile()
                    case .memory: MemoryTile()
                    case .network: NetworkTile()
                    case .power: PowerTile()
                    case .claude: ClaudeLimitsTile()
                    }
                }
                .frame(width: tile.width)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
    }
}

// MARK: - 공통 타일

private struct StatTile<Value: View, Footer: View>: View {
    let icon: String
    let title: String
    let tint: Color
    @ViewBuilder var value: Value
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
            }
            value
            Spacer(minLength: 0)
            footer
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.07)))
    }
}

private struct BigNumber: View {
    let text: String
    var unit: String? = nil
    var color: Color = .white

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(text)
                .font(.system(size: 22, weight: .semibold, design: .rounded).monospacedDigit())
                .contentTransition(.numericText())
                .foregroundStyle(color)
            if let unit {
                Text(unit)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.5))
            }
        }
        .animation(.snappy, value: text)
    }
}

/// 최근 값 기록을 그리는 작은 영역 그래프.
struct Sparkline: View {
    let values: [Double]
    var maxValue: Double? = nil
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let peak = max(maxValue ?? (values.max() ?? 0), 0.0001)
            let count = SystemStats.historyLength
            let step = proxy.size.width / CGFloat(max(count - 1, 1))
            let offset = CGFloat(count - values.count) * step
            let points = values.enumerated().map { index, value in
                CGPoint(
                    x: offset + CGFloat(index) * step,
                    y: proxy.size.height * (1 - CGFloat(min(value / peak, 1)))
                )
            }
            ZStack {
                if let first = points.first, let last = points.last {
                    Path { path in
                        path.move(to: CGPoint(x: first.x, y: proxy.size.height))
                        points.forEach { path.addLine(to: $0) }
                        path.addLine(to: CGPoint(x: last.x, y: proxy.size.height))
                        path.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))

                    Path { path in
                        path.move(to: first)
                        points.dropFirst().forEach { path.addLine(to: $0) }
                    }
                    .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                }
            }
        }
    }
}

// MARK: - CPU · 메모리 · 네트워크 · 전력

private struct CPUTile: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let stats = model.stats
        StatTile(icon: "cpu", title: "CPU", tint: .green) {
            BigNumber(text: "\(Int((stats.cpu * 100).rounded()))", unit: "%", color: stats.cpu > 0.8 ? .orange : .white)
        } footer: {
            Sparkline(values: stats.cpuHistory, maxValue: 1, tint: .green)
                .frame(height: 34)
        }
    }
}

private struct MemoryTile: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let stats = model.stats
        StatTile(icon: "memorychip", title: "메모리", tint: .yellow) {
            VStack(alignment: .leading, spacing: 0) {
                BigNumber(text: "\(Int((stats.memoryFraction * 100).rounded()))", unit: "%", color: stats.memoryFraction > 0.85 ? .orange : .white)
                Text("\(SystemStats.formatBytes(stats.memoryUsed)) / \(SystemStats.formatBytes(stats.memoryTotal)) GB")
                    .font(.system(size: 9).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.45))
            }
        } footer: {
            Sparkline(values: stats.memoryHistory, maxValue: 1, tint: .yellow)
                .frame(height: 26)
        }
    }
}

private struct NetworkTile: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let stats = model.stats
        let peak = max((stats.uploadHistory + stats.downloadHistory).max() ?? 0, 1)
        StatTile(icon: "arrow.up.arrow.down", title: "네트워크", tint: .cyan) {
            VStack(alignment: .leading, spacing: 3) {
                rateRow("arrow.down", SystemStats.formatRate(stats.download), .cyan)
                rateRow("arrow.up", SystemStats.formatRate(stats.upload), .pink)
            }
            .padding(.top, 2)
        } footer: {
            ZStack {
                Sparkline(values: stats.downloadHistory, maxValue: peak, tint: .cyan)
                Sparkline(values: stats.uploadHistory, maxValue: peak, tint: .pink)
            }
            .frame(height: 30)
        }
    }

    private func rateRow(_ symbol: String, _ text: String, _ tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                .contentTransition(.numericText())
                .lineLimit(1)
        }
    }
}

private struct PowerTile: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let stats = model.stats
        StatTile(icon: "bolt.fill", title: "전력", tint: .orange) {
            VStack(alignment: .leading, spacing: 0) {
                if let watts = stats.watts {
                    BigNumber(text: String(format: watts < 10 ? "%.1f" : "%.0f", watts), unit: "W")
                } else {
                    BigNumber(text: "—")
                }
                Text(model.power.isPluggedIn ? "전원 어댑터" : "배터리 사용 중")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.45))
            }
        } footer: {
            Sparkline(values: stats.wattsHistory, tint: .orange)
                .frame(height: 26)
        }
    }
}

// MARK: - Claude 사용 한도

private struct ClaudeLimitsTile: View {
    @Environment(AppModel.self) private var model
    private let accent = Color(red: 0.85, green: 0.47, blue: 0.34)

    var body: some View {
        let claude = model.claude
        let limits = [claude.homeLimit(preferred: model.settings.claudeHomeLimit), .sevenDay]
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 4) {
                    Image(systemName: "sparkle")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(accent)
                    Text("Claude 사용량")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                    Spacer()
                    if let updated = claude.updatedAt(of: limits) {
                        // 타일이 보이면 다시 조회하므로, 1시간이 넘었다면 조회에 계속 실패한 것이다.
                        let stale = context.date.timeIntervalSince(updated) > 3600
                        HStack(spacing: 2) {
                            if stale { Image(systemName: "clock.badge.exclamationmark") }
                            Text(updated, format: .relative(presentation: .named))
                        }
                        .font(.system(size: 8, weight: stale ? .semibold : .regular))
                        .foregroundStyle(stale ? Color.orange : .white.opacity(0.35))
                        .help(stale ? "오래된 값입니다. Claude Code를 최신 버전으로 업데이트하거나 터미널에서 사용하면 갱신됩니다." : "마지막 갱신")
                    }
                }

                switch claude.status {
                case .notConnected:
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Claude Code 연결 필요")
                            .font(.system(size: 12, weight: .semibold))
                        Text("터미널에서 scripts/install-claude-statusline.sh 를 실행한 뒤 Claude Code를 한 번 사용하면 표시돼요.")
                            .font(.system(size: 9))
                            .foregroundStyle(.white.opacity(0.5))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                case .ready:
                    ForEach(limits, id: \.self) { limit in
                        limitRow(limit, stored: claude.window(limit), now: context.date)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.07)))
        // 타일이 보이는 동안만 조회한다(실제 조회 간격은 스토어가 정한다).
        .task {
            while !Task.isCancelled {
                await claude.refreshUsage()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    @ViewBuilder
    private func limitRow(_ limit: ClaudeLimit, stored: ClaudeLimitsStore.Window?, now: Date) -> some View {
        let window = stored?.current(at: now)
        let expired = stored?.isExpired(at: now) ?? false
        let used = window.map { min(max($0.usedPercent, 0), 100) }
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(limit.title)
                    .font(.system(size: 11, weight: .semibold))
                Spacer()
                if let used {
                    Text("\(Int(used.rounded()))% 사용")
                        .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(color(for: used))
                        .contentTransition(.numericText())
                } else {
                    Text(expired ? "갱신 필요" : "정보 없음")
                        .font(.system(size: 10, weight: expired ? .semibold : .regular))
                        .foregroundStyle(expired ? Color.orange : .white.opacity(0.4))
                }
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.12))
                    Capsule()
                        .fill(color(for: used ?? 0))
                        .frame(width: proxy.size.width * CGFloat((used ?? 0) / 100))
                }
            }
            .frame(height: 5)
            .animation(.snappy, value: used)

            Text(expired ? "리셋 지남 · 터미널 Claude Code로 갱신" : resetText(window?.resetsAt, now: now, weekly: limit.isWeekly))
                .font(.system(size: 9).monospacedDigit())
                .foregroundStyle(.white.opacity(0.45))
        }
    }

    /// 사용률이 높을수록 초록 → 주황 → 빨강.
    private func color(for used: Double) -> Color {
        used < 50 ? .green : used < 80 ? .orange : .red
    }

    private func resetText(_ date: Date?, now: Date, weekly: Bool) -> String {
        guard let date, date > now else { return "새 창 시작 전" }
        let minutes = Int(date.timeIntervalSince(now) / 60)
        if !weekly || minutes < 24 * 60 {
            return "\(minutes / 60)시간 \(minutes % 60)분 후 리셋"
        }
        return date.formatted(.dateTime.weekday(.abbreviated).hour().minute()) + " 리셋"
    }
}
