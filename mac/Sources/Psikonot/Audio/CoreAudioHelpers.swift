import AVFoundation
import CoreAudio
import QuartzCore

enum RecorderError: LocalizedError {
    case coreAudio(OSStatus, String)
    case noMicrophone
    case unsupportedFormat

    var errorDescription: String? {
        switch self {
        case let .coreAudio(status, step):
            return "\(step) başarısız oldu (Core Audio kodu \(status))."
        case .noMicrophone:
            return "Kullanılabilir bir mikrofon bulunamadı."
        case .unsupportedFormat:
            return "Ses biçimi desteklenmiyor."
        }
    }
}

func check(_ status: OSStatus, _ step: String) throws {
    guard status == noErr else { throw RecorderError.coreAudio(status, step) }
}

extension AudioObjectID {
    static let system = AudioObjectID(kAudioObjectSystemObject)
    static let unknown = AudioObjectID(kAudioObjectUnknown)

    private func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
    }

    /// Yalnızca sayı ve C yapıları gibi düz değerler için (CFString için `readString`).
    func read<T: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, initial: T) throws -> T {
        var address = address(selector)
        var size = UInt32(MemoryLayout<T>.size)
        var value = initial
        try check(AudioObjectGetPropertyData(self, &address, 0, nil, &size, &value), "Ses özelliği okuma")
        return value
    }

    func readString(_ selector: AudioObjectPropertySelector) throws -> String {
        var address = address(selector)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var value: Unmanaged<CFString>?
        try check(AudioObjectGetPropertyData(self, &address, 0, nil, &size, &value), "Ses özelliği okuma")
        return value?.takeRetainedValue() as String? ?? ""
    }

    func readObjectList(_ selector: AudioObjectPropertySelector) throws -> [AudioObjectID] {
        var address = address(selector)
        var size: UInt32 = 0
        try check(AudioObjectGetPropertyDataSize(self, &address, 0, nil, &size), "Ses listesi okuma")
        let count = Int(size) / MemoryLayout<AudioObjectID>.stride
        guard count > 0 else { return [] }
        var objects = [AudioObjectID](repeating: .unknown, count: count)
        try check(AudioObjectGetPropertyData(self, &address, 0, nil, &size, &objects), "Ses listesi okuma")
        return objects
    }

    /// Bir işlemin (pid) Core Audio'daki karşılığı.
    static func processObject(for pid: pid_t) throws -> AudioObjectID {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var pid = pid
        var object = AudioObjectID.unknown
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        try check(
            AudioObjectGetPropertyData(.system, &address, UInt32(MemoryLayout<pid_t>.size), &pid, &size, &object),
            "İşlem bulma"
        )
        return object
    }
}

enum AudioFileSettings {
    /// Konuşma için yeterli, yüklemesi hızlı AAC (.m4a) ayarları.
    static func aac(sampleRate: Double, channels: AVAudioChannelCount) -> [String: Any] {
        [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
    }
}

enum AudioConversion {
    /// Kaydı Whisper'ın beklediği biçime (16 kHz, mono, 16 bit WAV) çevirip geçici bir dosyaya yazar.
    ///
    /// Neden gerekli: Whisper bir MP3'ü doğrudan okuduğunda bazı kısa cümleleri atladı
    /// (gerçek bir kayıtta üç soru kayboldu); aynı kayıt bu dönüşümden sonra eksiksiz çevrildi.
    /// Çağıran, iş bitince dosyayı silmelidir.
    static func whisperInput(from url: URL) throws -> URL {
        let input = try AVAudioFile(forReading: url)
        guard let outputFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: input.processingFormat, to: outputFormat) else {
            throw RecorderError.unsupportedFormat
        }
        converter.downmix = true

        let outputURL = FileManager.default.temporaryDirectory
            .appending(path: "psikonot-\(UUID().uuidString).wav")
        let output = try AVAudioFile(
            forWriting: outputURL,
            settings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
            ],
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )

        let chunk: AVAudioFrameCount = 32_768
        guard let inputBuffer = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: chunk) else {
            throw RecorderError.unsupportedFormat
        }
        let outputCapacity = AVAudioFrameCount(Double(chunk) * 16_000 / input.processingFormat.sampleRate) + 4_096
        var reachedEnd = false

        do {
            while true {
                guard let outputBuffer = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: outputCapacity) else {
                    throw RecorderError.unsupportedFormat
                }
                var conversionError: NSError?
                let status = converter.convert(to: outputBuffer, error: &conversionError) { _, inputStatus in
                    if reachedEnd {
                        inputStatus.pointee = .endOfStream
                        return nil
                    }
                    do {
                        try input.read(into: inputBuffer, frameCount: chunk)
                    } catch {
                        reachedEnd = true
                    }
                    if reachedEnd || inputBuffer.frameLength == 0 {
                        reachedEnd = true
                        inputStatus.pointee = .endOfStream
                        return nil
                    }
                    inputStatus.pointee = .haveData
                    return inputBuffer
                }
                if let conversionError { throw conversionError }
                if outputBuffer.frameLength > 0 { try output.write(from: outputBuffer) }
                if status == .endOfStream || status == .error { break }
            }
        } catch {
            try? FileManager.default.removeItem(at: outputURL)
            throw error
        }
        return outputURL
    }
}

enum AudioLevel {
    /// Float32 bir ses tamponunun RMS değeri.
    static func rms(of list: UnsafePointer<AudioBufferList>) -> Float {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
        var sum: Float = 0
        var count = 0
        for buffer in buffers {
            guard let data = buffer.mData else { continue }
            let samples = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
            let pointer = data.assumingMemoryBound(to: Float.self)
            for index in 0..<samples {
                sum += pointer[index] * pointer[index]
            }
            count += samples
        }
        return count > 0 ? (sum / Float(count)).squareRoot() : 0
    }

    /// RMS değerini göstergede kullanılacak 0...1 aralığına çevirir (-50 dB ile 0 dB arası).
    static func normalized(_ rms: Float) -> Float {
        guard rms > 0 else { return 0 }
        let decibels = 20 * log10(rms)
        return min(max((decibels + 50) / 50, 0), 1)
    }
}

/// Bir kanalın ilk ses tamponunun geldiği an (saniye, makine saati). İki kanalı
/// metin dökümünde aynı zaman çizelgesine oturtmak için kullanılır.
final class FirstBufferClock: @unchecked Sendable {
    private let lock = NSLock()
    private var hostTime: UInt64 = 0

    func mark(_ time: UInt64) {
        lock.lock()
        if hostTime == 0, time != 0 { hostTime = time }
        lock.unlock()
    }

    var seconds: Double? {
        lock.lock()
        defer { lock.unlock() }
        return hostTime == 0 ? nil : AVAudioTime.seconds(forHostTime: hostTime)
    }
}

/// Ses iş parçacığından gelen seviyeleri saniyede ~12 kez ana iş parçacığına iletir.
final class LevelMeter {
    private let onLevel: @MainActor @Sendable (Float) -> Void
    private var peak: Float = 0
    private var lastEmit: CFTimeInterval = 0

    init(onLevel: @escaping @MainActor @Sendable (Float) -> Void) {
        self.onLevel = onLevel
    }

    func feed(rms: Float) {
        peak = max(peak, rms)
        let now = CACurrentMediaTime()
        guard now - lastEmit >= 0.08 else { return }
        let level = AudioLevel.normalized(peak)
        peak = 0
        lastEmit = now
        let onLevel = onLevel
        Task { @MainActor in onLevel(level) }
    }
}
