import SwiftUI

struct FocusTabView: View {
    var body: some View {
        HStack(spacing: 10) {
            TimerCardView()
                .frame(width: 360)
            TodoCardView()
        }
    }
}

private struct TimerCardView: View {
    @Environment(AppModel.self) private var model
    @State private var editing = false
    @State private var draft = ""
    @FocusState private var fieldFocused: Bool

    var body: some View {
        let timer = model.timer
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(.white.opacity(0.12), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: timer.progress)
                    .stroke(.orange, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.25), value: timer.progress)
                timeLabel
            }
            .frame(width: 100, height: 100)

            VStack(alignment: .leading, spacing: 8) {
                MinuteRuler(minutes: Binding(
                    get: { timer.total / 60 },
                    set: { timer.set(seconds: ($0 * 60).rounded()) }
                ))
                .frame(height: 34)
                .disabled(timer.isRunning)
                .opacity(timer.isRunning ? 0.4 : 1)

                HStack(spacing: 4) {
                    adjustButton("−1분") { timer.adjust(by: -60) }
                    adjustButton("+1분") { timer.adjust(by: 60) }
                    adjustButton("−10초") { timer.adjust(by: -10) }
                    adjustButton("+10초") { timer.adjust(by: 10) }
                }
                .disabled(timer.isRunning)

                HStack(spacing: 8) {
                    Button { timer.toggle() } label: {
                        Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 48, height: 28)
                            .background(Capsule().fill(.orange))
                            .foregroundStyle(.black)
                    }
                    .buttonStyle(.plain)
                    Button { timer.reset() } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 28, height: 28)
                            .background(Circle().fill(.white.opacity(0.1)))
                    }
                    .buttonStyle(.plain)
                    Text("시간을 눌러 직접 입력")
                        .font(.system(size: 9))
                        .foregroundStyle(.white.opacity(0.35))
                }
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
        let timer = model.timer
        if editing {
            TextField("25:00", text: $draft)
                .textFieldStyle(.plain)
                .multilineTextAlignment(.center)
                .font(.system(size: 18, weight: .semibold).monospacedDigit())
                .frame(width: 72)
                .focused($fieldFocused)
                .onSubmit {
                    if let seconds = FocusTimer.parse(draft) { timer.set(seconds: seconds) }
                    editing = false
                }
                .onExitCommand { editing = false }
        } else {
            Text(timer.remainingText)
                .font(.system(size: 18, weight: .semibold).monospacedDigit())
                .contentTransition(.numericText())
                .onTapGesture {
                    guard !timer.isRunning else { return }
                    draft = timer.remainingText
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
