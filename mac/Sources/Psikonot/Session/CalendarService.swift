import CryptoKit
import EventKit
import Foundation

/// Takvimdeki bir seans adayı. Yalnızca bellekte durur; başlığı (çoğu zaman danışanın
/// adı) hiçbir zaman diske yazılmaz.
struct CalendarEvent: Identifiable, Hashable {
    enum Meeting: String {
        case zoom, meet, teams, other

        var title: String {
            switch self {
            case .zoom: return "Zoom"
            case .meet: return "Google Meet"
            case .teams: return "Teams"
            case .other: return "Online"
            }
        }

        /// Danışan sesinin büyük olasılıkla geleceği uygulamalar.
        var bundleIDs: [String] {
            switch self {
            case .zoom: return ["us.zoom.xos"]
            case .teams: return ["com.microsoft.teams2", "com.microsoft.teams"]
            case .meet, .other: return []
            }
        }
    }

    let id: String
    let title: String
    let start: Date
    let end: Date
    let meeting: Meeting?
    /// Başlığın özeti. Kod eşleştirmesi bununla saklanır; başlığın kendisi saklanmaz.
    let titleKey: String
    /// Daha önce bu etkinliğe verilen kod ya da başlıkta geçen kod (ör. "AY-03").
    var suggestedCode: String?

    var mode: SessionMode { meeting == nil ? .inPerson : .online }

    /// Listede gösterilecek ad: kod biliniyorsa kod, yoksa takvimdeki başlık.
    var displayTitle: String { suggestedCode ?? title }

    var timeRange: String { "\(Formatters.time(start))–\(Formatters.time(end))" }

    /// Şu an sürüyor ya da 15 dakika içinde başlıyor.
    func isCurrent(at now: Date = Date()) -> Bool {
        start.addingTimeInterval(-15 * 60) <= now && now < end
    }
}

/// Bu Mac'teki takvimi (Takvim uygulamasına eklenmiş iCloud, Google, Exchange hesapları)
/// yalnızca okur. Hiçbir şey yazmaz, hiçbir sunucuya bağlanmaz.
@MainActor
final class CalendarService: ObservableObject {
    enum Access { case notDetermined, granted, denied }

    @Published private(set) var access: Access
    /// Psikolog takvimi kullanmayı seçti mi. Kapalıyken takvim hiç okunmaz.
    @Published private(set) var isEnabled: Bool
    /// "Takvimi bağla" önerisi kapatıldı mı.
    @Published private(set) var isPromptDismissed: Bool
    /// Bugünün henüz bitmemiş etkinlikleri, başlangıç saatine göre.
    @Published private(set) var upcoming: [CalendarEvent] = []

    private let store = EKEventStore()
    private let defaults = UserDefaults.standard
    private let mappingURL: URL
    /// Başlık özeti → danışan kodu.
    private var codes: [String: String] = [:]
    private var timer: Timer?
    private var observer: NSObjectProtocol?

    private static let enabledKey = "calendarEnabled"
    private static let dismissedKey = "calendarPromptDismissed"

