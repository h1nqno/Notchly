import Foundation

/// 설정에서 고른 도시의 날씨를 Open-Meteo(무료, API 키 불필요)에서 받아 온다.
/// 위치 서비스는 쓰지 않는다.
@MainActor
@Observable
final class WeatherStore {
    struct Current: Equatable {
        let temperature: Double
        let high: Double
        let low: Double
        let code: Int

        var symbol: String {
            switch code {
            case 0: "sun.max.fill"
            case 1, 2: "cloud.sun.fill"
            case 3: "cloud.fill"
            case 45, 48: "cloud.fog.fill"
            case 51...57: "cloud.drizzle.fill"
            case 61...67, 80...82: "cloud.rain.fill"
            case 71...77, 85, 86: "cloud.snow.fill"
            case 95...99: "cloud.bolt.rain.fill"
            default: "cloud.sun.fill"
            }
        }
    }

    /// 도시 검색 결과.
    struct City: Identifiable, Equatable {
        let name: String
        let region: String
        let latitude: Double
        let longitude: Double
        var id: String { "\(name)|\(latitude)|\(longitude)" }
    }

    private(set) var current: Current?
    private(set) var failed = false

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private weak var settings: AppSettings?

    var cityName: String { settings?.weatherCity ?? "" }

    func start(settings: AppSettings) {
        self.settings = settings
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    /// 도시를 바꾸면 바로 다시 불러온다.
    func refresh() {
        guard let settings else { return }
        let lat = settings.weatherLatitude
        let lon = settings.weatherLongitude
        Task { await fetch(latitude: lat, longitude: lon) }
    }

    private func fetch(latitude: Double, longitude: Double) async {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            .init(name: "latitude", value: String(format: "%.2f", latitude)),
            .init(name: "longitude", value: String(format: "%.2f", longitude)),
            .init(name: "current", value: "temperature_2m,weather_code"),
            .init(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            .init(name: "forecast_days", value: "1"),
            .init(name: "timezone", value: "auto"),
        ]
        guard let url = components.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let response = try? JSONDecoder().decode(ForecastResponse.self, from: data) else {
            failed = current == nil
            return
        }
        failed = false
        current = Current(
            temperature: response.current.temperature_2m,
            high: response.daily.temperature_2m_max.first ?? response.current.temperature_2m,
            low: response.daily.temperature_2m_min.first ?? response.current.temperature_2m,
            code: response.current.weather_code
        )
    }

    /// 도시 이름으로 검색한다(한국어 이름으로 결과를 받는다).
    /// "서울", "부산"처럼 짧은 한국어 이름은 그대로는 큰 도시가 잡히지 않아서
    /// "특별시·광역시·시"를 붙인 검색도 함께 하고, 인구가 많은 순으로 정렬한다.
    static func search(_ query: String) async -> [City] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return [] }
        var queries = [trimmed]
        let isHangul = trimmed.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) }
        if isHangul && !trimmed.hasSuffix("시") && !trimmed.hasSuffix("군") && !trimmed.hasSuffix("구") {
            queries += [trimmed + "특별시", trimmed + "광역시", trimmed + "시"]
        }

        let batches = await withTaskGroup(of: [GeocodingResponse.Result].self) { group in
            for q in queries { group.addTask { await searchOnce(q) } }
            var all: [[GeocodingResponse.Result]] = []
            for await batch in group { all.append(batch) }
            return all
        }

        var seen = Set<String>()
        let merged = batches.flatMap { $0 }
            .sorted { ($0.population ?? 0) > ($1.population ?? 0) }
            .filter { seen.insert("\($0.latitude)|\($0.longitude)").inserted }
        return merged.prefix(8).map {
            City(
                name: $0.name,
                region: [$0.admin1, $0.country].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "),
                latitude: $0.latitude,
                longitude: $0.longitude
            )
        }
    }

    private static func searchOnce(_ name: String) async -> [GeocodingResponse.Result] {
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        components.queryItems = [
            .init(name: "name", value: name),
            .init(name: "count", value: "8"),
            .init(name: "language", value: "ko"),
            .init(name: "format", value: "json"),
        ]
        guard let url = components.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let response = try? JSONDecoder().decode(GeocodingResponse.self, from: data) else { return [] }
        return response.results ?? []
    }

    private struct ForecastResponse: Decodable {
        struct CurrentBlock: Decodable {
            let temperature_2m: Double
            let weather_code: Int
        }
        struct DailyBlock: Decodable {
            let temperature_2m_max: [Double]
            let temperature_2m_min: [Double]
        }
        let current: CurrentBlock
        let daily: DailyBlock
    }

    private struct GeocodingResponse: Decodable {
        struct Result: Decodable {
            let name: String
            let latitude: Double
            let longitude: Double
            let country: String?
            let admin1: String?
            let population: Int?
        }
        let results: [Result]?
    }
}
