import AppKit
import SwiftUI

// MARK: - Renkler
//
// Belge zemini markanın sıcak kâğıt tonudur (src/app/globals.css); uygulamaya Bear ve
// iA Writer'daki gibi bir defter hissi verir. Metin ve çizgiler macOS'un kendi renkleridir;
// açık/koyu temaya ve "Kontrastı artır" ayarına kendiliğinden uyar. Marka renkleri
// vurgudur: terapist yeşil, danışan bakır, kayıt kırmızı.

extension Color {
    /// Belge zemini: sıcak kâğıt. Koyu temada hafif yeşile çalan koyu gri.
    static let pkPaper = Color(light: 0xFAF8F4, dark: 0x171B1B)
    /// Ek, satır ve etiket zemini: sayfadan çok az koyu.
    static let pkFill = Color(nsColor: .quaternarySystemFill)
    static let pkInk = Color(nsColor: .labelColor)
    static let pkMuted = Color(nsColor: .secondaryLabelColor)
    static let pkFaint = Color(nsColor: .tertiaryLabelColor)
    static let pkLine = Color(nsColor: .separatorColor)

    static let pkAccent = Color(light: 0x1F5F5B, dark: 0x79C0B5)
    /// Dolu düğme ve seçili kontrol zemini (`.tint`). Koyu temada vurgu açık olduğu için beyaz
    /// yazıyla yeterli kontrast veren daha koyu bir ton.
    static let pkAccentFill = Color(light: 0x1F5F5B, dark: 0x2A736C)
    /// Vurgu renginin üstündeki simge ve yazı (koyu temada vurgu açık olduğu için koyu).
    static let pkOnAccent = Color(light: 0xFFFFFF, dark: 0x0B1A18)
    static let pkAccentSoft = Color(light: 0xE6EFED, dark: 0x1B2C2A)
    /// Danışan. Terapist vurgu rengini kullanır.
    static let pkClient = Color(light: 0xB0703A, dark: 0xD9A66B)
    static let pkDanger = Color(light: 0xC0392B, dark: 0xFF6B5E)
    /// Kırmızı düğme zemini. Koyu temada beyaz yazıyla yeterli kontrast için daha koyu.
    static let pkDangerFill = Color(light: 0xC0392B, dark: 0xB8443A)
    static let pkWarning = Color(light: 0x9A5B13, dark: 0xE3A857)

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

// MARK: - Yazı
//
// Başlıklar Apple'ın serif yazı tipi New York (Kitaplar ve News'teki gibi); okuma metni ve
// arayüz SF Pro. Dört basamak: belge başlığı, bölüm başlığı, okuma metni, üst bilgi.
// Kalınlık yalnızca başlıklarda; geri kalan hiyerarşi renk (birincil/ikincil) ile kurulur.

extension Font {
    /// Belgenin başlığı (danışan kodu).
    static let pkDocTitle = Font.system(size: 30, weight: .semibold, design: .serif)
    /// Belge içindeki bölüm başlığı.
    static let pkHeading = Font.system(size: 18, weight: .semibold, design: .serif)
    /// Sayfa ve pencere başlıkları (içe aktarma, menü paneli).
    static let pkWindowTitle = Font.system(size: 18, weight: .semibold, design: .serif)
    /// Marka adı ("Psikonot").
    static let pkWordmark = Font.system(size: 15, weight: .semibold, design: .serif)
    /// Okuma metni: notlar ve döküm. macOS gövde metninden (13) bir basamak büyük.
    static let pkBody = Font.system(size: 14)
    /// Tarih, süre, açıklama.
    static let pkMeta = Font.system(size: 12)
}

/// Okuma metninin satır aralığı.
let pkBodyLineSpacing: CGFloat = 4

// MARK: - Hareket
//
// Hareketler kısa ve amaçlı: bir şeyin geldiğini, gittiğini ya da değiştiğini gösterir.
// Süsleme için animasyon yok. "Hareketi azalt" açıksa hepsi anında olur; ekrandaki son
// hâl aynıdır.

extension Animation {
    /// Öğe gelişi, düzen değişimi. Hafif yaylı, sekmesiz.
    static let pkSpring = Animation.spring(response: 0.38, dampingFraction: 0.86)
    /// Renk, saydamlık, metin değişimi.
    static let pkFade = Animation.easeOut(duration: 0.2)
}

extension AnyTransition {
    /// Aşağıdan hafifçe yükselerek belirme.
    static let pkRise = AnyTransition.opacity.combined(with: .offset(y: 8))
    /// Etiketlerin değişimi.
    static let pkPop = AnyTransition.opacity.combined(with: .scale(scale: 0.92))
}

private struct MotionAwareAnimation<Value: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let animation: Animation
    let value: Value

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

extension View {
    /// `animation(_:value:)` gibi, ama "Hareketi azalt" açıksa animasyonsuz.
    func pkAnimation<Value: Equatable>(_ animation: Animation = .pkSpring, value: Value) -> some View {
        modifier(MotionAwareAnimation(animation: animation, value: value))
    }

