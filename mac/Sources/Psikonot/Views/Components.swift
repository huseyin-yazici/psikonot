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

// MARK: - Uyarılar

struct ErrorBanner: View {
    @EnvironmentObject private var session: SessionController
    let message: String

    var body: some View {
        Callout(tone: .danger) {
            Text(message)
            if session.privacyPane != nil {
                Button("Sistem Ayarları'nı aç") { session.openPrivacySettings() }
                    .buttonStyle(.textLink)
            }
        }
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
            let show = !levels.clientAudioHeard && context.date.timeIntervalSince(startedAt) > 20
            VStack(spacing: 0) {
                if show {
                    warning
                        .transition(.pkRise)
                }
            }
            .pkAnimation(.pkSpring, value: show)
        }
    }

    private var warning: some View {
        Callout(tone: .warning) {
            Text("Danışan kanalından ses gelmiyor.")
                .fontWeight(.semibold)
            Text("Görüşme başladıysa Psikonot'un sistem sesi kaydı izni kapalı olabilir.")
                .font(.pkMeta)
                .foregroundStyle(Color.pkMuted)
            Button("İzin ayarlarını aç") {
                session.privacyPane = .systemAudio
                session.openPrivacySettings()
            }
            .buttonStyle(.textLink)
            .font(.pkMeta)
        }
    }
}
