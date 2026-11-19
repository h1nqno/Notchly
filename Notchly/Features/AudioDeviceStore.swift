import AppKit

/// 연결된 블루투스 오디오 기기(AirPods 등)와 배터리.
struct AudioDevice: Equatable {
    var name: String
    var address: String
    var productID: String?
    var left: Int?
    var right: Int?
    var caseLevel: Int?
    var single: Int?

    var hasBattery: Bool { left != nil || right != nil || caseLevel != nil || single != nil }

    /// 노치 위쪽 줄에 보여 줄 대표 값(이어버드 중 낮은 쪽).
    var summaryLevel: Int? {
        let buds = [left, right].compactMap { $0 }
        return buds.min() ?? single ?? caseLevel
    }

    var symbol: String {
        let byProduct: [String: String] = [
            "0x2002": "airpods", "0x200F": "airpods", "0x2013": "airpods.gen3",
            "0x2019": "airpods.gen4", "0x201B": "airpods.gen4",
            "0x200E": "airpods.pro", "0x2014": "airpods.pro", "0x2024": "airpods.pro", "0x2027": "airpods.pro",
            "0x200A": "airpodsmax", "0x201F": "airpodsmax",
        ]
        var candidates: [String] = []
        if let productID, let symbol = byProduct[productID.uppercased().replacingOccurrences(of: "0X", with: "0x")] {
            candidates.append(symbol)
        }
        let lower = name.lowercased()
        if lower.contains("max") { candidates.append("airpodsmax") }
        if lower.contains("pro") { candidates.append("airpods.pro") }
        if lower.contains("airpods") { candidates.append("airpods") }
        if lower.contains("beats") { candidates.append("beats.headphones") }
        candidates.append("headphones")
        return candidates.first { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil } ?? "headphones"
    }

    static func normalize(_ address: String) -> String {
        address.uppercased().replacingOccurrences(of: "-", with: ":")
    }
}

/// 배터리 값은 macOS 시스템 정보(system_profiler)가 보고하는 것을 읽는다.
/// 연결 직후에는 값이 늦게 올라오므로 몇 번 나눠 읽고, 연결돼 있는 동안 2분마다 갱신한다.
@MainActor
@Observable
final class AudioDeviceStore {
    private(set) var connected: AudioDevice?

    @ObservationIgnored var onUpdate: ((AudioDevice) -> Void)?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private let queue = DispatchQueue(label: "notchly.bluetooth-battery", qos: .utility)

    func didConnect(name: String, address: String) {
        let device = AudioDevice(name: name, address: AudioDevice.normalize(address))
        connected = device
        for delay in [1.5, 5.0, 12.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                MainActor.assumeIsolated { self?.fetchBattery() }
            }
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 120, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.fetchBattery() }
        }
    }

    func didDisconnect(address: String) {
        guard connected?.address == AudioDevice.normalize(address) else { return }
        connected = nil
        timer?.invalidate()
        timer = nil
    }

    func fetchBattery() {
        guard let target = connected else { return }
        queue.async { [weak self] in
            let info = Self.readSystemProfiler()[target.address]
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, var device = self.connected, device.address == target.address, let info else { return }
                    device.productID = info.productID ?? device.productID
                    device.left = info.left
                    device.right = info.right
                    device.caseLevel = info.caseLevel
                    device.single = info.single
                    guard device != self.connected else { return }
                    self.connected = device
                    self.onUpdate?(device)
                }
            }
        }
    }

    private struct BatteryInfo {
        var productID: String?
        var left: Int?
        var right: Int?
        var caseLevel: Int?
        var single: Int?
    }

    /// 주소별 배터리 정보.
    nonisolated private static func readSystemProfiler() -> [String: BatteryInfo] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return [:] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]] else { return [:] }

        func percent(_ value: Any?) -> Int? {
            guard let text = value as? String else { return nil }
            return Int(text.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces))
        }

        var result: [String: BatteryInfo] = [:]
        for section in sections {
            for entry in section["device_connected"] as? [[String: Any]] ?? [] {
                for case let device as [String: Any] in entry.values {
                    guard let address = device["device_address"] as? String else { continue }
                    result[AudioDevice.normalize(address)] = BatteryInfo(
                        productID: device["device_productID"] as? String,
                        left: percent(device["device_batteryLevelLeft"]),
                        right: percent(device["device_batteryLevelRight"]),
                        caseLevel: percent(device["device_batteryLevelCase"]),
                        single: percent(device["device_batteryLevelMain"])
                    )
                }
            }
        }
        return result
    }
}
