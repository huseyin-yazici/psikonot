import Combine
import Foundation

/// Kayıt ya da metne çevirme sürerken diske küçük bir işaret dosyası bırakır.
/// Otomatik kurulum betiği (`scripts/install.sh`) bu dosya varken uygulamayı kapatmaz;
/// iş bitene kadar bekler. Böylece kod güncellemesi bir seans kaydını asla bölmez.
///
/// Dosya: `~/Library/Application Support/Psikonot/mesgul`, içinde işlem numarası (PID)
/// ve neden ("kayit" / "ceviri"). Uygulama çökerse PID artık yaşamadığı için betik
/// dosyayı yok sayar.
@MainActor
final class BusyMarker {
    static let url = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appending(path: "Psikonot/mesgul")

    private var cancellable: AnyCancellable?

    init(session: SessionController) {
        #if DEBUG
        // Ekran görüntüsü ve testler gerçek işareti etkilemesin.
        if ProcessInfo.processInfo.environment["PSIKONOT_SNAPSHOT"] != nil { return }
        #endif
        Self.write(nil)
        cancellable = session.$active
            .combineLatest(session.transcription.$jobs)
            .map { active, jobs -> String? in
                if active != nil { return "kayit" }
                let working = jobs.values.contains { job in
                    if case .failed = job.phase { return false }
                    return true
                }
                return working ? "ceviri" : nil
            }
            .removeDuplicates()
            .sink { Self.write($0) }
    }

    private static func write(_ reason: String?) {
        guard let reason else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? "\(ProcessInfo.processInfo.processIdentifier) \(reason)\n".write(to: url, atomically: true, encoding: .utf8)
    }

    /// Uygulama kapanırken işareti kaldır.
    static func clear() {
        write(nil)
    }
}
