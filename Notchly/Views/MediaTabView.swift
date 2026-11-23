import SwiftUI

/// 미디어 탭: 재생 중인 음악, 일정, 날씨.
struct MediaTabView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let cards = model.settings.visibleMediaCards
        HStack(spacing: 10) {
            if cards.isEmpty {
                Text("설정 → 미디어에서 표시할 카드를 켜세요")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            ForEach(cards) { card in
                Group {
                    switch card {
                    case .music: MediaCardView()
                    case .calendar: CalendarCardView()
                    case .weather: WeatherCardView()
                    }
                }
                .frame(width: card.width)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
    }
}

// MARK: - 미디어

struct MediaCardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let media = model.media
        HStack(spacing: 12) {
            ArtworkView(image: media.artwork, size: 96, radius: 12)
                .shadow(color: .black.opacity(0.4), radius: 6, y: 3)

            VStack(alignment: .leading, spacing: 4) {
                if let track = media.track {
                    Text(track.title)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    Text(track.artist)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)

                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let elapsed = media.elapsed(at: context.date)
                        VStack(spacing: 3) {
                            LevelBar(value: track.duration > 0 ? elapsed / track.duration : 0)
                                .frame(height: 4)
                            HStack {
                                Text(Self.format(elapsed))
                                Spacer()
                                Text(Self.format(track.duration))
                            }
                            .font(.system(size: 9, weight: .medium).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.5))
                        }
                    }
                    .padding(.top, 2)
                } else {
                    Text("재생 중인 음악 없음")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Apple Music 또는 Spotify에서 재생하세요")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(2)
                    Spacer(minLength: 0)
                }

                HStack(spacing: 18) {
                    controlButton("backward.fill", size: 14) { media.previous() }
                    controlButton(media.isPlaying ? "pause.fill" : "play.fill", size: 20) { media.togglePlayPause() }
                    controlButton("forward.fill", size: 14) { media.next() }
                    Spacer()
                    if let app = media.track?.sourceName {
                        Text(app)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.white.opacity(0.4))
                    }
                }
                .padding(.top, 2)
            }
        }
        .card()
    }

    private func controlButton(_ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: 24, height: 24)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
    }

    static func format(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let s = Int(seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - 캘린더

struct CalendarCardView: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false

    var body: some View {
        if adding {
            NewEventForm { adding = false }
                .card()
        } else {
            list
        }
    }

    private var list: some View {
        let calendar = model.calendar
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(Date.now, format: .dateTime.month().day().weekday(.abbreviated))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                if calendar.access == .granted {
                    Button { adding = true } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .bold))
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(.white.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .help("일정 추가")
                } else {
                    Image(systemName: "calendar")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }

            switch calendar.access {
            case .denied:
                Text("설정에서 캘린더 접근을 허용하세요")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                Button("설정 열기") { calendar.openPrivacySettings() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.blue)
            case .unknown:
                Button("캘린더 연결") { calendar.requestAccess() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.blue)
            case .granted:
                if calendar.events.isEmpty {
                    Text("남은 일정이 없어요")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(calendar.events) { event in
                                HStack(alignment: .top, spacing: 6) {
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(event.color)
                                        .frame(width: 3, height: 26)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(event.title)
                                            .font(.system(size: 11, weight: .medium))
                                            .lineLimit(1)
                                        Text(event.timeText)
                                            .font(.system(size: 10))
                                            .foregroundStyle(.white.opacity(0.5))
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .card()
    }
}

/// 노치에서 바로 일정을 만든다.
private struct NewEventForm: View {
    @Environment(AppModel.self) private var model
    let onDone: () -> Void

    @State private var title = ""
    @State private var start = NewEventForm.nextHalfHour()
    @State private var minutes = 60
    @State private var error: String?
    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("새 일정")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Button("취소", action: onDone)
                    .buttonStyle(.plain)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.6))
            }
            TextField("제목", text: $title)
                .textFieldStyle(.plain)
                .font(.system(size: 11))
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 6).fill(.white.opacity(0.08)))
                .focused($titleFocused)
                .onSubmit(save)
            DatePicker("", selection: $start, displayedComponents: [.date, .hourAndMinute])
                .datePickerStyle(.field)
                .labelsHidden()
                .font(.system(size: 11))
            HStack(spacing: 4) {
                ForEach([(30, "30분"), (60, "1시간"), (120, "2시간"), (0, "종일")], id: \.0) { value, label in
                    Button(label) { minutes = value }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 6)
                        .frame(height: 20)
                        .background(Capsule().fill(minutes == value ? Color.blue : .white.opacity(0.1)))
                }
                Spacer()
                Button("추가", action: save)
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 10)
                    .frame(height: 22)
                    .background(Capsule().fill(.blue))
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let error {
                Text(error)
                    .font(.system(size: 9))
                    .foregroundStyle(.red)
            }
        }
        .onAppear { DispatchQueue.main.async { titleFocused = true } }
        .onChange(of: titleFocused) { _, focused in model.isEditingText = focused }
        .onDisappear { model.isEditingText = false }
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        if let message = model.calendar.addEvent(title: trimmed, start: start, minutes: minutes) {
            error = message
        } else {
            model.haptic()
            onDone()
        }
    }

    private static func nextHalfHour() -> Date {
        let calendar = Calendar.current
        let now = Date()
        let minute = calendar.component(.minute, from: now)
        let add = minute < 30 ? 30 - minute : 60 - minute
        let rounded = calendar.date(byAdding: .minute, value: add, to: now) ?? now
        return calendar.date(bySetting: .second, value: 0, of: rounded) ?? rounded
    }
}

// MARK: - 날씨

struct WeatherCardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let weather = model.weather
        VStack(alignment: .leading, spacing: 4) {
            if let current = weather.current {
                Text(weather.cityName)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: current.symbol)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 32))
                    .padding(.vertical, 2)
                Text("\(Int(current.temperature.rounded()))°")
                    .font(.system(size: 28, weight: .semibold))
                Text("최고 \(Int(current.high.rounded()))° 최저 \(Int(current.low.rounded()))°")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else if weather.failed {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(0.5))
                Text("날씨를 불러오지 못했어요")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.55))
            } else {
                Image(systemName: "cloud.sun")
                    .font(.system(size: 22))
                    .foregroundStyle(.white.opacity(0.5))
                Text("날씨 불러오는 중")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 0)
        }
        .card()
    }
}
