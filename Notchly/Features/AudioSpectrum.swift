import Accelerate
import AudioToolbox
import CoreAudio
import Foundation

/// 재생 중인 소리를 받아 저음~고음 4개 대역의 크기(0~1)를 계산한다.
/// macOS 14.2의 Core Audio 프로세스 탭으로 시스템 출력을 듣는다("시스템 오디오 녹음" 권한 필요).
/// 소리는 분석만 하고 저장하거나 보내지 않는다.
@MainActor
@Observable
final class AudioSpectrum {
    static let bandCount = 4

    /// 대역별 크기(0~1). 캡처 중이 아니면 비어 있다.
    private(set) var levels: [Float] = []
    private(set) var isCapturing = false
    /// 권한이 없거나 지원하지 않는 macOS라 캡처할 수 없음.
    private(set) var isUnavailable = false

    @ObservationIgnored private var engine: AnyObject?

    func start() {
        guard !isCapturing, !isUnavailable else { return }
        guard #available(macOS 14.2, *) else {
            isUnavailable = true
            return
        }
        let engine = TapEngine { [weak self] levels in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.levels = levels }
            }
        }
        do {
            try engine.start()
            self.engine = engine
            isCapturing = true
        } catch {
            isUnavailable = true
        }
    }

    func stop() {
        guard isCapturing else { return }
        if #available(macOS 14.2, *) { (engine as? TapEngine)?.stop() }
        engine = nil
        isCapturing = false
        levels = []
    }
}

@available(macOS 14.2, *)
private final class TapEngine {
    enum TapError: Error { case failed(OSStatus) }

    private let onLevels: ([Float]) -> Void
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "notchly.audio-tap", qos: .userInteractive)

    // 분석 상태(오디오 큐에서만 접근)
    private let fftSize = 1024
    private lazy var fft = vDSP.FFT(log2n: vDSP_Length(log2(Double(fftSize))), radix: .radix2, ofType: DSPSplitComplex.self)
    private lazy var window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: fftSize, isHalfWindow: false)
    private var buffer: [Float] = []
    private var sampleRate: Double = 48_000
    private var peaks = [Float](repeating: 1e-6, count: AudioSpectrum.bandCount)
    private var smoothed = [Float](repeating: 0, count: AudioSpectrum.bandCount)
    private var lastEmit = Date.distantPast

    init(onLevels: @escaping ([Float]) -> Void) {
        self.onLevels = onLevels
    }

    func start() throws {
        // 1. 모든 프로세스의 출력을 듣는 스테레오 탭(소리는 그대로 들린다)
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.uuid = UUID()
        description.muteBehavior = .unmuted
        description.isPrivate = true
        description.name = "Notchly Visualizer"
        var status = AudioHardwareCreateProcessTap(description, &tapID)
        guard status == noErr else { throw TapError.failed(status) }

        // 2. 탭을 입력으로 쓰는 비공개 집합 장치
        let outputUID = try defaultOutputUID()
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Notchly Visualizer",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapDriftCompensationKey: true,
                kAudioSubTapUIDKey: description.uuid.uuidString,
            ]],
        ]
        status = AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID)
        guard status == noErr else {
            stop()
            throw TapError.failed(status)
        }

        // 3. 탭의 샘플레이트
        var format = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        if AudioObjectGetPropertyData(tapID, &address, 0, nil, &size, &format) == noErr, format.mSampleRate > 0 {
            sampleRate = format.mSampleRate
        }

        // 4. 입력 콜백
        status = AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, queue) { [weak self] _, input, _, _, _ in
            self?.consume(input)
        }
        guard status == noErr, let procID else {
            stop()
            throw TapError.failed(status)
        }
        status = AudioDeviceStart(aggregateID, procID)
        guard status == noErr else {
            stop()
            throw TapError.failed(status)
        }
    }

    func stop() {
        if aggregateID != kAudioObjectUnknown {
            if let procID {
                AudioDeviceStop(aggregateID, procID)
                AudioDeviceDestroyIOProcID(aggregateID, procID)
            }
            AudioHardwareDestroyAggregateDevice(aggregateID)
        }
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        procID = nil
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
    }

    private func defaultOutputUID() throws -> String {
        var deviceID = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID)
        guard status == noErr else { throw TapError.failed(status) }

        var uid: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        address.mSelector = kAudioDevicePropertyDeviceUID
        status = AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &uid)
        guard status == noErr, let uid else { throw TapError.failed(status) }
        return uid.takeRetainedValue() as String
    }

    // MARK: 분석

    private func consume(_ input: UnsafePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
        guard let first = buffers.first, let data = first.mData else { return }
        let channels = Int(max(first.mNumberChannels, 1))
        let count = Int(first.mDataByteSize) / MemoryLayout<Float>.size
        let samples = data.assumingMemoryBound(to: Float.self)
        // 여러 채널이 섞여 있으면 첫 채널만 쓴다(분석용이라 충분하다).
        var index = 0
        while index < count {
            buffer.append(samples[index])
            index += channels
        }
        while buffer.count >= fftSize {
            analyze(Array(buffer.prefix(fftSize)))
            buffer.removeFirst(fftSize / 2)
        }
    }

    private func analyze(_ frame: [Float]) {
        guard let fft else { return }
        let half = fftSize / 2
        let windowed = vDSP.multiply(frame, window)
        var real = [Float](repeating: 0, count: half)
        var imag = [Float](repeating: 0, count: half)
        var power = [Float](repeating: 0, count: half)
        real.withUnsafeMutableBufferPointer { realPtr in
            imag.withUnsafeMutableBufferPointer { imagPtr in
                var split = DSPSplitComplex(realp: realPtr.baseAddress!, imagp: imagPtr.baseAddress!)
                windowed.withUnsafeBufferPointer { pointer in
                    pointer.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(half))
                    }
                }
                fft.forward(input: split, output: &split)
                vDSP.squareMagnitudes(split, result: &power)
            }
        }

        // 저음 / 중저음 / 중고음 / 고음
        let edges: [Double] = [40, 250, 1_000, 4_000, 12_000]
        let binWidth = sampleRate / Double(fftSize)
        var levels = [Float](repeating: 0, count: AudioSpectrum.bandCount)
        let total = power.reduce(0, +)
        for band in 0..<AudioSpectrum.bandCount {
            let low = max(1, Int(edges[band] / binWidth))
            let high = min(half - 1, max(low + 1, Int(edges[band + 1] / binWidth)))
            let energy = power[low...high].reduce(0, +) / Float(high - low + 1)
            // 대역마다 최근 최댓값으로 나눠 볼륨과 관계없이 움직이게 한다.
            peaks[band] = max(peaks[band] * 0.995, energy, 1e-6)
            var level = sqrt(energy / peaks[band])
            if total < 1e-5 { level = 0 } // 무음
            // 빨리 오르고 천천히 내려온다.
            smoothed[band] = max(level, smoothed[band] * 0.82)
            levels[band] = min(max(smoothed[band], 0), 1)
        }

        let now = Date()
        guard now.timeIntervalSince(lastEmit) >= 1.0 / 30 else { return }
        lastEmit = now
        onLevels(levels)
    }
}
