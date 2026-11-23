import SwiftUI

struct TrayTabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let tray = model.tray
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("파일 트레이")
                    .font(.system(size: 12, weight: .semibold))
                if let error = tray.conversionError {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    Text("파일을 노치로 끌어다 놓으세요 · 우클릭으로 변환")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                }
                Spacer()
                if !tray.items.isEmpty {
                    Button("모두 지우기") { withAnimation { tray.removeAll() } }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }

            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        model.isDropTargeted ? Color.blue : Color.white.opacity(0.18),
                        style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(model.isDropTargeted ? Color.blue.opacity(0.12) : .white.opacity(0.04))
                    )

                if tray.items.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "tray.and.arrow.down.fill")
                            .font(.system(size: 26))
                        Text("여기에 놓기")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(.white.opacity(0.4))
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(tray.items) { item in
                                TrayItemView(item: item)
                            }
                        }
                        .padding(.horizontal, 12)
                    }
                }
            }
        }
    }
}

private struct TrayItemView: View {
    @Environment(AppModel.self) private var model
    let item: TrayStore.Item

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: item.icon)
                .resizable()
                .frame(width: 52, height: 52)
                .opacity(model.tray.converting.contains(item.url) ? 0.35 : 1)
                .overlay {
                    if model.tray.converting.contains(item.url) {
                        ProgressView().controlSize(.small)
                    }
                }
            Text(item.name)
                .font(.system(size: 10))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 76)
        }
        .padding(6)
        .contentShape(Rectangle())
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .onTapGesture(count: 2) { model.tray.open(item) }
        .contextMenu {
            Button("열기") { model.tray.open(item) }
            Button("Finder에서 보기") { model.tray.reveal(item) }
            let targets = FileConverter.targets(for: item.url)
            if !targets.isEmpty {
                Menu("변환") {
                    ForEach(targets) { target in
                        Button(target.title) { model.tray.convert(item, to: target) }
                    }
                }
                .disabled(model.tray.converting.contains(item.url))
            }
            Divider()
            Button("트레이에서 제거") { withAnimation { model.tray.remove(item) } }
        }
        .help(item.url.path)
    }
}

struct ClipboardTabView: View {
    @Environment(AppModel.self) private var model
    @State private var copiedID: UUID?

    var body: some View {
        let clipboard = model.clipboard
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("클립보드 기록")
                    .font(.system(size: 12, weight: .semibold))
                Text("클릭하면 다시 복사돼요")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
                if !clipboard.entries.isEmpty {
                    Button("모두 지우기") { withAnimation { clipboard.removeAll() } }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }

            if clipboard.entries.isEmpty {
                Text("아직 복사한 항목이 없어요")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(clipboard.entries) { entry in
                            entryCard(entry)
                        }
                    }
                }
            }
        }
    }

    private func entryCard(_ entry: ClipboardStore.Entry) -> some View {
        Button {
            model.clipboard.copy(entry)
            copiedID = entry.id
            Task {
                try? await Task.sleep(for: .seconds(1))
                if copiedID == entry.id { copiedID = nil }
            }
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Group {
                    switch entry.kind {
                    case .text:
                        Text(entry.text ?? "")
                            .font(.system(size: 11))
                            .lineLimit(7)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    case .image:
                        if let image = model.clipboard.image(for: entry) {
                            Image(nsImage: image)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        } else {
                            Image(systemName: "photo")
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
                .padding(10)

                Text(copiedID == entry.id ? "복사됨" : entry.date.formatted(.relative(presentation: .named)))
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(copiedID == entry.id ? .green : .white.opacity(0.4))
                    .padding(6)
            }
            .frame(width: 140)
            .frame(maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.08)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("삭제") { withAnimation { model.clipboard.remove(entry) } }
        }
    }
}
