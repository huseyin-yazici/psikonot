import AppKit
import AVFoundation

/// Kenar çubuğunda seçili olan öğe.
enum SidebarItem: Hashable {
    case newSession
    case live
    case session(UUID)
    case client(UUID)
}

/// Kenar çubuğunun gösterdiği liste.
enum SidebarMode: String, CaseIterable, Identifiable {
    case sessions, clients

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sessions: return "Seanslar"
        case .clients: return "Danışanlar"
        }
    }
}

/// Canlı ses seviyeleri. Saniyede ~12 kez değiştiği için ayrı tutulur; böylece
/// yalnızca göstergeler yeniden çizilir, not alanı gibi diğer görünümler etkilenmez.
@MainActor
final class LiveLevels: ObservableObject {
    static let historyLength = 72

    @Published private(set) var therapist = [Float](repeating: 0, count: historyLength)
    @Published private(set) var client = [Float](repeating: 0, count: historyLength)
    @Published private(set) var clientAudioHeard = false

    /// İki kanaldan birinde son ses duyulan an. Yayınlanmaz; yalnızca unutulan kayıt
    /// denetimi okur, göstergeleri yeniden çizdirmez.
    private(set) var lastSoundAt: Date?

    /// Bu seviyenin (yaklaşık -40 dB) üstü ses sayılır; oda uğultusu altında kalır.
    private static let soundThreshold: Float = 0.2

    func pushTherapist(_ level: Float) {
        therapist.removeFirst()
        therapist.append(level)
        if level > Self.soundThreshold { lastSoundAt = Date() }
    }

    func pushClient(_ level: Float) {
        client.removeFirst()
        client.append(level)
        if level > 0.15 { clientAudioHeard = true }
        if level > Self.soundThreshold { lastSoundAt = Date() }
    }

