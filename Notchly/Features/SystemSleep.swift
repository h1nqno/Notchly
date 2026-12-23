import CoreGraphics
import Foundation
import IOKit
import IOKit.pwr_mgt

/// 맥의 잠자기를 막는 시스템 스위치 두 가지.
enum SystemSleep {
    // MARK: 덮개 스위치(권한 불필요)

    /// "덮개를 닫으면 잠들기"를 끄거나 되돌린다. 맥 전체에 하나뿐인 값이고 프로세스가 끝나도 남는다.
    /// macOS의 powerd도 같은 값을 쓰면서 상황에 따라 지우므로, 켜 둔 동안 주기적으로 다시 적용해야 한다.
    /// 덮인 채로 지워지면 그 즉시 잠들기 때문에 이것만으로는 완전하지 않다.
    static func setLidSleepDisabled(_ disabled: Bool) {
        withRootDomain { service in
            var connect: io_connect_t = 0
            guard IOServiceOpen(service, mach_task_self_, 0, &connect) == KERN_SUCCESS else { return }
            defer { IOServiceClose(connect) }
            var input: UInt64 = disabled ? 1 : 0
            IOConnectCallScalarMethod(connect, UInt32(kPMSetClamshellSleepState), &input, 1, nil, nil)
        }
    }

    // MARK: 전체 잠자기 스위치(관리자 권한 필요)

    /// `pmset disablesleep`. 덮개, 배터리, 충전기와 상관없이 모든 잠자기를 막는다. 재시동해도 남는다.
    /// 설정 파일(sudoers)에 이 명령만 암호 없이 허용해 두었을 때 성공한다.
    static func setAllSleepDisabled(_ disabled: Bool) -> Bool {
        run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", disabled ? "1" : "0"])
    }

    /// 지금 전체 잠자기가 막혀 있는지.
    static var isAllSleepDisabled: Bool {
        withRootDomain { service in
            IORegistryEntryCreateCFProperty(service, "SleepDisabled" as CFString, nil, 0)?.takeRetainedValue() as? Bool
        } ?? false
    }

    /// 앱이 비정상 종료돼도 전체 잠자기를 되돌리는 셸 스크립트($1은 앱의 PID).
    static let watchdogScript =
        #"while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 5; done; /usr/bin/sudo -n /usr/bin/pmset -a disablesleep 0"#

    static func startWatchdog() -> Process? {
        launch("/bin/sh", ["-c", watchdogScript, "notchly-watchdog", "\(ProcessInfo.processInfo.processIdentifier)"])
    }

    // MARK: 덮개와 화면

    static var isLidClosed: Bool {
        withRootDomain { service in
            IORegistryEntryCreateCFProperty(service, kAppleClamshellStateKey as CFString, nil, 0)?.takeRetainedValue() as? Bool
        } ?? false
    }

    /// 덮개를 여닫을 때 메인 스레드에서 부른다. 앱이 끝날 때까지 유지된다.
    static func observeLid(_ handler: @escaping () -> Void) {
        final class Box { let handler: () -> Void; init(_ handler: @escaping () -> Void) { self.handler = handler } }
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        IONotificationPortSetDispatchQueue(port, .main)
        withRootDomain { service in
            var notification: io_object_t = 0
            IOServiceAddInterestNotification(port, service, kIOGeneralInterest, { context, _, _, _ in
                guard let context else { return }
                Unmanaged<Box>.fromOpaque(context).takeUnretainedValue().handler()
            }, Unmanaged.passRetained(Box(handler)).toOpaque(), &notification)
        }
    }

    private static var onlineDisplays: ArraySlice<CGDirectDisplayID> {
        var count: UInt32 = 0
        var displays = [CGDirectDisplayID](repeating: 0, count: 8)
        guard CGGetOnlineDisplayList(8, &displays, &count) == .success else { return [] }
        return displays.prefix(Int(count))
    }

    /// 덮은 채 외부 화면으로 쓸 수 있는 상태. 이때는 macOS가 내장 화면만 알아서 끈다.
    static var hasExternalDisplay: Bool { onlineDisplays.contains { CGDisplayIsBuiltin($0) == 0 } }

    /// 내장 화면만 켜져 있으면 끈다.
    static func turnOffBuiltInDisplay() {
        guard !hasExternalDisplay, onlineDisplays.contains(where: { CGDisplayIsAsleep($0) == 0 }) else { return }
        run("/usr/bin/pmset", ["displaysleepnow"])
    }

    static func sleepNow() { run("/usr/bin/pmset", ["sleepnow"]) }

    // MARK: 권한

    /// `pmset disablesleep` 0과 1만 암호 없이 실행하도록 허용하는 규칙.
    enum Permission {
        static let path = "/etc/sudoers.d/notchly"

        static var isGranted: Bool { FileManager.default.fileExists(atPath: path) }

        static var rule: String {
            "#\(getuid()) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1"
        }

        /// 문법을 검사한 뒤에만 설치한다(잘못된 sudoers 파일은 sudo 전체를 막는다).
        static var installScript: String {
            """
            set -e
            t=$(/usr/bin/mktemp /private/tmp/notchly.XXXXXX)
            trap '/bin/rm -f "$t"' EXIT
            printf '%s\\n' '\(rule)' > "$t"
            /usr/sbin/visudo -cf "$t"
            /usr/bin/install -o root -g wheel -m 0440 "$t" \(path)
            """
        }

        static let removeScript = "/usr/bin/pmset -a disablesleep 0; /bin/rm -f \(path)"

        static func grant() async {
            await runAsAdmin(installScript, prompt: "맥북을 덮어도 잠들지 않게 하려면 관리자 권한이 필요해요. 한 번만 허용하면 다음부터는 묻지 않아요.")
        }

        static func revoke() async {
            await runAsAdmin(removeScript, prompt: "Notchly의 잠자기 제어 권한을 제거해요.")
        }

        /// macOS 암호 창을 띄우고 관리자로 실행한다. 암호는 macOS가 받고 앱에는 전달되지 않는다.
        private static func runAsAdmin(_ script: String, prompt: String) async {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    run("/usr/bin/osascript", [
                        "-e", "on run argv",
                        "-e", "do shell script (item 1 of argv) with prompt (item 2 of argv) with administrator privileges",
                        "-e", "end run",
                        script, prompt,
                    ])
                    continuation.resume()
                }
            }
        }
    }

    // MARK: 내부

    @discardableResult
    private static func run(_ path: String, _ arguments: [String]) -> Bool {
        guard let process = launch(path, arguments) else { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    private static func launch(_ path: String, _ arguments: [String]) -> Process? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        return process
    }

    @discardableResult
    private static func withRootDomain<T>(_ body: (io_service_t) -> T?) -> T? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != IO_OBJECT_NULL else { return nil }
        defer { IOObjectRelease(service) }
        return body(service)
    }
}
