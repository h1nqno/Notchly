import CoreLocation
import Foundation

/// 대략적인 위치로 Open-Meteo(무료, API 키 불필요)에서 현재 날씨를 받아 온다.
/// 좌표는 소수점 둘째 자리(약 1km)로 반올림해서 보낸다.
@MainActor
@Observable
final class WeatherStore: NSObject, CLLocationManagerDelegate {
    struct Current {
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

    private(set) var current: Current?
    private(set) var placeName: String?
    private(set) var locationDenied = false

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastLocation: CLLocation?

    func start() {
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.requestWhenInUseAuthorization()
        manager.requestLocation()
        timer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.manager.requestLocation() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in self.update(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            if CLLocationManager().authorizationStatus == .denied { self.locationDenied = true }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.locationDenied = status == .denied || status == .restricted
            if status == .authorized || status == .authorizedAlways { self.manager.requestLocation() }
        }
    }

    private func update(_ location: CLLocation) {
        locationDenied = false
        lastLocation = location
        Task { await fetch(location) }
        CLGeocoder().reverseGeocodeLocation(location) { [weak self] placemarks, _ in
            let name = placemarks?.first?.locality ?? placemarks?.first?.administrativeArea
            Task { @MainActor in self?.placeName = name }
        }
    }

    private func fetch(_ location: CLLocation) async {
        let lat = (location.coordinate.latitude * 100).rounded() / 100
        let lon = (location.coordinate.longitude * 100).rounded() / 100
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            .init(name: "latitude", value: String(lat)),
            .init(name: "longitude", value: String(lon)),
            .init(name: "current", value: "temperature_2m,weather_code"),
            .init(name: "daily", value: "temperature_2m_max,temperature_2m_min"),
            .init(name: "forecast_days", value: "1"),
            .init(name: "timezone", value: "auto"),
        ]
        guard let url = components.url,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let response = try? JSONDecoder().decode(Response.self, from: data) else { return }
        current = Current(
            temperature: response.current.temperature_2m,
            high: response.daily.temperature_2m_max.first ?? response.current.temperature_2m,
            low: response.daily.temperature_2m_min.first ?? response.current.temperature_2m,
            code: response.current.weather_code
        )
    }

    private struct Response: Decodable {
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
}
