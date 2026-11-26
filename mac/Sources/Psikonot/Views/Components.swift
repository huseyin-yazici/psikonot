import AVFoundation
import SwiftUI

// MARK: - Ses dalgası

enum AudioChannel {
    case therapist
    case client

    var title: String {
        switch self {
        case .therapist: return "Siz"
        case .client: return "Danışan"
        }
    }

    var color: Color {
        switch self {
        case .therapist: return .pkAccent
        case .client: return .pkClient
        }
    }

    var systemImage: String {
        switch self {
        case .therapist: return "mic.fill"
        case .client: return "speaker.wave.2.fill"
        }
    }
}

/// Son birkaç saniyenin ses seviyesini ortadan iki yöne çubuklarla çizer.
struct LevelHistoryView: View {
    let values: [Float]
    let color: Color

    var body: some View {
        Canvas { context, size in
            let count = values.count
            guard count > 0 else { return }
            let gap: CGFloat = 2
            let barWidth = max(1.5, (size.width - gap * CGFloat(count - 1)) / CGFloat(count))
            for (index, value) in values.enumerated() {
                let height = max(2, size.height * CGFloat(value))
                let rect = CGRect(
                    x: CGFloat(index) * (barWidth + gap),
                    y: (size.height - height) / 2,
                    width: barWidth,
                    height: height
                )
                // Eski değerler soluklaşır; en yeni değer sağda ve en belirgin.
                let age = Double(index) / Double(count)
                context.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2),
                             with: .color(color.opacity(0.25 + 0.75 * age)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// Canlı seans ekranındaki kanal kartı.
struct ChannelMeterCard: View {
    @ObservedObject var levels: LiveLevels
    let channel: AudioChannel
    let source: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: channel.systemImage)
                    .font(.caption)
                    .foregroundStyle(channel.color)
                    .frame(width: 22, height: 22)
                    .background(channel.color.opacity(0.14), in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(channel.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.pkInk)
                    Text(source)
                        .font(.caption)
                        .foregroundStyle(Color.pkMuted)
                        .lineLimit(1)
                }
            }
            LevelHistoryView(values: channel == .therapist ? levels.therapist : levels.client, color: channel.color)
                .frame(height: 44)
        }
        .card(padding: 14)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(channel.title), \(source)")
    }
}

// MARK: - Süreç adımları

struct PipelineStep: Identifiable {
    enum State { case done, active, warning, upcoming }

    let title: String
    let detail: String
    let state: State

    var id: String { title }
}

/// Kayıt → Metne çevirme → Not taslağı adımları.
struct PipelineView: View {
    let steps: [PipelineStep]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 0) {
                        marker(for: step, number: index + 1)
                        if index < steps.count - 1 {
                            Rectangle()
                                .fill(Color.pkLine)
                                .frame(height: 1)
                                .padding(.horizontal, 8)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(step.state == .upcoming ? Color.pkMuted : Color.pkInk)
                        Text(step.detail)
                            .font(.caption)
                            .foregroundStyle(Color.pkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.trailing, 12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private func marker(for step: PipelineStep, number: Int) -> some View {
        ZStack {
            switch step.state {
            case .done:
                Circle().fill(Color.pkAccent)
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.pkAccentInk)
            case .active:
                Circle().fill(Color.pkAccentSoft)
                Circle().strokeBorder(Color.pkAccent, lineWidth: 1.5)
                Text("\(number)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color.pkAccent)
            case .warning:
                Circle().fill(Color.pkWarning.opacity(0.16))
                Image(systemName: "exclamationmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.pkWarning)
            case .upcoming:
                Circle().strokeBorder(Color.pkLine, lineWidth: 1.5)
                Text("\(number)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.pkMuted)
            }
        }
        .frame(width: 22, height: 22)
    }
}

// MARK: - Ses dosyası oynatma

@MainActor
final class AudioPlayback: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var playingURL: URL?
    @Published private(set) var progress: Double = 0

    private var player: AVAudioPlayer?
    private var timer: Timer?

    func toggle(_ url: URL) {
        if playingURL == url {
            stop()
            return
        }
        stop()
        guard let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.delegate = self
        player.play()
        self.player = player
        playingURL = url
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func stop() {
        player?.stop()
        player = nil
        timer?.invalidate()
        timer = nil
        playingURL = nil
        progress = 0
    }

    private func tick() {
        guard let player, player.duration > 0 else { return }
        progress = player.currentTime / player.duration
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.stop() }
    }
}

struct AudioFileRow: View {
    @ObservedObject var playback: AudioPlayback
    let channel: AudioChannel
    let url: URL
    /// Boşsa kanala göre ("Siz · mikrofon" / "Danışan · bilgisayar sesi").
    var title: String?
    @State private var duration: TimeInterval?
    @State private var exists = true

    private var isPlaying: Bool { playback.playingURL == url }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                playback.toggle(url)
            } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(exists ? channel.color : Color.pkMuted)
                    .frame(width: 32, height: 32)
                    .background((exists ? channel.color : Color.pkMuted).opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!exists)
            .help(isPlaying ? "Durdur" : "Dinle")
            .accessibilityLabel(isPlaying ? "\(channel.title) kaydını durdur" : "\(channel.title) kaydını dinle")

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(title ?? (channel == .therapist ? "Siz · mikrofon" : "Danışan · bilgisayar sesi"))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.pkInk)
                    Spacer()
                    Text(exists ? duration.map(Formatters.clock) ?? "—" : "Dosya bulunamadı")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Color.pkMuted)
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.pkLine)
                        Capsule()
                            .fill(channel.color)
                            .frame(width: proxy.size.width * (isPlaying ? playback.progress : 0))
                    }
                }
                .frame(height: 4)
            }
        }
        .task(id: url) {
            exists = FileManager.default.fileExists(atPath: url.path)
            if exists, let file = try? AVAudioFile(forReading: url), file.fileFormat.sampleRate > 0 {
                duration = Double(file.length) / file.fileFormat.sampleRate
            }
        }
    }
}

// MARK: - Uyarılar

struct ErrorBanner: View {
    @EnvironmentObject private var session: SessionController
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(Color.pkDanger)
            VStack(alignment: .leading, spacing: 6) {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(Color.pkInk)
                    .fixedSize(horizontal: false, vertical: true)
                if session.privacyPane != nil {
                    Button("Sistem Ayarları'nı aç") { session.openPrivacySettings() }
                        .buttonStyle(.textLink)
                        .font(.callout)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Color.pkDanger.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// İzin reddedilirse macOS hata vermez, sessizlik gönderir. 20 saniye boyunca
/// danışan kanalından ses gelmezse kullanıcıyı uyar.
struct ClientSilenceHint: View {
    @EnvironmentObject private var session: SessionController
    @ObservedObject var levels: LiveLevels
    let startedAt: Date

    var body: some View {
        TimelineView(.periodic(from: startedAt, by: 5)) { context in
            if !levels.clientAudioHeard, context.date.timeIntervalSince(startedAt) > 20 {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color.pkWarning)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Danışan kanalından ses gelmiyor.")
                            .font(.callout.weight(.semibold))
                        Text("Görüşme başladıysa Psikonot'un sistem sesi kaydı izni kapalı olabilir.")
                            .font(.caption)
                            .foregroundStyle(Color.pkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                        Button("İzin ayarlarını aç") {
                            session.privacyPane = .systemAudio
                            session.openPrivacySettings()
                        }
                        .buttonStyle(.textLink)
                        .font(.caption)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(Color.pkWarning.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }
}
