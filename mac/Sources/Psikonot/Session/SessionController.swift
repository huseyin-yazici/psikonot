import AppKit
import AVFoundation

/// Kenar çubuğunda seçili olan öğe.
enum SidebarItem: Hashable {
    case newSession
    case live
    case session(UUID)
}

/// Canlı ses seviyeleri. Saniyede ~12 kez değiştiği için ayrı tutulur; böylece
/// yalnızca göstergeler yeniden çizilir, not alanı gibi diğer görünümler etkilenmez.
@MainActor
final class LiveLevels: ObservableObject {
    static let historyLength = 72

    @Published private(set) var therapist = [Float](repeating: 0, count: historyLength)
    @Published private(set) var client = [Float](repeating: 0, count: historyLength)
    @Published private(set) var clientAudioHeard = false

    func pushTherapist(_ level: Float) {
        therapist.removeFirst()
        therapist.append(level)
    }

    func pushClient(_ level: Float) {
        client.removeFirst()
        client.append(level)
        if level > 0.15 { clientAudioHeard = true }
    }

    func reset() {
        therapist = [Float](repeating: 0, count: Self.historyLength)
        client = [Float](repeating: 0, count: Self.historyLength)
        clientAudioHeard = false
    }

    #if DEBUG
    func loadPreview() {
        func wave(_ i: Int, speed: Double, base: Double, depth: Double, talking: Bool) -> Float {
            let swing: Double = abs(sin(Double(i) * speed))
            let gate: Double = talking ? 1 : 0.12
            return Float(base + depth * swing * gate)
        }
        therapist = (0..<Self.historyLength).map { wave($0, speed: 0.37, base: 0.08, depth: 0.75, talking: $0 % 24 < 13) }
        client = (0..<Self.historyLength).map { wave($0, speed: 0.23, base: 0.06, depth: 0.6, talking: $0 % 24 >= 11) }
        clientAudioHeard = true
    }
    #endif
}

/// Seansı başlatıp bitiren, arayüzün durumunu tutan ana sınıf.
@MainActor
final class SessionController: ObservableObject {
    static let allSystemAudioID = "__tum-sistem__"

    @Published var mode: SessionMode = .online
    @Published var sourceID: String = SessionController.allSystemAudioID
    @Published var clientCode = ""
    @Published var consentConfirmed = false
    @Published var errorMessage: String?
    @Published var privacyPane: PrivacyPane?
    @Published var selection: SidebarItem? = .newSession
    @Published var liveNotes = "" {
        didSet { persistLiveNotes() }
    }
    /// Yüz yüze seansta odada kaç kişi konuşacak (konuşmacı ayrımı için). 0 = bilinmiyor.
    @Published var inPersonSpeakerCount = 2
    /// Dosya seçme penceresi açık mı.
    @Published var isImporterPresented = false
    /// Seçilen ve içe aktarma onayı bekleyen dosya.
    @Published var pendingImport: PendingImport?

    struct PendingImport: Identifiable {
        let id = UUID()
        let url: URL
    }

    @Published private(set) var apps: [AudioApp] = []
    @Published private(set) var active: ActiveSession?
    @Published private(set) var isStarting = false
    @Published private(set) var sessions: [SavedSession] = []

    let levels = LiveLevels()
    let transcription = TranscriptionService(store: SessionStore())

    struct ActiveSession {
        var record: SessionRecord
        let folder: URL
    }

    enum PrivacyPane {
        case microphone
        case systemAudio

        var url: URL {
            switch self {
            case .microphone:
                return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!
            case .systemAudio:
                return URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!
            }
        }
    }

    private let store = SessionStore()
    private var microphone: MicrophoneRecorder?
    private var systemAudio: SystemAudioRecorder?
    private var sleepActivity: NSObjectProtocol?

    var isRecording: Bool { active != nil }

    var selectedSource: AudioSource {
        apps.first { $0.id == sourceID }.map(AudioSource.app) ?? .allSystemAudio
    }

    var microphoneName: String {
        AVCaptureDevice.default(for: .audio)?.localizedName ?? "Varsayılan mikrofon"
    }

    func session(_ id: UUID) -> SavedSession? {
        sessions.first { $0.id == id }
    }

