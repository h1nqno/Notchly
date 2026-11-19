import ServiceManagement
import SwiftUI

/// 메뉴 막대 아이콘을 눌렀을 때 뜨는 설정 창.
struct SettingsMenuView: View {
    @AppStorage("hud.volume") private var volumeHUD = true
    @AppStorage("hud.brightness") private var brightnessHUD = true
    @AppStorage("hud.power") private var powerHUD = true
    @AppStorage("hud.bluetooth") private var bluetoothHUD = true
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Notchly")
                .font(.headline)

            GroupBox("노치 알림") {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("볼륨", isOn: $volumeHUD)
                    Toggle("밝기", isOn: $brightnessHUD)
                    Toggle("충전기 연결", isOn: $powerHUD)
                    Toggle("블루투스 오디오 기기", isOn: $bluetoothHUD)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            Toggle("로그인 시 실행", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, enabled in
                    do {
                        if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                    } catch {
                        launchAtLogin = SMAppService.mainApp.status == .enabled
                    }
                }

            Divider()

            HStack {
                Text("v\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("종료") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .padding(14)
        .frame(width: 260)
    }
}
