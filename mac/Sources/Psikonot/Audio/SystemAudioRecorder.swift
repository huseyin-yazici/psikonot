import AVFoundation
import CoreAudio

/// Danışanın sesini, yani görüşme uygulamasının bilgisayardan çaldığı sesi kaydeder.
///
/// macOS 14.4+ Core Audio "process tap" kullanır: ekran kaydı izni gerekmez, yalnızca
/// "Sistem sesi kaydı" izni istenir. Mikrofon ayrı kaydedildiği için iki kanal hiç
/// karışmaz; konuşmacı ayrımını yapay zekâya bırakmamız gerekmez.
///
/// Not: Kullanıcı izni reddederse macOS hata vermez, sessizlik gönderir. Bu yüzden
/// arayüz "danışan sesi gelmiyor" uyarısını seviyeye bakarak gösterir.
final class SystemAudioRecorder {
    private var tapID = AudioObjectID.unknown
    private var aggregateID = AudioObjectID.unknown
    private var ioProcID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "com.psikonot.system-audio", qos: .userInitiated)
    private let writer = Writer()
    let startClock = FirstBufferClock()

    /// Dosyaya yalnızca `queue` üzerinden erişilir; kapanış sırasını güvenceye alır.
    private final class Writer {
        var file: AVAudioFile?
        var meter: LevelMeter?

        func close() {
            if #available(macOS 15.0, *) { file?.close() }
            file = nil
            meter = nil
        }
    }

    func start(source: AudioSource, outputURL: URL, onLevel: @escaping @MainActor @Sendable (Float) -> Void) throws {
        do {
            try startTap(source: source, outputURL: outputURL, onLevel: onLevel)
        } catch {
            stop()
            throw error
        }
    }

    func stop() {
        if aggregateID != .unknown {
            if let ioProcID {
                AudioDeviceStop(aggregateID, ioProcID)
                AudioDeviceDestroyIOProcID(aggregateID, ioProcID)
            }
            AudioHardwareDestroyAggregateDevice(aggregateID)
        }
        ioProcID = nil
        aggregateID = .unknown

        if tapID != .unknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = .unknown
        }

        let writer = writer
        queue.sync { writer.close() }
    }

    private func startTap(source: AudioSource, outputURL: URL, onLevel: @escaping @MainActor @Sendable (Float) -> Void) throws {
        let description: CATapDescription
        switch source {
        case .allSystemAudio:
            // Psikonot'un kendi seslerini (ör. bildirim) dışarıda bırak.
            let own = (try? AudioObjectID.processObject(for: ProcessInfo.processInfo.processIdentifier))
                .flatMap { $0 == .unknown ? nil : [$0] } ?? []
            description = CATapDescription(stereoGlobalTapButExcludeProcesses: own)
        case let .app(app):
            description = CATapDescription(stereoMixdownOfProcesses: app.processObjects)
        }
        description.name = "Psikonot seans kaydı"
        description.isPrivate = true
        description.muteBehavior = .unmuted

        try check(AudioHardwareCreateProcessTap(description, &tapID), "Bilgisayar sesine bağlanma")

        var streamDescription = try tapID.read(kAudioTapPropertyFormat, initial: AudioStreamBasicDescription())

        // Tap'i okuyabilmek için onu içeren özel (başka uygulamalara görünmeyen) bir
        // toplu ses aygıtı oluşturulur. Bilerek hiçbir çıkış aygıtı eklenmez: saat çıkış
        // aygıtından gelirse, Bluetooth kulaklık mikrofon açılınca 16 kHz'e geçtiğinde
        // kayıt hızı da değişir ve danışanın sesi hızlanmış kaydedilir.
        let configuration: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Psikonot Seans Kaydı",
            kAudioAggregateDeviceUIDKey: "com.psikonot.tap.\(UUID().uuidString)",
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapDriftCompensationKey: true,
                    kAudioSubTapUIDKey: description.uuid.uuidString,
                ],
            ],
        ]
        try check(
            AudioHardwareCreateAggregateDevice(configuration as CFDictionary, &aggregateID),
            "Kayıt aygıtı oluşturma"
        )

        // Dosyayı aygıtın gerçekte çalıştığı hızla yaz; tap'in bildirdiği hızla değil.
        let deviceRate = try aggregateID.read(kAudioDevicePropertyNominalSampleRate, initial: Float64(0))
        if deviceRate > 0 { streamDescription.mSampleRate = deviceRate }
        guard let format = AVAudioFormat(streamDescription: &streamDescription) else {
            throw RecorderError.unsupportedFormat
        }

        let file = try AVAudioFile(
            forWriting: outputURL,
            settings: AudioFileSettings.aac(sampleRate: format.sampleRate, channels: format.channelCount),
            commonFormat: .pcmFormatFloat32,
            interleaved: format.isInterleaved
        )
        let writer = writer
        queue.sync {
            writer.file = file
            writer.meter = LevelMeter(onLevel: onLevel)
        }

        try check(
            AudioDeviceCreateIOProcIDWithBlock(&ioProcID, aggregateID, queue) { [startClock] _, inputData, inputTime, _, _ in
                startClock.mark(inputTime.pointee.mHostTime)
                guard let file = writer.file,
                      let buffer = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: inputData, deallocator: nil)
                else { return }
                try? file.write(from: buffer)
                writer.meter?.feed(rms: AudioLevel.rms(of: inputData))
            },
            "Ses akışı oluşturma"
        )
        try check(AudioDeviceStart(aggregateID, ioProcID), "Bilgisayar sesi kaydını başlatma")
    }
}
