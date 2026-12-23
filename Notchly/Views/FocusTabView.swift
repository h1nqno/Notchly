import SwiftUI

struct FocusTabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let cards = model.settings.visibleFocusCards
        HStack(spacing: 10) {
            if cards.isEmpty {
                Text("설정 → 집중에서 표시할 카드를 켜세요")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            ForEach(cards) { card in
                Group {
                    switch card {
                    case .timerSetup: TimerSetupCard()
                    case .runningTimers: RunningTimersCard()
                    case .todo: TodoCardView()
                    case .keepAwake: KeepAwakeCard()
                    }
                }
                .frame(width: card.width)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
    }
}

/// 새 타이머 시간을 맞추고 시작한다.
private struct TimerSetupCard: View {
    @Environment(AppModel.self) private var model
    @State private var editing = false
    @State private var draftText = ""
    @FocusState private var fieldFocused: Bool

    var body: some View {
        let timers = model.timers
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(.orange.opacity(0.35), lineWidth: 5)
                timeLabel
            }
            .frame(width: 92, height: 92)

            VStack(alignment: .leading, spacing: 8) {
                MinuteRuler(minutes: Binding(
                    get: { timers.draft / 60 },
                    set: { timers.setDraft(seconds: ($0 * 60).rounded()) }
                ))
                .frame(height: 34)

                HStack(spacing: 4) {
                    adjustButton("−1분") { timers.adjustDraft(by: -60) }
                    adjustButton("+1분") { timers.adjustDraft(by: 60) }
                    adjustButton("−10초") { timers.adjustDraft(by: -10) }
                    adjustButton("+10초") { timers.adjustDraft(by: 10) }
                }

                Button {
                    withAnimation(.snappy) { timers.startDraft() }
                    model.haptic()
                } label: {
                    Label("시작", systemImage: "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 26)
                        .background(Capsule().fill(.orange))
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
            }
        }
        .card()
        .onChange(of: fieldFocused) { _, focused in
            model.isEditingText = focused
            if !focused { editing = false }
        }
    }

    @ViewBuilder
    private var timeLabel: some View {
        let timers = model.timers
        if editing {
            TextField("25:00", text: $draftText)
                .textFieldStyle(.plain)
                .multilineTextAlignment(.center)
                .font(.system(size: 18, weight: .semibold).monospacedDigit())
                .frame(width: 72)
                .focused($fieldFocused)
                .onSubmit {
                    if let seconds = TimersStore.parse(draftText) { timers.setDraft(seconds: seconds) }
                    editing = false
                }
                .onExitCommand { editing = false }
        } else {
            Text(TimersStore.format(timers.draft))
                .font(.system(size: 18, weight: .semibold).monospacedDigit())
                .contentTransition(.numericText())
                .onTapGesture {
                    draftText = TimersStore.format(timers.draft)
                    editing = true
                    DispatchQueue.main.async { fieldFocused = true }
                }
                .help("눌러서 시간 입력 (예: 7:30, 45, 1:15:00)")
        }
    }

    private func adjustButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(size: 10, weight: .semibold).monospacedDigit())
            .padding(.horizontal, 7)
            .frame(height: 20)
            .background(Capsule().fill(.white.opacity(0.1)))
    }
}

/// 진행 중이거나 멈춘 타이머 목록.
private struct RunningTimersCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let timers = model.timers
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("타이머")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if !timers.timers.isEmpty {
                    Text("\(timers.timers.count)개")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            if timers.timers.isEmpty {
                Text("왼쪽에서 시간을 맞추고\n시작을 누르세요")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.45))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6) {
                        ForEach(timers.timers) { timer in
                            row(timer, now: timers.now)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                }
            }
        }
        .card()
    }

    private func row(_ timer: TimersStore.RunningTimer, now: Date) -> some View {
        let timers = model.timers
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(TimersStore.format(timer.remaining(at: now)))
                    .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(timer.isRunning ? .orange : .white.opacity(0.6))
                    .contentTransition(.numericText())
                Spacer()
                Button { timers.toggle(timer.id) } label: {
                    Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                        .font(.system(size: 10, weight: .bold))
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(.white.opacity(0.12)))
                }
                .buttonStyle(.plain)
                Button { withAnimation(.snappy) { timers.remove(timer.id) } } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(.white.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
            LevelBar(value: timer.progress(at: now))
                .frame(height: 3)
            Text(timer.label)
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.4))
        }
    }
}