    init(folder: URL) {
        mappingURL = folder.appending(path: "takvim-kodlari.json")
        access = Self.currentAccess()
        isEnabled = defaults.bool(forKey: Self.enabledKey)
        isPromptDismissed = defaults.bool(forKey: Self.dismissedKey)
        codes = (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: mappingURL))) ?? [:]
        startWatching()
    }

    /// Şu an sürüyor ya da birazdan başlayacak seans.
    var current: CalendarEvent? {
        upcoming.first { $0.isCurrent() }
    }

    /// İzni ister ve takvimi açar. İzin daha önce reddedildiyse macOS tekrar sormaz.
    func enable() async {
        if access == .notDetermined {
            let granted = (try? await store.requestFullAccessToEvents()) ?? false
            access = granted ? .granted : .denied
        } else {
            access = Self.currentAccess()
        }
        guard access == .granted else { return }
        isEnabled = true
        defaults.set(true, forKey: Self.enabledKey)
        reload()
    }

    func disable() {
        isEnabled = false
        defaults.set(false, forKey: Self.enabledKey)
        upcoming = []
    }

    func dismissPrompt() {
        isPromptDismissed = true
        defaults.set(true, forKey: Self.dismissedKey)
    }

    func reload() {
        #if DEBUG
        if isPreview { return }
        #endif
        access = Self.currentAccess()
        guard isEnabled, access == .granted else {
            upcoming = []
            return
        }
        let now = Date()
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: now)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return }
        let predicate = store.predicateForEvents(withStart: dayStart, end: dayEnd, calendars: nil)
        upcoming = store.events(matching: predicate)
            .filter { event in
                // Gün boyu etkinlikler ve 3 saatten uzun bloklar seans değildir.
                !event.isAllDay
                    && event.endDate > now
                    && event.endDate.timeIntervalSince(event.startDate) <= 3 * 3600
                    && event.status != .canceled
            }
            .sorted { $0.startDate < $1.startDate }
            .map(makeEvent)
    }

    /// Psikoloğun bu etkinlik için kullandığı kodu hatırla; bir dahaki sefere kendiliğinden gelir.
    func remember(code: String, for event: CalendarEvent) {
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty, codes[event.titleKey] != code else { return }
        codes[event.titleKey] = code
        do {
            try FileManager.default.createDirectory(
                at: mappingURL.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            let data = try JSONEncoder().encode(codes)
            try data.write(to: mappingURL, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: mappingURL.path)
        } catch {
            // Hatırlanamazsa psikolog kodu bir dahaki sefere yeniden yazar; kayıt etkilenmez.
        }
        upcoming = upcoming.map { item in
            var item = item
            if item.titleKey == event.titleKey { item.suggestedCode = code }
            return item
        }
    }

    // MARK: - İç işler

    private func startWatching() {
        observer = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        // "Şu an" ve "biten etkinlik" bilgisi zamanla değişir.
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        reload()
    }

    private func makeEvent(_ event: EKEvent) -> CalendarEvent {
        let title = (event.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let key = Self.titleKey(title)
        return CalendarEvent(
            id: "\(event.calendarItemIdentifier)-\(event.startDate.timeIntervalSince1970)",
            title: title.isEmpty ? "Adsız etkinlik" : title,
            start: event.startDate,
            end: event.endDate,
            meeting: Self.meeting(in: [event.url?.absoluteString, event.location, event.notes]),
            titleKey: key,
            suggestedCode: codes[key] ?? Self.code(in: title)
        )
    }

    private static func currentAccess() -> Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess, .authorized: return .granted
        case .notDetermined: return .notDetermined
        default: return .denied
        }
    }

    static func titleKey(_ title: String) -> String {
        let normalized = title.lowercased(with: Locale(identifier: "tr_TR"))
            .components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        let digest = SHA256.hash(data: Data(normalized.utf8))
        return digest.prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    /// Başlıkta "AY-03", "MK 11" gibi bir kod varsa onu döndürür.
    static func code(in title: String) -> String? {
        guard let match = title.firstMatch(of: #/\b([A-ZÇĞİÖŞÜ]{1,4})[- ]?(\d{1,3})\b/#) else { return nil }
        return "\(match.1)-\(match.2)"
    }

    static func meeting(in texts: [String?]) -> CalendarEvent.Meeting? {
        let text = texts.compactMap { $0 }.joined(separator: " ").lowercased()
        if text.contains("zoom.us/") || text.contains("zoom.com/") { return .zoom }
        if text.contains("meet.google.com") { return .meet }
        if text.contains("teams.microsoft.com") || text.contains("teams.live.com") { return .teams }
        let others = ["whereby.com", "webex.com", "facetime.apple.com", "jitsi", "skype.com", "online", "çevrimiçi"]
        if others.contains(where: text.contains) { return .other }
        return nil
    }

    #if DEBUG
    private var isPreview = false

    /// Yalnızca ekran görüntüsü için: gerçek takvimi okumadan örnek etkinlikler.
    func loadPreview(_ events: [CalendarEvent]) {
        isPreview = true
        access = .granted
        isEnabled = true
        upcoming = events
    }
    #endif
}
