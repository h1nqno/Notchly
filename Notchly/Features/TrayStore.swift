import AppKit
import UniformTypeIdentifiers

/// 노치에 끌어다 놓은 파일을 잠시 보관한다. 파일은 복사하지 않고 위치만 기억한다.
@MainActor
@Observable
final class TrayStore {
    struct Item: Identifiable, Equatable {
        let url: URL
        var id: URL { url }
        var name: String { url.lastPathComponent }
        var icon: NSImage { NSWorkspace.shared.icon(forFile: url.path) }
    }

    private(set) var items: [Item] = []
    /// 변환 중인 파일.
    private(set) var converting: Set<URL> = []
    /// 마지막 변환 오류(잠시 표시).
    private(set) var conversionError: String?
    private let defaultsKey = "tray.paths"

    init() {
        let paths = UserDefaults.standard.stringArray(forKey: defaultsKey) ?? []
        items = paths
            .filter { FileManager.default.fileExists(atPath: $0) }
            .map { Item(url: URL(fileURLWithPath: $0)) }
    }

    func add(providers: [NSItemProvider]) {
        for provider in providers where provider.canLoadObject(ofClass: URL.self) {
            _ = provider.loadObject(ofClass: URL.self) { [weak self] url, _ in
                guard let url, url.isFileURL else { return }
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.add(url) }
                }
            }
        }
    }

    func add(_ url: URL) {
        guard !items.contains(where: { $0.url == url }) else { return }
        items.insert(Item(url: url), at: 0)
        save()
    }

    func remove(_ item: Item) {
        items.removeAll { $0 == item }
        save()
    }

    func removeAll() {
        items.removeAll()
        save()
    }

    func convert(_ item: Item, to target: FileConverter.Target) {
        guard !converting.contains(item.url) else { return }
        converting.insert(item.url)
        conversionError = nil
        let url = item.url
        Task {
            do {
                let output = try await FileConverter.convert(url, to: target)
                converting.remove(url)
                add(output)
            } catch {
                converting.remove(url)
                conversionError = "\(url.lastPathComponent): \(error.localizedDescription)"
                try? await Task.sleep(for: .seconds(4))
                conversionError = nil
            }
        }
    }

    func open(_ item: Item) { NSWorkspace.shared.open(item.url) }
    func reveal(_ item: Item) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }

    private func save() {
        UserDefaults.standard.set(items.map(\.url.path), forKey: defaultsKey)
    }
}