    func reset() {
        therapist = [Float](repeating: 0, count: Self.historyLength)
        client = [Float](repeating: 0, count: Self.historyLength)
        clientAudioHeard = false
        lastSoundAt = nil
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
    @Published var clientCode = "" {
        didSet {
            // Kod mevcut bir danışana denk gelince o danışanın son ayarları seçilir.
            guard Client.normalized(oldValue) != Client.normalized(clientCode), let client = matchedClient else { return }
            applyDefaults(of: client)
        }
    }
    /// Yeni seansta yazılan kod henüz bir danışana ait değilse, isteğe bağlı isim etiketi.
    @Published var newClientLabel = ""
    @Published var sidebarMode: SidebarMode = .sessions
    /// Hemen yüklenir: liste okunmadan bir danışan eklenip dosyanın üzerine yazılmasın.
    @Published private(set) var clients: [Client] = ClientStore().load()
    /// "Yeni danışan" penceresi açık mı.
    @Published var isNewClientPresented = false
    @Published var consentConfirmed = false
    @Published var errorMessage: String?
    @Published var privacyPane: PrivacyPane?
    @Published var selection: SidebarItem? = .newSession
    @Published var liveNotes = "" {
        didSet { persistLiveNotes() }
    }
    /// Yüz yüze seansta odada kaç kişi konuşacak (konuşmacı ayrımı için). 0 = bilinmiyor.
    @Published var inPersonSpeakerCount = 2
    /// Takvim yoksa seansın planlanan süresi (dakika). Son seçim hatırlanır.
    @Published var plannedMinutes = SessionController.storedPlannedMinutes() {
        didSet { UserDefaults.standard.set(plannedMinutes, forKey: Self.plannedMinutesKey) }
    }
    /// Kayıt sürerken gösterilen son uyarı (süre aşımı, uzun sessizlik, 3 saat sınırı).
    @Published private(set) var liveWarning: RecordingGuard.Alert?

    /// Bireysel seans 45–50 dk; çift, aile, EMDR ve ilk görüşme 60–90 dk.
    static let durationOptions = [30, 45, 50, 60, 90]
    static let defaultPlannedMinutes = 50
    private static let plannedMinutesKey = "plannedMinutes"

    private static func storedPlannedMinutes() -> Int {
        let stored = UserDefaults.standard.integer(forKey: plannedMinutesKey)
        return durationOptions.contains(stored) ? stored : defaultPlannedMinutes
    }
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
    let calendar = CalendarService(folder: SessionStore().root.deletingLastPathComponent())

    /// Yeni seans takvimdeki bir etkinlikten hazırlandıysa o etkinlik.
    @Published private(set) var preparedEvent: CalendarEvent?

    struct ActiveSession {
        var record: SessionRecord
        let folder: URL
        /// Takvimdeki ya da seçilen süreye göre planlanan bitiş. Yalnızca hatırlatma içindir.
        var plannedEnd: Date?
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
    private let clientStore = ClientStore()
    private static let clientsMigratedKey = "clientsMigrated"
    private var microphone: MicrophoneRecorder?
    private var systemAudio: SystemAudioRecorder?
    private var sleepActivity: NSObjectProtocol?
    private var recordingGuard: RecordingGuard?
    private var guardTimer: Timer?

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
        linkSessionsToClients()
        transcription.loadTranscripts(for: sessions)
        transcription.refreshModelState()
        calendar.reload()
        guard !isRecording else { return }
        apps = AudioAppCatalog.current()
        if sourceID != Self.allSystemAudioID, !apps.contains(where: { $0.id == sourceID }) {
            sourceID = Self.allSystemAudioID
        }
    }

    // MARK: - Takvim

    /// Takvimdeki etkinlikten yeni seansı hazırlar: kod, seans türü ve ses kaynağı.
    func prepare(_ event: CalendarEvent) {
        guard !isRecording else { return }
        preparedEvent = event
        clientCode = event.suggestedCode ?? ""
        mode = event.mode
        if let app = apps.first(where: { event.meeting?.bundleIDs.contains($0.bundleID) == true }) {
            sourceID = app.id
        } else {
            sourceID = Self.allSystemAudioID
        }
        selection = .newSession
    }

    /// Psikolog hazırlanan etkinliği kaldırdı; o etkinlik bir daha kendiliğinden gelmesin.
    func clearPreparedEvent() {
        declinedEventID = preparedEvent?.id
        preparedEvent = nil
        clientCode = ""
    }

    private var declinedEventID: String?

    /// Yeni seans açıkken şu an sürmekte olan ya da birazdan başlayacak bir etkinlik varsa,
    /// psikolog henüz bir şey yazmadıysa onu kendiliğinden hazırlar.
    func prepareCurrentEventIfIdle() {
        guard !isRecording, preparedEvent == nil, clientCode.isBlank,
              let event = calendar.current, event.id != declinedEventID else { return }
        prepare(event)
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

        RecordingNotifier.requestAuthorizationIfNeeded()

        let source: AudioSource? = mode == .online ? selectedSource : nil
        let typedCode = clientCode.trimmingCharacters(in: .whitespacesAndNewlines)
        let linkedClient = resolveClient(code: typedCode, label: newClientLabel)
        let code = linkedClient?.code ?? typedCode
        let startedAt = Date()
        var record = SessionRecord(
            id: UUID(),
            startedAt: startedAt,
            endedAt: nil,
            mode: mode,
            clientAudioSource: source?.displayName,
            consentConfirmed: consentConfirmed,
            clientCode: code.isEmpty ? nil : code,
            therapistNotes: nil,
            speakerCount: mode == .inPerson && inPersonSpeakerCount > 0 ? inPersonSpeakerCount : nil
        )
        record.plannedEnd = plannedEnd(startingAt: startedAt)
        record.clientID = linkedClient?.id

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
            active = ActiveSession(record: record, folder: sessionFolder, plannedEnd: record.plannedEnd)
            startGuard(for: record)
            if let linkedClient {
                rememberDefaults(
                    for: linkedClient.id,
                    minutes: preparedEvent == nil ? plannedMinutes : nil
                )
            }
            newClientLabel = ""
            if let event = preparedEvent, !code.isEmpty {
                calendar.remember(code: code, for: event)
            }
            preparedEvent = nil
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

    /// Takvimden gelen seansta etkinliğin bitişi; yoksa ya da bitişe 5 dk'dan az kaldıysa
    /// seçilen süre.
    private func plannedEnd(startingAt start: Date) -> Date {
        if let end = preparedEvent?.end, end > start.addingTimeInterval(5 * 60) { return end }
        return start.addingTimeInterval(Double(plannedMinutes) * 60)
    }

    /// `atLimit`: 3 saatlik sınırda kendiliğinden durduruldu.
    func stop(atLimit: Bool = false) {
        guard var session = active else { return }
        stopGuard()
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
        session.record.stoppedAtLimit = atLimit ? true : nil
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

    // MARK: - Unutulan kayıt

    func dismissLiveWarning() {
        liveWarning = nil
    }

    private func startGuard(for record: SessionRecord) {
        let limits = RecordingGuard.Limits.current
        recordingGuard = RecordingGuard(startedAt: record.startedAt, plannedEnd: record.plannedEnd, limits: limits)
        liveWarning = nil
        guardTimer = Timer.scheduledTimer(withTimeInterval: limits.checkInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkGuard() }
        }
    }

    private func stopGuard() {
        guardTimer?.invalidate()
        guardTimer = nil
        recordingGuard = nil
        liveWarning = nil
        RecordingNotifier.clearDelivered()
    }

    private func checkGuard() {
        guard active != nil, var recordingGuard else { return }
        let alerts = recordingGuard.check(now: Date(), lastSound: levels.lastSoundAt ?? recordingGuard.startedAt)
        self.recordingGuard = recordingGuard
        if alerts.contains(.limitReached) {
            stop(atLimit: true)
            RecordingNotifier.post(.limitReached)
            return
        }
        for alert in alerts {
            RecordingNotifier.post(alert)
            liveWarning = alert
        }
        // Ses geri geldiyse sessizlik uyarısı kendiliğinden kalkar.
        if case .silence = liveWarning, !recordingGuard.isSilent { liveWarning = nil }
    }

    // MARK: - Danışanlar

    func client(_ id: UUID?) -> Client? {
        guard let id else { return nil }
        return clients.first { $0.id == id }
    }

    func client(matchingCode code: String) -> Client? {
        let key = Client.normalized(code)
        guard !key.isEmpty else { return nil }
        return clients.first { $0.normalizedCode == key }
    }

    /// Yeni seansta yazılan kodun ait olduğu danışan.
    var matchedClient: Client? { client(matchingCode: clientCode) }

    func client(for saved: SavedSession) -> Client? { client(saved.record.clientID) }

    /// Danışanın seansları, en yenisi başta. Süren kayıt dahil değil.
    func sessions(of client: Client) -> [SavedSession] {
        sessions.filter { $0.record.clientID == client.id && $0.id != active?.record.id }
    }

    /// Kayıt sürerken: bu kaçıncı seans, bir önceki seans hangisi.
    func liveContext(for active: ActiveSession) -> (client: Client, number: Int, previous: SavedSession?)? {
        guard let client = client(active.record.clientID) else { return nil }
        let past = sessions(of: client)
        return (client, past.count + 1, past.first)
    }

    /// Kod ile danışanı bulur; yoksa yeni danışan olarak ekler. Kod boşsa danışansız seans.
    private func resolveClient(code: String, label: String?) -> Client? {
        guard !Client.normalized(code).isEmpty else { return nil }
        if let existing = client(matchingCode: code) { return existing }
        return addClient(code: code, label: label)
    }

    @discardableResult
    func addClient(code: String, label: String?) -> Client? {
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !Client.normalized(code).isEmpty else { return nil }
        if let existing = client(matchingCode: code) { return existing }
        var client = Client(code: code)
        client.label = label?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        clients.append(client)
        persistClients()
        return client
    }

    /// Danışan bilgilerini kaydeder. Kod değiştiyse bağlı seansların kodu da güncellenir.
    /// Hata varsa açıklamasını döndürür.
    @discardableResult
    func updateClient(_ updated: Client) -> String? {
        guard let index = clients.firstIndex(where: { $0.id == updated.id }) else { return nil }
        var updated = updated
        updated.code = updated.code.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.label = updated.trimmedLabel
        guard !updated.normalizedCode.isEmpty else { return "Danışan kodu boş olamaz." }
        if clients.contains(where: { $0.id != updated.id && $0.normalizedCode == updated.normalizedCode }) {
            return "“\(updated.code)” kodu başka bir danışanda kullanılıyor."
        }
        let old = clients[index]
        clients[index] = updated
        persistClients()
        if old.code != updated.code {
            for saved in sessions where saved.record.clientID == updated.id {
                var record = saved.record
                record.clientCode = updated.code
                try? store.save(record, in: saved.folder)
            }
            sessions = store.all()
        }
        return nil
    }

    /// Danışanı listeden kaldırır. Seansları silinmez; kodları seans dosyasında kalır.
    func deleteClient(_ client: Client) {
        clients.removeAll { $0.id == client.id }
        persistClients()
        for saved in sessions where saved.record.clientID == client.id {
            var record = saved.record
            record.clientID = nil
            try? store.save(record, in: saved.folder)
        }
        sessions = store.all()
        if selection == .client(client.id) { selection = nil }
    }

    /// Danışan sayfasındaki "Yeni seans": yeni seansı bu danışanla hazırlar.
    func prepareSession(for client: Client) {
        guard !isRecording else { return }
        preparedEvent = nil
        clientCode = client.code
        applyDefaults(of: client)
        sidebarMode = .sessions
        selection = .newSession
    }

    private func applyDefaults(of client: Client) {
        guard !isRecording else { return }
        if let mode = client.defaultMode, SessionMode.recordable.contains(mode) { self.mode = mode }
        if let minutes = client.defaultMinutes, Self.durationOptions.contains(minutes) { plannedMinutes = minutes }
        if let count = client.defaultSpeakerCount { inPersonSpeakerCount = count }
    }

    /// Seans başlarken seçilen ayarlar danışanın varsayılanı olur.
    private func rememberDefaults(for id: UUID, minutes: Int?) {
        guard let index = clients.firstIndex(where: { $0.id == id }) else { return }
        clients[index].defaultMode = mode
        if let minutes { clients[index].defaultMinutes = minutes }
        if mode == .inPerson { clients[index].defaultSpeakerCount = inPersonSpeakerCount }
        persistClients()
    }

    /// Danışana bağlı olmayan, kodlu seansları koduna göre bağlar. İlk açılışta (eski
    /// seanslar için) eksik danışanları da oluşturur; sonra yalnızca var olanlara bağlar,
    /// böylece listeden kaldırılan danışan kendiliğinden geri gelmez.
    private func linkSessionsToClients() {
        let migrate = !UserDefaults.standard.bool(forKey: Self.clientsMigratedKey)
        var addedClient = false
        var linked = false
        for saved in sessions where saved.record.clientID == nil {
            guard let code = saved.record.clientCode, !Client.normalized(code).isEmpty else { continue }
            var client = self.client(matchingCode: code)
            if client == nil, migrate {
                let created = Client(code: code.trimmingCharacters(in: .whitespacesAndNewlines))
                clients.append(created)
                client = created
                addedClient = true
            }
            guard let client else { continue }
            var record = saved.record
            record.clientID = client.id
            try? store.save(record, in: saved.folder)
            linked = true
        }
        if addedClient { persistClients() }
        if migrate { UserDefaults.standard.set(true, forKey: Self.clientsMigratedKey) }
        if linked { sessions = store.all() }
    }

    private func persistClients() {
        #if DEBUG
        if isPreview { return }
        #endif
        do {
            try clientStore.save(clients)
        } catch {
            errorMessage = "Danışan listesi kaydedilemedi: \(error.localizedDescription)"
        }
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

    /// Başka yerde kaydedilmiş bir ses ya da video dosyasını seans olarak ekler ve metne çevirir.
    /// Ses dosyası seans klasörüne kopyalanır. Videodan (Zoom .mp4, iPhone .mov) yalnızca ses
    /// alınır; görüntü kopyalanmaz. Asıl dosyaya dokunulmaz.
    @discardableResult
    func importAudio(from url: URL, clientCode: String, clientLabel: String? = nil, speakerCount: Int?) async -> SavedSession? {
        errorMessage = nil
        do {
            let isVideo = MediaImport.isVideo(url)
            guard let duration = await MediaImport.audioDuration(of: url) else {
                throw isVideo ? MediaImportError.noAudio : RecorderError.unsupportedFormat
            }
            let created = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
            let linkedClient = resolveClient(code: clientCode.trimmingCharacters(in: .whitespacesAndNewlines), label: clientLabel)
            let code = linkedClient?.code ?? clientCode.trimmingCharacters(in: .whitespacesAndNewlines)
            let fileExtension = isVideo || url.pathExtension.isEmpty ? "m4a" : url.pathExtension.lowercased()
            var record = SessionRecord(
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
            record.clientID = linkedClient?.id
            let folder = try store.createFolder(for: record)
            do {
                let destination = folder.appending(path: record.importedFileName!)
                if isVideo {
                    try await MediaImport.extractAudio(from: url, to: destination)
                } else {
                    try FileManager.default.copyItem(at: url, to: destination)
                }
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

    /// Önizleme seanslarının klasörü. Gerçek kayıt klasörü değil: önizlemede not yazılırsa
    /// gerçek seansların arasına dosya düşmesin.
    private var previewFolder: URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "psikonot-onizleme", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Yalnızca ekran görüntüsü almak için: gerçek kayıt başlatmadan arayüz durumunu doldurur.
    func loadPreviewState(_ state: String) {
        isPreview = true
        apps = [AudioApp(bundleID: "us.zoom.xos", name: "zoom.us", processObjects: [])]
        var ay = Client(code: "AY-03", label: "Ayşe Yıldız")
        ay.defaultMode = .online
        ay.defaultMinutes = 50
        ay.consentFormDate = Date(timeIntervalSinceNow: -86_400 * 40)
        ay.notes = "Başvuru nedeni: iş yerinde kaygı ve uyku sorunları. Hedef: otomatik düşünceleri fark edip sınamak."
        var mk = Client(code: "MK-11", label: "Murat K.")
        mk.defaultMode = .inPerson
        clients = [ay, mk, Client(code: "ES-07"), Client(code: "DK-02", label: "Deniz")]
        func record(hoursAgo: Double, minutes: Double?, mode: SessionMode, code: String?, notes: String? = nil) -> SavedSession {
            let start = Date(timeIntervalSinceNow: -hoursAgo * 3600)
            var record = SessionRecord(id: UUID(), startedAt: start, endedAt: minutes.map { start.addingTimeInterval($0 * 60) },
                                       mode: mode, clientAudioSource: mode == .online ? "zoom.us" : nil,
                                       consentConfirmed: true, clientCode: code, therapistNotes: notes)
            record.clientID = code.flatMap { client(matchingCode: $0)?.id }
            return SavedSession(record: record, folder: previewFolder)
        }
        sessions = [
            record(hoursAgo: 2, minutes: 50, mode: .online, code: "AY-03",
                   notes: "İş yerindeki çatışma yine gündemde. Otomatik düşünce kaydı ödevini konuştuk, iki örnek getirmiş."),
            record(hoursAgo: 5, minutes: 45, mode: .inPerson, code: "MK-11"),
            record(hoursAgo: 27, minutes: nil, mode: .inPerson, code: nil),
            record(hoursAgo: 75, minutes: 52, mode: .online, code: "ES-07"),
            record(hoursAgo: 24 * 12, minutes: 48, mode: .online, code: "AY-03"),
        ]
        let soon = Date(timeIntervalSinceNow: 4 * 60)
        let previewEvents = [
            CalendarEvent(id: "1", title: "Seans – Deniz", start: soon, end: soon.addingTimeInterval(50 * 60),
                          meeting: .zoom, titleKey: "a", suggestedCode: "DK-02"),
            CalendarEvent(id: "2", title: "Çift görüşmesi", start: soon.addingTimeInterval(2 * 3600),
                          end: soon.addingTimeInterval(2 * 3600 + 60 * 60), meeting: nil, titleKey: "b", suggestedCode: nil),
        ]
        // "new-nocal": takvim bağlanmamış hâl (bağlama önerisi).
        if state != "new-nocal" { calendar.loadPreview(previewEvents) }
        switch state {
        case "recording", "recording-warning":
            if state == "recording-warning" { liveWarning = .overrun(minutes: 15) }
            var live = SessionRecord(id: UUID(), startedAt: Date(timeIntervalSinceNow: -754), endedAt: nil,
                                     mode: .online, clientAudioSource: "zoom.us", consentConfirmed: true,
                                     clientCode: "AY-03", therapistNotes: nil)
            live.clientID = ay.id
            active = ActiveSession(
                record: live,
                folder: previewFolder,
                plannedEnd: Date(timeIntervalSinceNow: -754 + 50 * 60)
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
        case "client":
            sidebarMode = .clients
            selection = .client(ay.id)
        case "new-nocal":
            consentConfirmed = true
            clientCode = "AY-03"
            selection = .newSession
        default:
            consentConfirmed = true
            prepare(previewEvents[0])
        }
    }
    #endif
}

extension String {
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