/// 좌우로 끌어서 분을 고르는 눈금자. 가운데 표시선이 현재 값이다.
private struct MinuteRuler: View {
    @Binding var minutes: Double
    @State private var dragStart: Double?
    @State private var lastWhole: Int?

    private let spacing: CGFloat = 7
    private let range: ClosedRange<Double> = 1...180

    var body: some View {
        GeometryReader { proxy in
            let mid = proxy.size.width / 2
            Canvas { context, size in
                let visible = Double(mid / spacing) + 1
                let lower = max(Int(range.lowerBound) - 1, Int(floor(minutes - visible)))
                let upper = min(Int(range.upperBound), Int(ceil(minutes + visible)))
                guard lower <= upper else { return }
                for minute in lower...upper where minute >= 0 {
                    let x = mid + CGFloat(Double(minute) - minutes) * spacing
                    let major = minute % 5 == 0
                    var tick = Path()
                    tick.move(to: CGPoint(x: x, y: major ? 14 : 20))
                    tick.addLine(to: CGPoint(x: x, y: size.height))
                    let fade = 1 - min(abs(x - mid) / mid, 1) * 0.8
                    context.stroke(tick, with: .color(.white.opacity((major ? 0.7 : 0.3) * fade)), lineWidth: 1)
                    if major {
                        context.draw(
                            Text("\(minute)").font(.system(size: 9, weight: .medium)).foregroundColor(.white.opacity(0.6 * fade)),
                            at: CGPoint(x: x, y: 6)
                        )
                    }
                }
                var marker = Path()
                marker.move(to: CGPoint(x: mid, y: 12))
                marker.addLine(to: CGPoint(x: mid, y: size.height))
                context.stroke(marker, with: .color(.orange), lineWidth: 2)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if dragStart == nil { dragStart = minutes }
                        let raw = (dragStart ?? minutes) - Double(value.translation.width / spacing)
                        let clamped = min(max(raw.rounded(), range.lowerBound), range.upperBound)
                        if Int(clamped) != lastWhole {
                            lastWhole = Int(clamped)
                            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
                        }
                        minutes = clamped
                    }
                    .onEnded { _ in
                        dragStart = nil
                        lastWhole = nil
                    }
            )
        }
    }
}

private struct TodoCardView: View {
    @Environment(AppModel.self) private var model
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        let todos = model.todos
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("할 일")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if todos.items.contains(where: \.isDone) {
                    Button("완료 항목 지우기") { withAnimation { todos.clearDone() } }
                        .buttonStyle(.plain)
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(todos.items) { item in
                        HStack(spacing: 6) {
                            Button { withAnimation { todos.toggle(item) } } label: {
                                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(item.isDone ? .green : .white.opacity(0.5))
                            }
                            .buttonStyle(.plain)
                            Text(item.title)
                                .font(.system(size: 11))
                                .strikethrough(item.isDone)
                                .foregroundStyle(item.isDone ? .white.opacity(0.4) : .white)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .contextMenu {
                            Button("삭제") { withAnimation { todos.remove(item) } }
                        }
                    }
                }
            }

            TextField("새 할 일 추가 후 Enter", text: $draft)
                .textFieldStyle(.plain)
                .font(.system(size: 11))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7).fill(.white.opacity(0.08)))
                .focused($focused)
                .onSubmit {
                    withAnimation { todos.add(draft) }
                    draft = ""
                }
                .onChange(of: focused) { _, isFocused in
                    model.isEditingText = isFocused
                }
        }
        .card()
    }
}
