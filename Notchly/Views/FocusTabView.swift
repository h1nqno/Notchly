import SwiftUI

struct FocusTabView: View {
    var body: some View {
        HStack(spacing: 10) {
            TimerCardView()
                .frame(width: 250)
            TodoCardView()
        }
    }
}

private struct TimerCardView: View {
    @Environment(AppModel.self) private var model
    private let presets = [5, 15, 25, 50]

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
                Text(timer.remainingText)
                    .font(.system(size: 18, weight: .semibold).monospacedDigit())
            }
            .frame(width: 96, height: 96)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(presets, id: \.self) { minutes in
                        Button("\(minutes)") { timer.set(minutes: minutes) }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 26, height: 22)
                            .background(Capsule().fill(.white.opacity(0.1)))
                    }
                }
                Text("분 단위")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.4))
                HStack(spacing: 8) {
                    Button { timer.toggle() } label: {
                        Image(systemName: timer.isRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 44, height: 28)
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
                }
            }
        }
        .card()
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
