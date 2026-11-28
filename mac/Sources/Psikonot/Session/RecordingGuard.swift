import AppKit
import UserNotifications

/// Açık unutulan kayda karşı önlemler.
///
/// Bireysel seanslar çoğunlukla 45–50 dk, çift, aile, EMDR ve ilk görüşmeler 90 dk'ya
/// kadar sürer. Psikolog "Seansı bitir"e basmayı unutursa kayıt saatlerce sürebilir ve
/// Mac uyumaz. Bu yüzden:
/// - Planlanan bitişin üzerinden 15 dk geçince hatırlatır, sonra her 30 dk'da bir.
/// - İki kanalda da 10 dk ses yoksa hatırlatır.
/// - 3 saatte kaydı durdurur (15 dk önce haber verir). Takvimde de 3 saatten uzun
///   bloklar seans sayılmaz.
///
/// Seansı yalnızca 3 saatlik sınırda kendiliğinden bitirir; gerisi hatırlatmadır.
struct RecordingGuard {
    enum Alert: Equatable {
        /// Planlanan bitişin üzerinden bu kadar dakika geçti.
        case overrun(minutes: Int)
        /// İki kanalda da bu kadar dakikadır ses yok.
        case silence(minutes: Int)
        /// Kesin sınıra bu kadar dakika kaldı.
        case limitSoon(minutes: Int)
        /// Kesin sınıra ulaşıldı; kayıt durdurulur.
        case limitReached

        var title: String {
            switch self {
            case .overrun: return "Kayıt hâlâ sürüyor"
            case let .silence(minutes): return "\(minutes) dakikadır ses gelmiyor"
            case let .limitSoon(minutes): return "Kayıt \(minutes) dakika sonra duracak"
            case .limitReached: return "Kayıt 3 saatte durduruldu"
            }
        }

        var message: String {
            switch self {
            case let .overrun(minutes):
                return "Planlanan bitişin üzerinden \(minutes) dakika geçti. Seans bittiyse kaydı bitirin."
            case .silence:
                return "Seans bittiyse kaydı bitirin. Sürüyorsa bu uyarıyı kapatabilirsiniz."
            case .limitSoon:
                return "Bir kayıt en fazla 3 saat sürer. Seans devam ediyorsa bitirip yeni kayıt başlatın."
            case .limitReached:
                return "Kayıt ve notlarınız saklandı. Seans sürüyorsa yeni bir kayıt başlatın."
            }
        }
    }

    struct Limits {
        var overrunGrace: TimeInterval = 15 * 60
        var overrunRepeat: TimeInterval = 30 * 60
        var silence: TimeInterval = 10 * 60
        var hardLimit: TimeInterval = 3 * 3600
        var hardLimitLead: TimeInterval = 15 * 60
        /// Denetimin ne sıklıkla yapıldığı.
        var checkInterval: TimeInterval = 15

        static var current: Limits {
            #if DEBUG
            // Geliştirme: PSIKONOT_GUARD_SCALE=60 tüm süreleri 60'a böler (3 saat → 3 dk).
            if let factor = ProcessInfo.processInfo.environment["PSIKONOT_GUARD_SCALE"].flatMap(Double.init), factor > 0 {
                return Limits(
                    overrunGrace: 15 * 60 / factor, overrunRepeat: 30 * 60 / factor, silence: 10 * 60 / factor,
                    hardLimit: 3 * 3600 / factor, hardLimitLead: 15 * 60 / factor, checkInterval: max(0.5, 15 / factor)
                )
            }
            #endif
            return Limits()
        }
    }

    let startedAt: Date
    let plannedEnd: Date?
    let limits: Limits
    private var nextOverrun: Date?
    private var silenceAlerted = false
    private var limitSoonAlerted = false
    private(set) var isSilent = false

    init(startedAt: Date, plannedEnd: Date?, limits: Limits) {
        self.startedAt = startedAt
        self.plannedEnd = plannedEnd
        self.limits = limits
        nextOverrun = plannedEnd?.addingTimeInterval(limits.overrunGrace)
    }

    /// `lastSound`: iki kanaldan birinde son ses duyulan an (hiç duyulmadıysa başlangıç).
    mutating func check(now: Date, lastSound: Date) -> [Alert] {
        let elapsed = now.timeIntervalSince(startedAt)
        if elapsed >= limits.hardLimit { return [.limitReached] }

        var alerts: [Alert] = []
        if !limitSoonAlerted, elapsed >= limits.hardLimit - limits.hardLimitLead {
            limitSoonAlerted = true
            alerts.append(.limitSoon(minutes: Self.minutes(limits.hardLimit - elapsed, roundingUp: true)))
        }

        if let plannedEnd, var next = nextOverrun, now >= next {
            alerts.append(.overrun(minutes: Self.minutes(now.timeIntervalSince(plannedEnd))))
            // Mac uykudan döndüyse kaçırılan hatırlatmalar üst üste gelmesin.
            while next <= now { next.addTimeInterval(limits.overrunRepeat) }
            nextOverrun = next
        }

        let quiet = now.timeIntervalSince(max(lastSound, startedAt))
        isSilent = quiet >= limits.silence
        if isSilent {
            if !silenceAlerted {
                silenceAlerted = true
                alerts.append(.silence(minutes: Self.minutes(quiet)))
            }
        } else {
            silenceAlerted = false
        }
        return alerts
    }

    private static func minutes(_ interval: TimeInterval, roundingUp: Bool = false) -> Int {
        max(1, Int((interval / 60).rounded(roundingUp ? .up : .down)))
    }
}

/// Uyarıları macOS bildirimi olarak gösterir. Psikolog seans sırasında çoğunlukla
/// Zoom'dadır; uygulama içindeki uyarıyı görmez. Bildirimde danışan kodu yer almaz.
@MainActor
enum RecordingNotifier {
    /// Ekran görüntüsü için `.app` paketi olmadan çalışırken bildirim merkezi kullanılamaz.
    static var isAvailable: Bool { Bundle.main.bundleURL.pathExtension == "app" }

    private static let identifierPrefix = "kayit-uyarisi-"

    static func requestAuthorizationIfNeeded() {
        guard isAvailable else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
    }

    static func post(_ alert: RecordingGuard.Alert) {
        guard isAvailable else { return }
        let content = UNMutableNotificationContent()
        content.title = alert.title
        content.body = alert.message
        switch alert {
        case .limitSoon, .limitReached: content.sound = .default
        // Seans gerçekten sürüyorsa ses danışanın duyabileceği bir yerde çalmasın.
        case .overrun, .silence: content.sound = nil
        }
        // Durdurma bildirimi kayıt bitince silinmesin; diğerleri silinir.
        let prefix = alert == .limitReached ? "kayit-durdu-" : identifierPrefix
        let request = UNNotificationRequest(identifier: prefix + UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    /// Kayıt bitince eski hatırlatmalar Bildirim Merkezi'nde kalmasın.
    static func clearDelivered() {
        guard isAvailable else { return }
        let center = UNUserNotificationCenter.current()
        let prefix = identifierPrefix
        center.getDeliveredNotifications { delivered in
            let ids = delivered.map(\.request.identifier).filter { $0.hasPrefix(prefix) }
            center.removeDeliveredNotifications(withIdentifiers: ids)
        }
    }
}
