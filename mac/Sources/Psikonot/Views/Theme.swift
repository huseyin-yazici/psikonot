import AppKit
import SwiftUI

/// Web sitesiyle aynı renkler (src/app/globals.css). Açık ve koyu temada ayrı değerler.
extension Color {
    static let pkPaper = Color(light: 0xFAF8F4, dark: 0x111515)
    static let pkSurface = Color(light: 0xFFFFFF, dark: 0x181F1F)
    static let pkInk = Color(light: 0x1F2A2E, dark: 0xE7ECEA)
    static let pkMuted = Color(light: 0x56666B, dark: 0x9AA8A5)
    static let pkLine = Color(light: 0xE4DFD6, dark: 0x2A3434)
    static let pkAccent = Color(light: 0x1F5F5B, dark: 0x79C0B5)
    static let pkAccentInk = Color(light: 0xFFFFFF, dark: 0x0B1A18)
    static let pkAccentSoft = Color(light: 0xE6EFED, dark: 0x1B2C2A)
    static let pkDanger = Color(light: 0xA3332B, dark: 0xF08A80)
    /// Büyük kırmızı düğmenin zemini: koyu temada göz yormayan, daha koyu bir ton.
    static let pkDangerFill = Color(light: 0xA3332B, dark: 0x9E3A31)
    static let pkDangerInk = Color(light: 0xFFFFFF, dark: 0xFFF1EF)
    static let pkWarning = Color(light: 0x9A5B13, dark: 0xE3A857)
    /// Danışan kanalı. Terapist kanalı vurgu rengini kullanır.
    static let pkClient = Color(light: 0xB0703A, dark: 0xD9A66B)

    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }
}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension Font {
    /// Web sitesindeki serif başlıkların Mac karşılığı (New York).
    static func pkTitle(_ size: CGFloat = 26) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }
}

// MARK: - Kart

struct CardModifier: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.pkSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.pkLine))
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        modifier(CardModifier(padding: padding))
    }
}

/// Kartların üstündeki küçük başlık.
struct SectionHeader: View {
    let title: String
    var detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.pkInk)
            Spacer()
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Color.pkMuted)
            }
        }
    }
}

// MARK: - Düğmeler

struct ProminentButtonStyle: ButtonStyle {
    enum Kind { case primary, danger }
    var kind: Kind = .primary

    func makeBody(configuration: Configuration) -> some View {
        ProminentButtonBody(configuration: configuration, kind: kind)
    }
}

private struct ProminentButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let kind: ProminentButtonStyle.Kind
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    var body: some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(kind == .primary ? Color.pkAccentInk : Color.pkDangerInk)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(kind == .primary ? Color.pkAccent : Color.pkDangerFill)
                    .brightness(configuration.isPressed ? -0.08 : (isHovering && isEnabled ? -0.04 : 0))
            )
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .onHover { isHovering = $0 }
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Metin bağlantısı görünümünde düğme; sistem mavisi yerine marka rengi.
struct TextLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.pkAccent)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}

extension ButtonStyle where Self == TextLinkButtonStyle {
    static var textLink: TextLinkButtonStyle { TextLinkButtonStyle() }
}

// MARK: - Küçük parçalar

/// "Hazır", "Yakında", "Yarım kaldı" gibi durum etiketleri.
struct StatusPill: View {
    enum Tone { case accent, neutral, warning, danger }
    let text: String
    var tone: Tone = .neutral

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(foreground)
            .background(background, in: Capsule())
    }

    private var foreground: Color {
        switch tone {
        case .accent: return .pkAccent
        case .neutral: return .pkMuted
        case .warning: return .pkWarning
        case .danger: return .pkDanger
        }
    }

    private var background: Color {
        switch tone {
        case .accent: return .pkAccentSoft
        case .neutral: return .pkLine.opacity(0.6)
        case .warning: return .pkWarning.opacity(0.14)
        case .danger: return .pkDanger.opacity(0.12)
        }
    }
}

/// Kayıt sırasında yanıp sönen kırmızı nokta. "Hareketi azalt" açıksa sabit durur.
struct RecordingDot: View {
    var size: CGFloat = 9
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dimmed = false

    var body: some View {
        Circle()
            .fill(Color.pkDanger)
            .frame(width: size, height: size)
            .opacity(dimmed ? 0.35 : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dimmed = true }
            }
            .accessibilityHidden(true)
    }
}

/// Seans başlangıcından bu yana geçen süre, saniyede bir güncellenir.
struct ElapsedTime: View {
    let since: Date

    var body: some View {
        TimelineView(.periodic(from: since, by: 1)) { context in
            Text(Duration.seconds(max(0, context.date.timeIntervalSince(since))),
                 format: .time(pattern: .hourMinuteSecond))
                .monospacedDigit()
        }
    }
}

enum Formatters {
    static let locale = Locale(identifier: "tr_TR")

    static func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute().locale(locale))
    }

    static func longDate(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(locale))
    }

    static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
    }

    static func duration(_ interval: TimeInterval?) -> String {
        guard let interval else { return "Yarım kaldı" }
        let minutes = Int((interval / 60).rounded())
        if minutes < 1 { return "1 dk'dan kısa" }
        if minutes < 60 { return "\(minutes) dk" }
        return "\(minutes / 60) sa \(minutes % 60) dk"
    }

    static func clock(_ interval: TimeInterval) -> String {
        Duration.seconds(interval).formatted(.time(pattern: interval >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }
}
