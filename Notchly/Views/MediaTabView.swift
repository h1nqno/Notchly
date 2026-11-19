import SwiftUI

/// 미디어 탭: 재생 중인 음악, 일정, 날씨.
struct MediaTabView: View {
    var body: some View {
        HStack(spacing: 10) {
            MediaCardView()
                .frame(width: 290)
            CalendarCardView()
            WeatherCardView()
                .frame(width: 110)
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

    var body: some View {
        let calendar = model.calendar
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(Date.now, format: .dateTime.month().day().weekday(.abbreviated))
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Image(systemName: "calendar")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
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

// MARK: - 날씨

struct WeatherCardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let weather = model.weather
        VStack(alignment: .leading, spacing: 4) {
            if let current = weather.current {
                Text(weather.placeName ?? "현재 위치")
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: current.symbol)
                    .symbolRenderingMode(.multicolor)
                    .font(.system(size: 26))
                    .padding(.vertical, 2)
                Text("\(Int(current.temperature.rounded()))°")
                    .font(.system(size: 22, weight: .semibold))
                Text("최고 \(Int(current.high.rounded()))° 최저 \(Int(current.low.rounded()))°")
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else if weather.locationDenied {
                Image(systemName: "location.slash")
                    .font(.system(size: 18))
                Text("위치 권한이 필요해요")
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
