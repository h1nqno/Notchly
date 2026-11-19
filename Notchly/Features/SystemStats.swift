import Darwin
import Foundation
import IOKit

/// CPU·메모리·네트워크·전력을 2초마다 읽고 최근 기록을 남긴다(작은 그래프용).
@MainActor
@Observable
final class SystemStats {
    static let historyLength = 40

    private(set) var cpu: Double = 0               // 0...1
    private(set) var memoryUsed: UInt64 = 0
    private(set) var memoryTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    private(set) var upload: Double = 0            // bytes/s
    private(set) var download: Double = 0          // bytes/s
    private(set) var watts: Double?                // 시스템 전체 소비 전력

    private(set) var cpuHistory: [Double] = []
    private(set) var memoryHistory: [Double] = []
    private(set) var uploadHistory: [Double] = []
    private(set) var downloadHistory: [Double] = []
    private(set) var wattsHistory: [Double] = []

    var memoryFraction: Double { memoryTotal > 0 ? Double(memoryUsed) / Double(memoryTotal) : 0 }

    @ObservationIgnored private let reader = SystemStatsReader()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var interval: TimeInterval = 2
    @ObservationIgnored private weak var settings: AppSettings?

    func start(settings: AppSettings) {
        self.settings = settings
        _ = reader.sample(interval: interval) // 첫 기준값
        schedule()
    }

    /// 설정에서 갱신 주기를 바꾸면 다음 틱부터 새 주기로 돈다.
    private func schedule() {
        timer?.invalidate()
        interval = settings?.statsInterval ?? 2
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    private func tick() {
        let s = reader.sample(interval: interval)
        defer {
            if let wanted = settings?.statsInterval, wanted != interval { schedule() }
        }
        cpu = s.cpu
        memoryUsed = s.memoryUsed
        upload = s.upload
        download = s.download
        watts = s.watts
        Self.push(&cpuHistory, s.cpu)
        Self.push(&memoryHistory, memoryFraction)
        Self.push(&uploadHistory, s.upload)
        Self.push(&downloadHistory, s.download)
        Self.push(&wattsHistory, s.watts ?? 0)
    }

    private static func push(_ array: inout [Double], _ value: Double) {
        array.append(value)
        if array.count > historyLength { array.removeFirst(array.count - historyLength) }
    }

    static func formatRate(_ bytesPerSecond: Double) -> String {
        let units = ["B/s", "KB/s", "MB/s", "GB/s"]
        var value = bytesPerSecond
        var index = 0
        while value >= 1000 && index < units.count - 1 {
            value /= 1000
            index += 1
        }
        return index == 0 ? "\(Int(value)) \(units[index])" : String(format: value < 10 ? "%.1f %@" : "%.0f %@", value, units[index])
    }

    static func formatBytes(_ bytes: UInt64) -> String {
        String(format: "%.1f", Double(bytes) / 1_073_741_824)
    }
}

/// 실제 시스템 값을 읽는 부분(메인 액터와 무관).
final class SystemStatsReader {
    struct Sample {
        var cpu: Double
        var memoryUsed: UInt64
        var upload: Double
        var download: Double
        var watts: Double?
    }

    private var lastTicks: (busy: UInt64, total: UInt64)?
    private var lastBytes: [String: (rx: UInt32, tx: UInt32)] = [:]

    func sample(interval: TimeInterval) -> Sample {
        let (rx, tx) = networkDelta()
        return Sample(
            cpu: cpuUsage(),
            memoryUsed: memoryUsed(),
            upload: Double(tx) / interval,
            download: Double(rx) / interval,
            watts: systemPower()
        )
    }

    // MARK: CPU

    private func cpuUsage() -> Double {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        let user = UInt64(info.cpu_ticks.0)
        let system = UInt64(info.cpu_ticks.1)
        let idle = UInt64(info.cpu_ticks.2)
        let nice = UInt64(info.cpu_ticks.3)
        let busy = user + system + nice
        let total = busy + idle
        defer { lastTicks = (busy, total) }
        guard let last = lastTicks, total > last.total else { return 0 }
        return Double(busy - last.busy) / Double(total - last.total)
    }

    // MARK: 메모리 (활성 상태 보기의 '사용된 메모리'와 같은 방식: 앱 메모리 + 와이어드 + 압축)

    private func memoryUsed() -> UInt64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        let page = UInt64(vm_kernel_page_size)
        let app = UInt64(stats.internal_page_count) - min(UInt64(stats.purgeable_count), UInt64(stats.internal_page_count))
        return (app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
    }

    // MARK: 네트워크 (Wi-Fi·이더넷 인터페이스 합계)

    private func networkDelta() -> (rx: UInt64, tx: UInt64) {
        var pointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&pointer) == 0, let first = pointer else { return (0, 0) }
        defer { freeifaddrs(pointer) }

        var rxTotal: UInt64 = 0
        var txTotal: UInt64 = 0
        var current: [String: (rx: UInt32, tx: UInt32)] = [:]
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let ifa = cursor {
            defer { cursor = ifa.pointee.ifa_next }
            guard let addr = ifa.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
                  ifa.pointee.ifa_flags & UInt32(IFF_UP) != 0,
                  let data = ifa.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) else { continue }
            let name = String(cString: ifa.pointee.ifa_name)
            guard name.hasPrefix("en") else { continue }
            let rx = data.pointee.ifi_ibytes
            let tx = data.pointee.ifi_obytes
            current[name] = (rx, tx)
            if let last = lastBytes[name] {
                // 32비트 카운터가 한 바퀴 돌았을 때도 차이를 맞게 계산한다.
                rxTotal += UInt64(rx &- last.rx)
                txTotal += UInt64(tx &- last.tx)
            }
        }
        lastBytes = current
        return (rxTotal, txTotal)
    }

    // MARK: 전력

    /// SMC의 PSTR(시스템 전체 소비 전력, 1초마다 갱신)을 우선 쓴다.
    /// 읽을 수 없는 기종에서는 배터리 컨트롤러 값으로 대신하는데, 이 값은 가끔씩만 갱신된다.
    private func systemPower() -> Double? {
        let smc = notchly_smc_read_double("PSTR")
        if smc.isFinite, smc > 0 { return smc }
        return batteryReportedPower()
    }

    private func batteryReportedPower() -> Double? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        if let telemetry = IORegistryEntryCreateCFProperty(service, "PowerTelemetryData" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? [String: Any],
           let load = telemetry["SystemLoad"] as? Int, load > 0 {
            return Double(load) / 1000
        }
        // 예전 기종: 배터리 전압 × 전류
        guard let voltage = property(service, "Voltage"), let amperage = property(service, "InstantAmperage") ?? property(service, "Amperage") else {
            return nil
        }
        let milliamps = Double(Int64(bitPattern: UInt64(truncatingIfNeeded: amperage)))
        return abs(Double(voltage) * milliamps) / 1_000_000
    }

    private func property(_ service: io_service_t, _ key: String) -> Int? {
        IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int
    }
}
