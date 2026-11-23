import Foundation

/// ~/Downloads 에서 받는 중인 파일을 찾아 진행률을 알려 준다.
/// - Chrome·Edge·Brave·Arc: 이름.crdownload, Firefox: 이름.part, Safari: 이름.download(번들)
/// - 진행률은 브라우저가 Finder 진행 막대용으로 붙이는 확장 속성(com.apple.progress.fractionCompleted)이나
///   Safari 번들의 Info.plist에서 읽는다. 읽을 수 없으면 받은 용량만 보여 준다.
@MainActor
@Observable
final class DownloadsMonitor {
    struct Download: Identifiable, Equatable {
        let path: String
        let name: String
        var fraction: Double?
        var bytes: Int64
        var id: String { path }
    }

    private(set) var active: [Download] = []

    /// 다 받은 파일 이름.
    @ObservationIgnored var onFinish: ((String) -> Void)?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private weak var settings: AppSettings?
    @ObservationIgnored private let queue = DispatchQueue(label: "notchly.downloads", qos: .utility)
    @ObservationIgnored private var isScanning = false

    var primary: Download? { active.first }

    nonisolated private static var folder: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    }

    func start(settings: AppSettings) {
        self.settings = settings
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.scan() }
        }
    }

    private func scan() {
        guard settings?.downloadsActivity ?? true else {
            if !active.isEmpty { active = [] }
            return
        }
        guard !isScanning else { return }
        isScanning = true
        queue.async { [weak self] in
            let found = Self.findDownloads()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isScanning = false
                    let finished = self.active.filter { old in !found.contains { $0.path == old.path } }
                    for item in finished where FileManager.default.fileExists(atPath: Self.folder.appendingPathComponent(item.name).path) {
                        self.onFinish?(item.name)
                    }
                    if found != self.active { self.active = found }
                }
            }
        }
    }

    nonisolated private static func findDownloads() -> [Download] {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: folder.path) else { return [] }
        var result: [Download] = []
        for name in names {
            let lower = name.lowercased()
            let suffix: String
            if lower.hasSuffix(".crdownload") { suffix = ".crdownload" }
            else if lower.hasSuffix(".part") { suffix = ".part" }
            else if lower.hasSuffix(".download") { suffix = ".download" }
            else { continue }
            let path = folder.appendingPathComponent(name).path
            let finalName = String(name.dropLast(suffix.count))
            var fraction = progressAttribute(path)
            var bytes = (try? fm.attributesOfItem(atPath: path)[.size] as? Int64) ?? 0
            if suffix == ".download" {
                let info = NSDictionary(contentsOfFile: path + "/Info.plist")
                if let done = info?["DownloadEntryProgressBytesSoFar"] as? Int64 {
                    bytes = done
                    if let total = info?["DownloadEntryProgressTotalToLoad"] as? Int64, total > 0 {
                        fraction = Double(done) / Double(total)
                    }
                }
            }
            result.append(Download(path: path, name: finalName, fraction: fraction.map { min(max($0, 0), 1) }, bytes: bytes))
        }
        return result.sorted { $0.name < $1.name }
    }

    nonisolated private static func progressAttribute(_ path: String) -> Double? {
        let name = "com.apple.progress.fractionCompleted"
        let length = getxattr(path, name, nil, 0, 0, 0)
        guard length > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: length)
        guard getxattr(path, name, &buffer, length, 0, 0) == length,
              let text = String(bytes: buffer, encoding: .utf8) else { return nil }
        return Double(text.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)))
    }

    /// 노치 옆 좁은 자리에 맞춘 짧은 용량 표기(예: 820KB, 12.5MB, 125MB, 1.25GB).
    static func formatBytes(_ bytes: Int64) -> String {
        let value = Double(bytes)
        switch value {
        case ..<1_000_000:
            return "\(max(Int(value / 1_000), 0))KB"
        case ..<100_000_000:
            return String(format: "%.1fMB", value / 1_000_000)
        case ..<1_000_000_000:
            return String(format: "%.0fMB", value / 1_000_000)
        default:
            return String(format: "%.2fGB", value / 1_000_000_000)
        }
    }
}