    /// İlk görünüşte aşağıdan yükselerek belirir; `delay` ile sıralı gelişler yapılır.
    func pkAppear(delay: Double = 0, offset: CGFloat = 8) -> some View {
        modifier(AppearModifier(delay: delay, offset: offset))
    }
}

private struct AppearModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let delay: Double
    let offset: CGFloat
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : offset)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.pkSpring.delay(delay)) { shown = true }
            }
    }
}

/// Kod içinden tetiklenen değişimler için: "Hareketi azalt" açıksa animasyonsuz.
@MainActor
func pkWithAnimation(_ animation: Animation = .pkSpring, _ body: () -> Void) {
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
        body()
    } else {
        withAnimation(animation, body)
    }
}

// MARK: - Belge sayfası

/// Notlar ve Craft'taki gibi ortalanmış, okunur genişlikte tek sütunlu sayfa.
struct DocumentPage<Content: View>: View {
    var bottomInset: CGFloat = 0
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .frame(maxWidth: 680, alignment: .leading)
            .padding(.horizontal, 48)
            .padding(.top, 28)
            .padding(.bottom, 48 + bottomInset)
            .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
        .pkSoftScrollEdges()
        .background(Color.pkPaper)
    }
}

/// Belgenin üst kısmı: tarih satırı, büyük başlık ve özellik etiketleri.
struct DocumentHeader<Title: View, Properties: View>: View {
    let dateLine: String
    var dateTint: Color = .pkMuted
    /// Başlığın solundaki danışan rozeti; kenar çubuğundakiyle aynı renkte.
    var monogram: String?
    @ViewBuilder let title: () -> Title
    @ViewBuilder let properties: () -> Properties

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(dateLine)
                .font(.pkMeta.weight(.medium))
                .foregroundStyle(dateTint)
            HStack(alignment: .center, spacing: 14) {
                if let monogram {
                    Monogram(title: monogram, size: 46)
                        .transition(.pkPop)
                }
                title()
            }
            .pkAnimation(.pkSpring, value: monogram)
            FlowRow {
                properties()
            }
            .padding(.top, 2)
        }
        .padding(.bottom, 28)
    }
}

/// Belge içinde başlıklı bölüm. Kutu yok; ayrımı boşluk ve başlık yapar.
struct DocSection<Trailing: View, Content: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder let content: () -> Content

    init(_ title: String,
         @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() },
         @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.pkHeading)
                    .foregroundStyle(Color.pkInk)
                Spacer()
                trailing()
                    .font(.pkMeta)
            }
            content()
        }
        .padding(.bottom, 36)
    }
}

/// Başlığın altındaki "Online · 50 dk · zoom.us" etiketleri.
struct PropertyChip: View {
    let text: String
    var systemImage: String?
    var tint: Color = .pkMuted

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(text)
                .font(.pkMeta)
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(tint == .pkMuted ? Color.pkFill : tint.opacity(0.12), in: Capsule())
    }
}

/// Etiketleri sığmazsa alt satıra geçiren basit yerleşim.
struct FlowRow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(subviews, width: bounds.width) {
            for (index, x) in row.items {
                subviews[index].place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + row.y), proposal: .unspecified)
            }
        }
    }

    private struct Row { var items: [(Int, CGFloat)] = []; var y: CGFloat = 0; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            if rows[rows.count - 1].width > 0, rows[rows.count - 1].width + spacing + size.width > width {
                let last = rows[rows.count - 1]
                rows.append(Row(y: last.y + last.height + spacing))
            }
            var row = rows[rows.count - 1]
            let x = row.width == 0 ? 0 : row.width + spacing
            row.items.append((index, x))
            row.width = x + size.width
            row.height = max(row.height, size.height)
            rows[rows.count - 1] = row
        }
        return rows
    }
}

