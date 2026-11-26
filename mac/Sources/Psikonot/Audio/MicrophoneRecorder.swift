import AVFoundation

/// Terapistin sesini varsayılan mikrofondan tek kanal (mono) .m4a olarak kaydeder.
final class MicrophoneRecorder {
    private let engine = AVAudioEngine()
    private var file: AVAudioFile?
    let startClock = FirstBufferClock()

    func start(outputURL: URL, onLevel: @escaping @MainActor @Sendable (Float) -> Void) throws {
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.channelCount > 0, inputFormat.sampleRate > 0 else {
            throw RecorderError.noMicrophone
        }
        guard let monoFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: inputFormat.sampleRate,
            channels: 1,
            interleaved: false
        ) else {
            throw RecorderError.unsupportedFormat
        }

        let file = try AVAudioFile(
            forWriting: outputURL,
            settings: AudioFileSettings.aac(sampleRate: inputFormat.sampleRate, channels: 1),
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        self.file = file
        let meter = LevelMeter(onLevel: onLevel)

        let startClock = startClock
        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { buffer, when in
            if when.isHostTimeValid { startClock.mark(when.hostTime) }
            guard let mono = Self.downmix(buffer, to: monoFormat) else { return }
            try? file.write(from: mono)
            meter.feed(rms: AudioLevel.rms(of: mono.audioBufferList))
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            self.file = nil
            throw error
        }
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        if #available(macOS 15.0, *) { file?.close() }
        file = nil
    }

    /// Çok kanallı mikrofon dizilerini (ör. MacBook'un 3 mikrofonu) tek kanala indirir.
    private static func downmix(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let source = buffer.floatChannelData,
              let mono = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: buffer.frameLength),
              let target = mono.floatChannelData?[0] else { return nil }

        let frames = Int(buffer.frameLength)
        let channels = Int(buffer.format.channelCount)
        let scale = 1 / Float(channels)
        for frame in 0..<frames {
            var sum: Float = 0
            for channel in 0..<channels {
                sum += source[channel][frame]
            }
            target[frame] = sum * scale
        }
        mono.frameLength = buffer.frameLength
        return mono
    }
}
