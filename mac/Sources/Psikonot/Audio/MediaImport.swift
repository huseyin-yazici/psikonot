import AVFoundation
import UniformTypeIdentifiers

/// İçe aktarılan dosyayı tanır: ses dosyası mı, video mu (Zoom kaydı .mp4, iPhone .mov).
/// Videodan yalnızca ses alınır; görüntü Psikonot'a hiç kopyalanmaz.
enum MediaImport {
    /// Seçme penceresinde ve sürükle-bırakta kabul edilen türler.
    static let acceptedTypes: [UTType] = [.audio, .movie]

    static func isAccepted(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return acceptedTypes.contains { type.conforms(to: $0) }
    }

    static func isVideo(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .movie) && !type.conforms(to: .audio)
    }

    /// Dosyadaki sesin süresi. Okunamıyorsa ya da ses yoksa nil.
    static func audioDuration(of url: URL) async -> TimeInterval? {
        if !isVideo(url) {
            guard let file = try? AVAudioFile(forReading: url), file.fileFormat.sampleRate > 0 else { return nil }
            return Double(file.length) / file.fileFormat.sampleRate
        }
        let asset = AVURLAsset(url: url)
        guard let tracks = try? await asset.loadTracks(withMediaType: .audio), !tracks.isEmpty,
              let duration = try? await asset.load(.duration), duration.seconds.isFinite, duration.seconds > 0
        else { return nil }
        return duration.seconds
    }

    /// Videonun ses izini AAC (.m4a) olarak yazar. 50 dakikalık bir kayıt birkaç saniye sürer.
    static func extractAudio(from url: URL, to output: URL) async throws {
        let asset = AVURLAsset(url: url)
        guard try await !asset.loadTracks(withMediaType: .audio).isEmpty else { throw MediaImportError.noAudio }
        guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw MediaImportError.cannotExport
        }
        if #available(macOS 15.0, *) {
            try await export.export(to: output, as: .m4a)
        } else {
            export.outputURL = output
            export.outputFileType = .m4a
            await export.export()
            if let error = export.error { throw error }
            guard export.status == .completed else { throw MediaImportError.cannotExport }
        }
    }
}

enum MediaImportError: LocalizedError {
    case noAudio
    case cannotExport

    var errorDescription: String? {
        switch self {
        case .noAudio: return "Videoda ses yok."
        case .cannotExport: return "Videodaki ses ayrılamadı."
        }
    }
}