/// Bilgi, uyarı ya da hata kutusu. Sayfada az kullanılır; yalnızca psikoloğun bir şey
/// yapması gerektiğinde.
struct Callout<Content: View>: View {
    enum Tone { case info, warning, danger }
    var tone: Tone = .info
    var systemImage: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage ?? defaultImage)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 16)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                content()
            }
            .font(.callout)
            .foregroundStyle(Color.pkInk)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(tone == .info ? Color.pkFill : tint.opacity(0.1),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var tint: Color {
        switch tone {
        case .info: return .pkMuted
        case .warning: return .pkWarning
        case .danger: return .pkDanger
        }
    }

    private var defaultImage: String {
        switch tone {
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .danger: return "exclamationmark.circle.fill"
        }
    }
}

/// Yazı alanı, belgenin bir parçası gibi: çerçevesiz, yer tutucu metinli.
struct DocumentEditor: View {
    @Binding var text: String
    let placeholder: String
    var minHeight: CGFloat = 120

    var body: some View {
        TextEditor(text: $text)
            .font(.pkBody)
            .lineSpacing(pkBodyLineSpacing)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            .frame(minHeight: minHeight, alignment: .topLeading)
            // TextEditor metni 5 pt içeriden başlatır; sayfanın sol hizasına çek.
            .padding(.horizontal, -5)
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder)
                        .font(.pkBody)
                        .foregroundStyle(Color.pkFaint)
                        .allowsHitTesting(false)
                }
            }
    }
}

// MARK: - Düğmeler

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

/// Kenar çubuğundaki "Çevriliyor", "Yarım" gibi durum etiketleri.
struct StatusPill: View {
    enum Tone { case accent, neutral, warning, danger }
    let text: String
    var tone: Tone = .neutral

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(foreground)
            .background(foreground.opacity(0.14), in: Capsule())
    }

    private var foreground: Color {
        switch tone {
        case .accent: return .pkAccent
        case .neutral: return .pkMuted
        case .warning: return .pkWarning
        case .danger: return .pkDanger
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
            let seconds = Int(max(0, context.date.timeIntervalSince(since)))
            // Rakamlar saat gibi yukarı kayarak değişir.
            Text(Duration.seconds(seconds), format: .time(pattern: .hourMinuteSecond))
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: false))
                .pkAnimation(.pkFade, value: seconds)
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

    /// Belgenin üstündeki tarih satırı: "Bugün 14:05", "Dün 09:30", "12 Kasım 2026 Perşembe 14:05".
    static func documentDate(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Bugün \(time(date))" }
        if calendar.isDateInYesterday(date) { return "Dün \(time(date))" }
        return "\(longDate(date)) \(time(date))"
    }

    /// Kenar çubuğundaki kısa tarih: bugün için saat, bu hafta için gün adı, sonra tarih.
    static func listDate(_ date: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return time(date) }
        if calendar.isDateInYesterday(date) { return "Dün" }
        if let days = calendar.dateComponents([.day], from: date, to: now).day, days < 7 {
            return date.formatted(.dateTime.weekday(.wide).locale(locale)).capitalized(with: locale)
        }
        return date.formatted(.dateTime.day().month(.twoDigits).year().locale(locale))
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

// MARK: - Kenar çubuğu
//
// Kenar çubuğu derin petrol yeşili; uygulamanın kimliği buradan gelir. Belge sayfası sıcak
// kâğıt olarak kalır. Kenar çubuğu her iki temada da koyu çizilir (`pkSidebarSurface`),
// böylece sistem metin renkleri üstünde açık görünür.

extension Color {
    static let pkSidebar = Color(light: 0x1D4743, dark: 0x0F2321)
    /// Kenar çubuğunda seçili satır.
    static let pkSidebarSelection = Color(light: 0x2C625D, dark: 0x1C3A37)
    /// Kenar çubuğundaki ince ayraç ve arama alanı zemini.
    static let pkSidebarLine = Color.white.opacity(0.09)
}