    /// Ses çalan uygulamaları ve seans listesini yeniler.
    func refresh() {
        #if DEBUG
        if isPreview { return }
        #endif
        sessions = store.all()
        transcription.loadTranscripts(for: sessions)
        transcription.refreshModelState()
        guard !isRecording else { return }
        apps = AudioAppCatalog.current()
        if sourceID != Self.allSystemAudioID, !apps.contains(where: { $0.id == sourceID }) {
            sourceID = Self.allSystemAudioID
        }
    }

    // MARK: - Kayıt

    func start() async {
        guard !isRecording, !isStarting, consentConfirmed else { return }
        isStarting = true
        defer { isStarting = false }
        errorMessage = nil
        privacyPane = nil

        guard await Self.requestMicrophoneAccess() else {
            errorMessage = "Psikonot'un mikrofona erişim izni yok. Sistem Ayarları'ndan izin verip tekrar deneyin."
            privacyPane = .microphone
            return
        }

        let source: AudioSource? = mode == .online ? selectedSource : nil
        let code = clientCode.trimmingCharacters(in: .whitespacesAndNewlines)
        let record = SessionRecord(
            id: UUID(),
            startedAt: Date(),
            endedAt: nil,
            mode: mode,
            clientAudioSource: source?.displayName,
            consentConfirmed: consentConfirmed,
            clientCode: code.isEmpty ? nil : code,
            therapistNotes: nil,
            speakerCount: mode == .inPerson && inPersonSpeakerCount > 0 ? inPersonSpeakerCount : nil
        )

        var folder: URL?
        do {
            let sessionFolder = try store.createFolder(for: record)
            folder = sessionFolder
            // Bilgiyi baştan yaz: uygulama çökerse de seansın kaydı kalsın.
            try store.save(record, in: sessionFolder)

            let levels = levels
            let microphone = MicrophoneRecorder()
            try microphone.start(outputURL: sessionFolder.appending(path: SessionStore.microphoneFile)) { level in
                levels.pushTherapist(level)
            }
            self.microphone = microphone

            if let source {
                let systemAudio = SystemAudioRecorder()
                do {
                    try systemAudio.start(
                        source: source,
                        outputURL: sessionFolder.appending(path: SessionStore.clientFile)
                    ) { level in
                        levels.pushClient(level)
                    }
                } catch {
                    privacyPane = .systemAudio
                    throw error
                }
                self.systemAudio = systemAudio
            }

            sleepActivity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiated, .idleSystemSleepDisabled],
                reason: "Seans kaydı sürüyor"
            )
            active = ActiveSession(record: record, folder: sessionFolder)
            // Model seans sürerken yüklensin; bitince çeviri beklemeden başlasın.
            transcription.keepLoaded = true
            transcription.prepare()
            liveNotes = ""
            selection = .live
        } catch {
            microphone?.stop()
            microphone = nil
            systemAudio = nil
            if let folder { try? FileManager.default.removeItem(at: folder) }
            errorMessage = "Kayıt başlatılamadı: \(error.localizedDescription)"
        }
    }

    func stop() {
        guard var session = active else { return }
        systemAudio?.stop()
        microphone?.stop()
        if let micStart = microphone?.startClock.seconds, let clientStart = systemAudio?.startClock.seconds {
            session.record.clientChannelOffset = clientStart - micStart
        }
        systemAudio = nil
        microphone = nil

        if let sleepActivity { ProcessInfo.processInfo.endActivity(sleepActivity) }
        sleepActivity = nil

        session.record.endedAt = Date()
        session.record.therapistNotes = liveNotes.isBlank ? nil : liveNotes
        do {
            try store.save(session.record, in: session.folder)
        } catch {
            errorMessage = "Seans bilgisi kaydedilemedi: \(error.localizedDescription)"
        }

        active = nil
        consentConfirmed = false // Rıza her seans için ayrıca onaylanır.
        clientCode = ""
        levels.reset()
        sessions = store.all()
        selection = .session(session.record.id)

        if transcription.modelState.isAvailable {
            transcription.enqueue(SavedSession(record: session.record, folder: session.folder))
        }
        transcription.keepLoaded = false
    }

    // MARK: - Seans düzenleme

    func updateNotes(_ notes: String, for id: UUID) {
        guard let index = sessions.firstIndex(where: { $0.id == id }) else { return }
        var record = sessions[index].record
        record.therapistNotes = notes.isBlank ? nil : notes
        let folder = sessions[index].folder
        try? store.save(record, in: folder)
        sessions[index] = SavedSession(record: record, folder: folder)
    }

    // MARK: - Dosya içe aktarma

    /// Başka yerde kaydedilmiş bir ses dosyasını seans olarak ekler ve metne çevirir.
    /// Dosya seans klasörüne kopyalanır; asıl dosyaya dokunulmaz.
    @discardableResult
    func importAudio(from url: URL, clientCode: String, speakerCount: Int?) -> SavedSession? {
        errorMessage = nil
        do {
            let audio = try AVAudioFile(forReading: url)
            let duration = Double(audio.length) / audio.fileFormat.sampleRate
            let created = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
            let code = clientCode.trimmingCharacters(in: .whitespacesAndNewlines)
            let fileExtension = url.pathExtension.isEmpty ? "m4a" : url.pathExtension.lowercased()
            let record = SessionRecord(
                id: UUID(),
                startedAt: created,
                endedAt: created.addingTimeInterval(duration),
                mode: .imported,
                clientAudioSource: nil,
                consentConfirmed: true,
                clientCode: code.isEmpty ? nil : code,
                therapistNotes: nil,
                speakerCount: speakerCount,
                importedFileName: "ice-aktarilan.\(fileExtension)"
            )
            let folder = try store.createFolder(for: record)
            do {
                try FileManager.default.copyItem(at: url, to: folder.appending(path: record.importedFileName!))
                try store.save(record, in: folder)
            } catch {
                try? FileManager.default.removeItem(at: folder)
                throw error
            }

            let saved = SavedSession(record: record, folder: folder)
            sessions = store.all()
            selection = .session(record.id)
            if transcription.modelState.isAvailable {
                transcription.enqueue(saved)
            }
            return saved
        } catch {
            errorMessage = "Dosya içe aktarılamadı: \(error.localizedDescription)"
            return nil
        }
    }

    func moveToTrash(_ session: SavedSession) {
        do {
            try store.moveToTrash(session)
            sessions.removeAll { $0.id == session.id }
            selection = .newSession
        } catch {
            errorMessage = "Seans Çöp Kutusu'na taşınamadı: \(error.localizedDescription)"
        }
    }

    func reveal(_ session: SavedSession) {
        NSWorkspace.shared.activateFileViewerSelecting([session.folder])
    }

    func openRecordingsFolder() {
        try? store.prepareRoot()
        NSWorkspace.shared.open(store.root)
    }

    func openPrivacySettings() {
        if let privacyPane { NSWorkspace.shared.open(privacyPane.url) }
    }

    private func persistLiveNotes() {
        guard var session = active else { return }
        session.record.therapistNotes = liveNotes
        try? store.save(session.record, in: session.folder)
        active = session
    }

    private static func requestMicrophoneAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }

    // MARK: - Önizleme

    #if DEBUG
    /// Ekran görüntüsü modunda diskteki gerçek seanslar örnek verilerin üzerine yazılmasın.
    private var isPreview = false

    /// Yalnızca ekran görüntüsü almak için: gerçek kayıt başlatmadan arayüz durumunu doldurur.
    func loadPreviewState(_ state: String) {
        isPreview = true
        apps = [AudioApp(bundleID: "us.zoom.xos", name: "zoom.us", processObjects: [])]
        func record(hoursAgo: Double, minutes: Double?, mode: SessionMode, code: String?, notes: String? = nil) -> SavedSession {
            let start = Date(timeIntervalSinceNow: -hoursAgo * 3600)
            return SavedSession(
                record: SessionRecord(id: UUID(), startedAt: start, endedAt: minutes.map { start.addingTimeInterval($0 * 60) },
                                      mode: mode, clientAudioSource: mode == .online ? "zoom.us" : nil,
                                      consentConfirmed: true, clientCode: code, therapistNotes: notes),
                folder: store.root
            )
        }
        sessions = [
            record(hoursAgo: 2, minutes: 50, mode: .online, code: "AY-03",
                   notes: "İş yerindeki çatışma yine gündemde. Otomatik düşünce kaydı ödevini konuştuk, iki örnek getirmiş."),
            record(hoursAgo: 5, minutes: 45, mode: .inPerson, code: "MK-11"),
            record(hoursAgo: 27, minutes: nil, mode: .inPerson, code: nil),
            record(hoursAgo: 75, minutes: 52, mode: .online, code: "ES-07"),
            record(hoursAgo: 24 * 12, minutes: 48, mode: .online, code: "AY-03"),
        ]
        switch state {
        case "recording":
            active = ActiveSession(
                record: SessionRecord(id: UUID(), startedAt: Date(timeIntervalSinceNow: -754), endedAt: nil,
                                      mode: .online, clientAudioSource: "zoom.us", consentConfirmed: true,
                                      clientCode: "AY-03", therapistNotes: nil),
                folder: store.root
            )
            liveNotes = "Uyku düzeni bozulmuş, son iki haftadır gece 3'te uyanıyor.\nAnnesiyle görüşme sonrası kaygı artıyor."
            levels.loadPreview()
            selection = .live
        case "detail":
            let sample: [(Transcript.Speaker, Double, String)] = [
                (.therapist, 2, "Hoş geldiniz. Geçen haftadan bu yana neler oldu, nasıl geçti haftanız?"),
                (.client, 7, "Aslında uykularım biraz daha iyiydi, gece üçte uyanmalar azaldı. Ama iş yeri hâlâ çok zor."),
                (.therapist, 15, "Uykunuzun biraz düzelmesi güzel bir gelişme. İş yerindeki gerginlik ne zaman artıyor, bir örnek verebilir misiniz?"),
                (.client, 23, "Özellikle pazartesi sabahları, müdürümüzle haftalık toplantı yaptığımızda. Kalbim hızlanıyor, ellerim terliyor."),
                (.therapist, 34, "O toplantıda aklınızdan geçen ilk düşünce neydi?"),
                (.client, 38, "Kesin işten çıkarılacağım, herkes beni yetersiz buluyor diye düşündüm."),
            ]
            transcription.loadPreview(
                transcript: Transcript(
                    model: TranscriptionService.modelVariant, createdAt: Date(), processingSeconds: 212,
                    lines: sample.map { Transcript.Line(speaker: $0.0, start: $0.1, end: $0.1 + 6, text: $0.2) }
                ),
                for: sessions[0].id
            )
            transcription.loadPreviewJob(.init(phase: .transcribing(.client), progress: 0.62), for: sessions[1].id)
            selection = .session(sessions[0].id)
        case "imported":
            let base = sessions[0]
            var record = base.record
            record = SessionRecord(id: record.id, startedAt: record.startedAt, endedAt: record.endedAt, mode: .imported,
                                   clientAudioSource: nil, consentConfirmed: true, clientCode: "MK-11",
                                   therapistNotes: nil, speakerCount: 2, importedFileName: "ice-aktarilan.mp3")
            sessions[0] = SavedSession(record: record, folder: base.folder)
            let sample: [(Int, Double, String)] = [
                (0, 1, "Bu hafta biraz daha iyiydim ama pazartesi yine zorlandım."),
                (1, 6, "Pazartesi ne oldu, biraz anlatır mısın?"),
                (0, 10, "Toplantıda söz aldım, sesim titredi, herkes bana bakıyor gibi geldi."),
                (1, 17, "O an aklından geçen ilk düşünce neydi?"),
                (0, 21, "Yine rezil olacağım diye düşündüm."),
            ]
            transcription.loadPreview(
                transcript: Transcript(
                    model: TranscriptionService.modelVariant, createdAt: Date(), processingSeconds: 21,
                    lines: sample.map { Transcript.Line(speaker: .room, start: $0.1, end: $0.1 + 4, text: $0.2, speakerIndex: $0.0) },
                    therapistSpeakerIndex: 1
                ),
                for: record.id
            )
            selection = .session(record.id)
        case "transcribing":
            transcription.loadPreviewJob(.init(phase: .transcribing(.client), progress: 0.62), for: sessions[0].id)
            selection = .session(sessions[0].id)
        default:
            consentConfirmed = true
            clientCode = "AY-03"
            selection = .newSession
        }
    }
    #endif
}

extension String {
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
