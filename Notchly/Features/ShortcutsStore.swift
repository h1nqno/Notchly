import Foundation

/// macOS 단축어 목록을 읽고 실행한다(/usr/bin/shortcuts).
@MainActor
@Observable
final class ShortcutsStore {
    enum RunState: Equatable { case running, succeeded, failed }

    private(set) var all: [String] = []
    private(set) var isLoading = false
    private(set) var states: [String: RunState] = [:]

    @ObservationIgnored private let queue = DispatchQueue(label: "notchly.shortcuts", qos: .userInitiated)

    func reload() {
        guard !isLoading else { return }
        isLoading = true
        queue.async { [weak self] in
            let output = Self.run(["list"]).output
            let names = output.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.all = names
                    self?.isLoading = false
                }
            }
        }
    }

    func run(_ name: String) {
        guard states[name] != .running else { return }
        states[name] = .running
        queue.async { [weak self] in
            let ok = Self.run(["run", name]).status == 0
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.states[name] = ok ? .succeeded : .failed
                }
            }
            // 결과 표시는 잠시 뒤 지운다.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                MainActor.assumeIsolated {
                    if self?.states[name] != .running { self?.states[name] = nil }
                }
            }
        }
    }

    nonisolated private static func run(_ arguments: [String]) -> (status: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return (-1, "") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    }
}