extension View {
    /// Görünümü koyu yeşil kenar çubuğu zemininde, koyu tema renkleriyle çizer.
    func pkSidebarSurface() -> some View {
        self
            .environment(\.colorScheme, .dark)
            .background(Color.pkSidebar.ignoresSafeArea())
    }
}

// MARK: - Monogram
//
// Danışan kodu ("AY-03") yuvarlak bir rozetin içinde baş harfleriyle görünür. Renk koddan
// türetilir; aynı danışan her yerde aynı renkte çıkar. Palet kâğıt ve yeşil zeminle uyumlu,
// toprak tonlarında; terapist yeşili ve danışan bakırıyla karışmasın diye onlardan uzak.

struct Monogram: View {
    let title: String
    var size: CGFloat = 30

    private static let palette: [UInt32] = [
        0x7C8F6A, // adaçayı
        0xA86F55, // kil
        0x5F7C95, // arduvaz
        0xB38E45, // hardal
        0x86607F, // erik
        0x4F8580, // deniz
        0x8E7B5E, // ceviz
        0x6C6E9A, // lavanta
    ]

    var body: some View {
        ZStack {
            Circle()
                .fill(color)
            if letters.isEmpty {
                Image(systemName: "waveform")
                    .font(.system(size: size * 0.42, weight: .semibold))
            } else {
                Text(letters)
                    .font(.system(size: size * (letters.count > 1 ? 0.38 : 0.46), weight: .semibold, design: .rounded))
                    .tracking(0.3)
            }
        }
        .foregroundStyle(.white)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// "AY-03" → "AY", "Yüz yüze seans" → "YY", "DK2" → "DK".
    var letters: String {
        let words = title.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        guard let first = words.first else { return "" }
        let leadingLetters = first.prefix(while: \.isLetter)
        // Kod gibi görünüyorsa (tek kelime ya da büyük harfli kısaltma) ilk iki harf.
        if !leadingLetters.isEmpty, words.count == 1 || leadingLetters.allSatisfy(\.isUppercase) {
            return String(leadingLetters.prefix(2)).uppercased(with: Formatters.locale)
        }
        let initials = words.prefix(2).compactMap { $0.first(where: \.isLetter) }
        return String(initials).uppercased(with: Formatters.locale)
    }

    private var color: Color {
        let key = title.uppercased(with: Formatters.locale)
        // Kararlı karma: `hashValue` her açılışta değişir.
        var hash: UInt32 = 2166136261
        for byte in key.utf8 { hash = (hash ^ UInt32(byte)) &* 16777619 }
        let hex = Self.palette[Int(hash % UInt32(Self.palette.count))]
        return Color(light: hex, dark: hex)
    }
}

// MARK: - Nefes alan halka
//
// Canlı seansın merkezi. Halkanın çevresindeki çizgiler iki kanalın son birkaç saniyesini
// gösterir: sol yarı siz (yeşil), sağ yarı danışan (bakır). Yüz yüze seansta tek kanal
// bütün halkayı doldurur. Arkadaki yumuşak daire 5 saniyede bir yavaşça büyüyüp küçülür;
// sakin bir nefes temposu. "Hareketi azalt" açıksa durur.

struct BreathingRing<Center: View>: View {
    let therapist: [Float]
    let client: [Float]?
    var size: CGFloat = 200
    @ViewBuilder let center: () -> Center

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var inhale = false

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.pkAccentSoft)
                .frame(width: size * 0.62, height: size * 0.62)
                .scaleEffect(inhale ? 1.07 : 0.97)
            Circle()
                .strokeBorder(Color.pkAccent.opacity(0.18), lineWidth: 1)
                .frame(width: size * 0.62, height: size * 0.62)
                .scaleEffect(inhale ? 1.07 : 0.97)

            Canvas { context, canvasSize in
                draw(in: &context, size: canvasSize)
            }
            .frame(width: size, height: size)

