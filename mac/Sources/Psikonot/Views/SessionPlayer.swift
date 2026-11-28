import AVFoundation
import QuartzCore

/// Seansın sesini tek bir zaman çizgisinde çalar. Online seansta iki kanal (mikrofon ve
/// bilgisayar sesi) aynı anda, aradaki başlama farkı (`clientChannelOffset`) hesaba katılarak
/// çalınır; böylece döküm zamanlarıyla birebir örtüşür.
@MainActor
final class SessionPlayer: ObservableObject {
    struct Track {
        let url: URL
        /// Zaman çizgisinde dosyanın başladığı an (sn). Dosya içi zaman = çizgi zamanı − offset.
        let offset: Double
    }

    @Published private(set) var currentTime: Double = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var duration: Double = 0
    @Published private(set) var isAvailable = false

    let tracks: [Track]
    private var players: [(player: AVAudioPlayer, offset: Double)] = []
    private var isLoaded = false
    private var timer: Timer?
    /// Çalmaya başlanan çizgi zamanı ve o anki saat.
    private var anchor: (time: Double, clock: CFTimeInterval) = (0, 0)
    /// Çalma, iki dosyanın aynı anda başlaması için çok kısa bir gecikmeyle başlar.
    private static let startLead: Double = 0.06

    init(tracks: [Track]) {
        self.tracks = tracks.filter { FileManager.default.fileExists(atPath: $0.url.path) }
    }

    /// Dosyaları açar. Görünüm ilk çizildiğinde çağrılır; init'i hafif tutmak için ayrı.
    func load() {
        guard !isLoaded else { return }
        isLoaded = true
        players = tracks.compactMap { track in
            guard let player = try? AVAudioPlayer(contentsOf: track.url) else { return nil }
            player.prepareToPlay()
            return (player, track.offset)
        }
        duration = players.map { $0.player.duration + $0.offset }.max() ?? 0
        isAvailable = !players.isEmpty && duration > 0
    }

    func toggle() {
        isPlaying ? pause() : play()
    }

    /// Verilen andan (yoksa kaldığı yerden) çalar.
    func play(from time: Double? = nil) {
        load()
        guard isAvailable else { return }
        var start = min(max(0, time ?? currentTime), duration)
        if start >= duration - 0.25 { start = 0 } // Sona gelmişse baştan.
        stopPlayers()

        let base = players[0].player.deviceCurrentTime + Self.startLead
        for (player, offset) in players {
            let fileTime = start - offset
            guard fileTime < player.duration else { continue }
            if fileTime >= 0 {
                player.currentTime = fileTime
                player.play(atTime: base)
            } else {
                // Bu kanal çizgide daha geç başlıyor: o ana kadar bekle.
                player.currentTime = 0
                player.play(atTime: base - fileTime)
            }
        }
        anchor = (start, CACurrentMediaTime() + Self.startLead)
        currentTime = start
        isPlaying = true
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func pause() {
        guard isPlaying else { return }
        currentTime = position
        stopPlayers()
        isPlaying = false
    }

    /// Çalıyorsa o andan devam eder; duruyorsa yalnızca konumu değiştirir.
    func seek(to time: Double) {
        if isPlaying {
            play(from: time)
        } else {
            currentTime = min(max(0, time), duration)
        }
    }

    func stop() {
        stopPlayers()
        isPlaying = false
    }

    private var position: Double {
        min(duration, anchor.time + max(0, CACurrentMediaTime() - anchor.clock))
    }

    private func tick() {
        guard isPlaying else { return }
        let now = position
        if now >= duration {
            stop()
            currentTime = 0
        } else {
            currentTime = now
        }
    }

    private func stopPlayers() {
        timer?.invalidate()
        timer = nil
        for (player, _) in players { player.stop() }
    }

    #if DEBUG
    /// Yalnızca ekran görüntüsü için: ses dosyası olmadan süre ve konum.
    func loadPreview(duration: Double, at time: Double) {
        isLoaded = true
        self.duration = duration
        currentTime = time
        isAvailable = true
    }
    #endif
}

/// Ses dosyalarından zaman şeridi için kısa bir ses yüksekliği özeti çıkarır.
enum Waveform {
    /// `count` parçaya bölünmüş çizgide her parçanın ses yüksekliği (0…1).
    /// Uzun seanslarda birkaç saniye sürebilir; arka planda çağrılmalı.
    nonisolated static func buckets(tracks: [SessionPlayer.Track], duration: Double, count: Int) -> [Float] {
        guard duration > 0, count > 0 else { return [] }
        var sums = [Double](repeating: 0, count: count)
        var counts = [Int](repeating: 0, count: count)
        var peaks = [Float](repeating: 0, count: count)

        for track in tracks {
            guard let file = try? AVAudioFile(forReading: track.url) else { continue }
            let format = file.processingFormat
            let rate = format.sampleRate
            let chunk: AVAudioFrameCount = 1 << 16
            guard rate > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { continue }
            for index in 0..<count { sums[index] = 0; counts[index] = 0 }

            var position: AVAudioFramePosition = 0
            // Saniyede ~1.500 örnek yeter; şeridin bir parçası 50 dakikalık seansta ~17 saniye.
            let step = max(1, Int(rate / 1500))
            while position < file.length {
                do { try file.read(into: buffer, frameCount: chunk) } catch { break }
                let frames = Int(buffer.frameLength)
                guard frames > 0, let samples = buffer.floatChannelData?[0] else { break }
                var frame = 0
                while frame < frames {
                    let time = Double(position + AVAudioFramePosition(frame)) / rate + track.offset
                    let bucket = Int(time / duration * Double(count))
                    if bucket >= 0, bucket < count {
                        let value = Double(samples[frame])
                        sums[bucket] += value * value
                        counts[bucket] += 1
                    }
                    frame += step
                }
                position += AVAudioFramePosition(frames)
            }
            // İki kanal varsa her an için yüksek olanı al: o an konuşan kişi.
            for index in 0..<count where counts[index] > 0 {
                peaks[index] = max(peaks[index], Float((sums[index] / Double(counts[index])).squareRoot()))
            }
        }

        guard let top = peaks.max(), top > 0 else { return peaks }
        // Karekök ölçeği sessiz konuşmayı da görünür kılar.
        return peaks.map { ($0 / top).squareRoot() }
    }
}
