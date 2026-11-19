import AppKit
import AudioToolbox
import CoreAudio
import CoreBluetooth
import IOBluetooth
import IOKit.ps

// MARK: - 볼륨

/// 기본 출력 장치의 볼륨·음소거 변화를 감지한다.
final class VolumeMonitor {
    var onChange: ((Float, Bool) -> Void)?

    private var deviceID = AudioObjectID(kAudioObjectUnknown)
    private var deviceListener: AudioObjectPropertyListenerBlock?
    private var volumeListener: AudioObjectPropertyListenerBlock?

    private var defaultDeviceAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
    private var volumeAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
    )
    private var muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
    )

    func start() {
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.attachToDefaultDevice()
        }
        deviceListener = listener
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultDeviceAddress, .main, listener)
        attachToDefaultDevice()
    }

    private func attachToDefaultDevice() {
        if let volumeListener, deviceID != kAudioObjectUnknown {
            AudioObjectRemovePropertyListenerBlock(deviceID, &volumeAddress, .main, volumeListener)
            AudioObjectRemovePropertyListenerBlock(deviceID, &muteAddress, .main, volumeListener)
        }

        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &defaultDeviceAddress, 0, nil, &size, &id) == noErr else { return }
        deviceID = id

        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self else { return }
            self.onChange?(self.volume(), self.isMuted())
        }
        volumeListener = listener
        AudioObjectAddPropertyListenerBlock(id, &volumeAddress, .main, listener)
        AudioObjectAddPropertyListenerBlock(id, &muteAddress, .main, listener)
    }

    private func volume() -> Float {
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        AudioObjectGetPropertyData(deviceID, &volumeAddress, 0, nil, &size, &value)
        return value
    }

    private func isMuted() -> Bool {
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectHasProperty(deviceID, &muteAddress) else { return false }
        AudioObjectGetPropertyData(deviceID, &muteAddress, 0, nil, &size, &value)
        return value != 0
    }
}

// MARK: - 밝기

/// 내장 디스플레이 밝기 변화를 감지한다.
/// 공개 API가 없어 DisplayServices(비공개 프레임워크)를 읽기 전용으로 사용하며, 없으면 조용히 비활성화된다.
/// 자동 밝기의 느린 변화는 무시하고 키 입력처럼 한 번에 크게 바뀐 경우만 알린다.
final class BrightnessMonitor {
    var onChange: ((Float) -> Void)?

    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private var getBrightness: GetBrightness?
    private var last: Float?
    private var timer: Timer?

    func start() {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
              let symbol = dlsym(handle, "DisplayServicesGetBrightness") else { return }
        getBrightness = unsafeBitCast(symbol, to: GetBrightness.self)
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            self?.poll()
        }
    }

    private func poll() {
        guard let getBrightness, let display = Self.builtInDisplay() else { return }
        var value: Float = 0
        guard getBrightness(display, &value) == 0 else { return }
        defer { last = value }
        guard let last else { return }
        if abs(value - last) >= 0.03 { onChange?(value) }
    }

    private static func builtInDisplay() -> CGDirectDisplayID? {
        var count: UInt32 = 0
        var displays = [CGDirectDisplayID](repeating: 0, count: 8)
        guard CGGetOnlineDisplayList(8, &displays, &count) == .success else { return nil }
        return displays.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }
}

// MARK: - 전원

/// 배터리 잔량과 충전기 연결 상태.
@MainActor
@Observable
final class PowerMonitor {
    private(set) var level: Int?
    private(set) var isCharging = false
    private(set) var isPluggedIn = false

    @ObservationIgnored var onPlugChange: ((Int, Bool) -> Void)?
    @ObservationIgnored private var source: CFRunLoopSource?

    func start() {
        read(notify: false)
        let context = Unmanaged.passUnretained(self).toOpaque()
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let monitor = Unmanaged<PowerMonitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.read(notify: true) }
        }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode) }
    }

    private func read(notify: Bool) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for item in list {
            guard let description = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType else { continue }
            let current = description[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = description[kIOPSMaxCapacityKey] as? Int ?? 100
            let plugged = description[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let newLevel = max > 0 ? Int((Double(current) / Double(max) * 100).rounded()) : current
            let wasPlugged = isPluggedIn
            level = newLevel
            isCharging = description[kIOPSIsChargingKey] as? Bool ?? false
            isPluggedIn = plugged
            if notify && plugged != wasPlugged { onPlugChange?(newLevel, plugged) }
            return
        }
    }
}

// MARK: - 블루투스

/// 오디오 기기(AirPods, 헤드폰 등)의 연결·해제를 감지한다.
/// IOBluetooth는 권한이 정해지지 않았을 때 메인 스레드를 막고 기다리므로,
/// 권한 요청은 CoreBluetooth로 비동기로 하고 허용된 뒤에만 감시를 시작한다.
final class BluetoothMonitor: NSObject, CBCentralManagerDelegate {
    struct Event {
        let name: String
        let address: String
        let connected: Bool
        /// 앱 시작 직후 이미 연결돼 있던 기기(알림은 띄우지 않고 상태만 반영).
        let isInitial: Bool
    }

    var onChange: ((Event) -> Void)?

    private var connectNotification: IOBluetoothUserNotification?
    private var startDate = Date()
    private var permissionManager: CBCentralManager?

    func start() {
        switch CBManager.authorization {
        case .allowedAlways:
            beginMonitoring()
        case .notDetermined:
            // 권한 창이 비동기로 뜨고, 결과는 centralManagerDidUpdateState로 온다.
            permissionManager = CBCentralManager(delegate: self, queue: .main)
        default:
            break
        }
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard CBManager.authorization == .allowedAlways, connectNotification == nil else { return }
        permissionManager = nil
        beginMonitoring()
    }

    private func beginMonitoring() {
        startDate = Date()
        connectNotification = IOBluetoothDevice.register(
            forConnectNotifications: self,
            selector: #selector(deviceConnected(_:device:))
        )
    }

    @objc private func deviceConnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        device.register(forDisconnectNotification: self, selector: #selector(deviceDisconnected(_:device:)))
        guard Self.isAudio(device) else { return }
        // 앱 시작 직후에는 이미 연결된 기기 목록이 한꺼번에 들어온다.
        let initial = Date().timeIntervalSince(startDate) < 3
        onChange?(Event(name: device.name ?? "블루투스 기기", address: device.addressString ?? "", connected: true, isInitial: initial))
    }

    @objc private func deviceDisconnected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        notification.unregister()
        guard Self.isAudio(device) else { return }
        onChange?(Event(name: device.name ?? "블루투스 기기", address: device.addressString ?? "", connected: false, isInitial: false))
    }

    private static func isAudio(_ device: IOBluetoothDevice) -> Bool {
        device.deviceClassMajor == BluetoothDeviceClassMajor(kBluetoothDeviceClassMajorAudio)
    }
}