            center()
        }
        .frame(width: size, height: size)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 5).repeatForever(autoreverses: true)) { inhale = true }
        }
        .accessibilityElement(children: .contain)
    }

    private func draw(in context: inout GraphicsContext, size canvasSize: CGSize) {
        let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
        let inner = canvasSize.width * 0.36
        let maxLength = canvasSize.width * 0.13
        let tickCount = 64

        // Her çizgi bir kanaldaki bir anı gösterir. En yeni ses en üstte, eskiler aşağı iner.
        func samples(_ values: [Float], count: Int) -> [Float] {
            let recent = Array(values.suffix(count))
            return recent.count < count ? Array(repeating: 0, count: count - recent.count) + recent : recent
        }

        var ticks: [(angle: Double, value: Float, color: Color, age: Double)] = []
        if let client {
            let half = tickCount / 2
            let left = samples(therapist, count: half)
            let right = samples(client, count: half)
            for i in 0..<half {
                // i = half-1 en yeni; tepe noktasına (−90°) en yakın.
                let step = Double(half - 1 - i) + 0.5
                let delta = step / Double(half) * .pi
                let age = Double(i) / Double(half - 1)
                ticks.append((-.pi / 2 - delta, left[i], .pkAccent, age))
                ticks.append((-.pi / 2 + delta, right[i], .pkClient, age))
            }
        } else {
            let all = samples(therapist, count: tickCount)
            for i in 0..<tickCount {
                let angle = -.pi / 2 + Double(tickCount - 1 - i) / Double(tickCount) * 2 * .pi
                ticks.append((angle, all[i], .pkAccent, Double(i) / Double(tickCount - 1)))
            }
        }

        for tick in ticks {
            let length = 3 + maxLength * CGFloat(min(1, max(0, tick.value)))
            let start = CGPoint(x: center.x + cos(tick.angle) * inner, y: center.y + sin(tick.angle) * inner)
            let end = CGPoint(x: center.x + cos(tick.angle) * (inner + length),
                              y: center.y + sin(tick.angle) * (inner + length))
            var path = Path()
            path.move(to: start)
            path.addLine(to: end)
            context.stroke(path, with: .color(tick.color.opacity(0.3 + 0.7 * tick.age)),
                           style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        }
    }
}

// MARK: - Liquid Glass (macOS 26 ve sonrası)
//
// macOS 26'da gelen, macOS 27'de rafine edilen sistem tasarımı. Cam yalnızca kontrol
// katmanında kullanılır: yüzen kayıt çubuğu, ana düğmeler, oynat düğmesi, takvim kartları.
// Metin, döküm ve notlar (içerik) kâğıt zeminde kalır; Apple'ın kuralı da budur.
// macOS 14.4–15'te aynı öğeler eski görünümüyle (materyal, düz düğme) çizilir.

extension View {
    /// Ana eylem düğmesi: macOS 26+ renkli cam, öncesinde dolu düğme. Renk `.tint` ile verilir.
    @ViewBuilder
    func pkProminentButtonStyle() -> some View {
        if #available(macOS 26, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }

    /// İçeriğin üstünde yüzen kontrol zemini. macOS 26+ Liquid Glass; öncesinde materyal,
    /// ince kenar ve gölge.
    @ViewBuilder
    func pkFloatingGlass<S: InsettableShape>(in shape: S) -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(Color.pkLine.opacity(0.6)))
                .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
        }
    }

    /// Belge sayfasının kenarları: macOS 26+ içerik araç çubuğunun ve yüzen çubuğun altında
    /// yumuşakça kaybolur.
    @ViewBuilder
    func pkSoftScrollEdges() -> some View {
        if #available(macOS 26, *) {
            self.scrollEdgeEffectStyle(.soft, for: .all)
        } else {
            self
        }
    }
}

/// Yan yana cam öğeleri tek bir yüzey gibi birleştirir (macOS 26+). Öncesinde düz yığın.
struct PKGlassGroup<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
    }
}

/// Seçilebilir küçük kart (takvim etkinliği): macOS 26+ dokunuşa tepki veren cam, seçiliyken
/// vurgu rengine boyanır. Öncesinde düz dolgu ve seçiliyken kenar çizgisi.
struct PKSelectableGlass: ViewModifier {
    let isSelected: Bool
    let isHovering: Bool
    var cornerRadius: CGFloat = 12

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26, *) {
            content
                .glassEffect(.regular.tint(isSelected ? Color.pkAccent.opacity(0.22) : nil).interactive(), in: shape)
                .contentShape(shape)
        } else {
            content
                .background(isSelected ? Color.pkAccentSoft : Color.pkFill.opacity(isHovering ? 1.8 : 1), in: shape)
                .overlay(shape.strokeBorder(isSelected ? Color.pkAccent.opacity(0.5) : .clear))
                .contentShape(shape)
        }
    }
}
