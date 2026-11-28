import AppKit
import Foundation
import SpeakerKit
import WhisperKit

// WhisperKit örneğine aynı anda tek bir iş erişir (kuyruk sırayla çalışır).
extension WhisperKit: @retroactive @unchecked Sendable {}

/// Seans kayıtlarını bu Mac'te Türkçe metne çevirir. Ses dışarı çıkmaz.
///
/// İki model kullanılır, ikisi de `~/Library/Application Support/Psikonot/Modeller` altında:
/// - **Whisper** (~627 MB): konuşmayı metne çevirir.
/// - **SpeakerKit** (~11 MB): tek kaynaklı kayıtlarda (yüz yüze seans, içe aktarılan dosya)
///   kimin konuştuğunu sesten ayırır. Online seansta buna gerek yok; kanallar zaten ayrı.
///
/// İlk yüklemede macOS modelleri Neural Engine için derler (birkaç dakika); sonraki
/// yüklemeler saniyeler sürer. Bu yüzden modeller kayıt sürerken arka planda yüklenir.
@MainActor
final class TranscriptionService: ObservableObject {
    static let modelVariant = "openai_whisper-large-v3-v20240930_626MB"

    enum ModelState: Equatable {
        case notDownloaded
        case downloading(Double)
        case onDisk
        case loading
        case loaded
        case failed(String)

        var isAvailable: Bool {
            switch self {
            case .onDisk, .loading, .loaded: return true
            default: return false
            }
        }
    }

    struct Job: Equatable {
        enum Phase: Equatable {
            case queued
            case loadingModel
            case transcribing(Transcript.Speaker)
            case separatingSpeakers
            case failed(String)
        }

        var phase: Phase
        var progress: Double
    }

    @Published private(set) var modelState: ModelState = .notDownloaded
    /// Süren ya da sırada bekleyen çeviriler (seans kimliğine göre). Biten iş listeden çıkar.
    @Published private(set) var jobs: [UUID: Job] = [:]
    /// Okunmuş metin dökümleri. Diskten bir kez okunur.
    @Published private(set) var transcripts: [UUID: Transcript] = [:]

    private let store: SessionStore
    private var whisper: WhisperKit?
    private var speakerKit: SpeakerKit?
    private var loadTask: Task<WhisperKit, Error>?
    private var queue: [SavedSession] = []
    private var isWorking = false

    private let modelsRoot = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appending(path: "Psikonot/Modeller", directoryHint: .isDirectory)

    private var whisperFolder: URL {
        modelsRoot.appending(path: "models/argmaxinc/whisperkit-coreml/\(Self.modelVariant)", directoryHint: .isDirectory)
    }

    private var speakerFolder: URL {
        modelsRoot.appending(path: "models/argmaxinc/speakerkit-coreml", directoryHint: .isDirectory)
    }

    private var hasWhisperModel: Bool {
        FileManager.default.fileExists(atPath: whisperFolder.appending(path: "AudioEncoder.mlmodelc").path)
    }

    private var hasSpeakerModel: Bool {
        FileManager.default.fileExists(atPath: speakerFolder.appending(path: "speaker_segmenter").path)
    }

    /// İndirilecek toplam boyut (eksik modellere göre).
    var downloadSizeText: String {
        switch (hasWhisperModel, hasSpeakerModel) {
        case (false, false): return "640 MB"
        case (false, true): return "627 MB"
        default: return "11 MB"
        }
    }

    init(store: SessionStore) {
        self.store = store
        refreshModelState()
    }

    // MARK: - Modeller

    func refreshModelState() {
        switch modelState {
        case .downloading, .loading, .loaded: return
        default: break
        }
        modelState = hasWhisperModel && hasSpeakerModel ? .onDisk : .notDownloaded
    }

    /// Eksik modelleri indirir. Kullanıcı düğmeye bastığında çağrılır; kendiliğinden indirme yapılmaz.
    func downloadModel() async {
        if case .downloading = modelState { return }
        modelState = .downloading(0)
        do {
            try FileManager.default.createDirectory(at: modelsRoot, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var root = modelsRoot
            try? root.setResourceValues(values)

            if !hasWhisperModel {
                _ = try await WhisperKit.download(variant: Self.modelVariant, downloadBase: modelsRoot) { progress in
                    let fraction = progress.fractionCompleted * 0.97
                    Task { @MainActor [weak self] in
                        if case .downloading = self?.modelState { self?.modelState = .downloading(fraction) }
                    }
                }
            }
            if !hasSpeakerModel {
                _ = try await SpeakerKit(PyannoteConfig(
                    downloadBase: modelsRoot.path, download: true, load: false, verbose: false, logLevel: .error
                ))
            }
            modelState = .onDisk
            startQueueIfPossible()
        } catch {
            modelState = .failed("Model indirilemedi: \(error.localizedDescription)")
        }
    }

    /// Modeli belleğe yükler. Kayıt başlarken çağrılır ki seans bitince hazır olsun.
    func prepare() {
        guard modelState.isAvailable, whisper == nil, loadTask == nil else { return }
        _ = loadModel()
    }

    private func loadModel() -> Task<WhisperKit, Error> {
        if let loadTask { return loadTask }
        modelState = .loading
        let config = WhisperKitConfig(
            model: Self.modelVariant,
            downloadBase: modelsRoot,
            modelFolder: whisperFolder.path,
            tokenizerFolder: modelsRoot,
            verbose: false,
            logLevel: .error,
            prewarm: false,
            load: true,
            download: false
        )
        let task = Task { try await WhisperKit(config) }
        loadTask = task
        Task {
            do {
                whisper = try await task.value
                modelState = .loaded
            } catch {
                modelState = .failed("Model yüklenemedi: \(error.localizedDescription)")
            }
            loadTask = nil
        }
        return task
    }

    private func loadSpeakerKit() async throws -> SpeakerKit {
        if let speakerKit { return speakerKit }
        let loaded = try await SpeakerKit(PyannoteConfig(
            modelFolder: speakerFolder.path, download: false, load: true, verbose: false, logLevel: .error
        ))
        speakerKit = loaded
        return loaded
    }

    /// Kayıt sürerken modeller bellekte tutulur; seans bitip kuyruk boşalınca bırakılır.
    /// Kayıt sürerken başlayan çeviriler de yavaşlatılır (tek iş parçacığı, düşük öncelik):
    /// ardışık seanslarda önceki seansın çevirisi Zoom'u ve kaydı zorlamasın.
    @Published var keepLoaded = false {
        didSet { if !keepLoaded { unloadIfIdle() } }
    }

    /// Modeller bellekte ~1 GB yer tutar; iş bitince ve kayıt yokken bırakılır.
    private func unloadIfIdle() {
        guard !keepLoaded, !isWorking, queue.isEmpty else { return }
        if let whisper {
            Task { await whisper.unloadModels() }
            self.whisper = nil
            modelState = .onDisk
        }
        speakerKit = nil
    }

    // MARK: - Kuyruk

    func transcript(for session: SavedSession) -> Transcript? {
        transcripts[session.id]
    }

    /// Seans listesi yüklenince diskteki dökümleri bir kez okur.
    func loadTranscripts(for sessions: [SavedSession]) {
        for session in sessions where transcripts[session.id] == nil {
            if let loaded = store.loadTranscript(in: session.folder) {
                transcripts[session.id] = loaded
            }
        }
    }

    func enqueue(_ session: SavedSession) {
        guard jobs[session.id] == nil || isFailed(session.id) else { return }
        queue.removeAll { $0.id == session.id }
        queue.append(session)
        jobs[session.id] = Job(phase: .queued, progress: 0)
        startQueueIfPossible()
    }

    /// Konuşmacı ayrımında psikoloğun hangi kişi olduğunu değiştirir.
    func setTherapist(_ index: Int, for session: SavedSession) {
        guard var transcript = transcripts[session.id] else { return }
        transcript.therapistSpeakerIndex = index
        transcripts[session.id] = transcript
        try? store.saveTranscript(transcript, in: session.folder)
    }

    private func isFailed(_ id: UUID) -> Bool {
        if case .failed = jobs[id]?.phase { return true }
        return false
    }

    private func startQueueIfPossible() {
        guard !isWorking, modelState.isAvailable, !queue.isEmpty else { return }
        isWorking = true
        Task(priority: keepLoaded ? .utility : nil) {
            while let next = queue.first {
                queue.removeFirst()
                await run(next)
            }
            isWorking = false
            unloadIfIdle()
        }
    }

    private func run(_ session: SavedSession) async {
        let started = Date()
        do {
            jobs[session.id] = Job(phase: .loadingModel, progress: 0)
            let whisper: WhisperKit
            if let loaded = self.whisper {
                whisper = loaded
            } else {
                whisper = try await loadModel().value
            }

            var lines: [Transcript.Line]
            var therapistIndex: Int?
            if session.record.mode.isSingleSource {
                (lines, therapistIndex) = try await transcribeSingleSource(session, with: whisper)
            } else {
                lines = try await transcribeChannels(session, with: whisper)
            }

            let transcript = Transcript(
                model: Self.modelVariant,
                createdAt: Date(),
                processingSeconds: Date().timeIntervalSince(started),
                lines: Self.merge(lines),
                therapistSpeakerIndex: therapistIndex
            )
            try store.saveTranscript(transcript, in: session.folder)
            transcripts[session.id] = transcript
            jobs[session.id] = nil
        } catch {
            jobs[session.id] = Job(phase: .failed(error.localizedDescription), progress: 0)
        }
    }

    // MARK: - Online seans: iki kanal

    private func transcribeChannels(_ session: SavedSession, with whisper: WhisperKit) async throws -> [Transcript.Line] {
        let channels: [(Transcript.Speaker, URL, Double)] = [
            (.therapist, session.microphoneURL, 0),
            (.client, session.clientURL, session.record.clientChannelOffset ?? 0),
        ]
        var lines: [Transcript.Line] = []
        for (index, (speaker, url, offset)) in channels.enumerated() {
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            jobs[session.id] = Job(phase: .transcribing(speaker), progress: Double(index) / 2)
            let input = try AudioConversion.whisperInput(from: url)
            defer { try? FileManager.default.removeItem(at: input) }
            let results = try await transcribe(input, with: whisper, wordTimestamps: false) { [weak self] fraction in
                self?.jobs[session.id] = Job(phase: .transcribing(speaker), progress: (Double(index) + fraction) / 2)
            }
            lines += results.flatMap(\.segments).map {
                Transcript.Line(speaker: speaker, start: Double($0.start) + offset, end: Double($0.end) + offset,
                                text: Self.clean($0.text))
            }
        }
        return lines
    }

    // MARK: - Tek kaynak: metne çevir + konuşmacıları ayır

    private func transcribeSingleSource(
        _ session: SavedSession,
        with whisper: WhisperKit
    ) async throws -> ([Transcript.Line], Int?) {
        jobs[session.id] = Job(phase: .transcribing(.room), progress: 0)
        let input = try AudioConversion.whisperInput(from: session.primaryAudioURL)
        defer { try? FileManager.default.removeItem(at: input) }
        let results = try await transcribe(input, with: whisper, wordTimestamps: true) { [weak self] fraction in
            self?.jobs[session.id] = Job(phase: .transcribing(.room), progress: fraction * 0.8)
        }
        let plainLines = results.flatMap(\.segments).map {
            Transcript.Line(speaker: .room, start: Double($0.start), end: Double($0.end), text: Self.clean($0.text))
        }
        // Tek kişi beklenen kayıtta ayırmaya gerek yok.
        if session.record.speakerCount == 1 { return (plainLines, nil) }

        jobs[session.id] = Job(phase: .separatingSpeakers, progress: 0.8)
        do {
            let speakerKit = try await loadSpeakerKit()
            let audio = try AudioProcessor.loadAudioAsFloatArray(fromPath: input.path)
            let options = PyannoteDiarizationOptions(numberOfSpeakers: session.record.speakerCount)
            let diarization = try await speakerKit.diarize(audioArray: audio, options: options) { [weak self] progress in
                let fraction = progress.fractionCompleted
                Task { @MainActor [weak self] in
                    self?.jobs[session.id] = Job(phase: .separatingSpeakers, progress: 0.8 + fraction * 0.2)
                }
            }
            // Whisper uzun bir parçanın içindeki kısa cümleleri bazen atlıyor. Konuşmacı ayrımının
            // "biri konuşuyor" dediği ama metinde karşılığı olmayan anları ayrıca çevir.
            var turnSource = diarization
            turnSource.updateSegments(minActiveOffset: 0)
            let missed = Self.missedTurns(in: turnSource.segments, covered: results)
            var allResults = results
            if !missed.isEmpty {
                jobs[session.id] = Job(phase: .separatingSpeakers, progress: 0.95)
                var recovered = await recoverTurns(missed, audio: audio, with: whisper)
                // Bağlamsız kısa parçalar uydurmaya daha yatkın; yalnızca emin olunanları al.
                for index in recovered.indices {
                    recovered[index].segments.removeAll {
                        $0.avgLogprob < -0.5 || Self.isLikelyHallucination(text: Self.clean($0.text), segment: $0)
                    }
                }
                #if DEBUG
                recoveredSegments = recovered.flatMap(\.segments).map {
                    String(format: "%.1f-%.1f lp=%.2f %@", $0.start, $0.end, $0.avgLogprob, Self.clean($0.text))
                }
                #endif
                allResults += recovered
            }

            let lines = Self.speakerLines(from: diarization.addSpeakerInfo(to: allResults, strategy: .subsegment))
            guard !lines.isEmpty else { return (plainLines, nil) }
            return (lines, Self.guessTherapist(in: lines))
        } catch {
            // Ayrım olmazsa da metin kaybolmasın.
            return (plainLines, nil)
        }
    }

    /// Kelimeleri konuşmacıya göre art arda gruplayıp satır yapar.
    private static func speakerLines(from groups: [[SpeakerSegment]]) -> [Transcript.Line] {
        var lines: [Transcript.Line] = []
        let words = groups.flatMap { $0 }.flatMap(\.speakerWords).sorted { $0.wordTiming.start < $1.wordTiming.start }
        for word in words {
            let text = clean(word.wordTiming.word)
            guard !text.isEmpty else { continue }
            let speaker = word.speaker.speakerId
            let start = Double(word.wordTiming.start)
            let end = Double(word.wordTiming.end)
            if var last = lines.last, last.speakerIndex == speaker, start - last.end < 2.0 {
                last.text += " " + text
                last.end = end
                lines[lines.count - 1] = last
            } else {
                lines.append(Transcript.Line(speaker: .room, start: start, end: end, text: text, speakerIndex: speaker))
            }
        }
        // İlk konuşan "Kişi A" olsun.
        var order: [Int: Int] = [:]
        for index in lines.compactMap(\.speakerIndex) where order[index] == nil {
            order[index] = order.count
        }
        return lines.map { line in
            var line = line
            line.speakerIndex = line.speakerIndex.flatMap { order[$0] }
            return line
        }
    }

    /// Atlanan her konuşma sırasının sesini (1 sn payla) kesip ayrı ayrı çevirir; zamanları
    /// kaydın başına göre düzeltir. Kısa parçalar tek pencerede çevrildiği için hızlıdır.
    private func recoverTurns(
        _ turns: [(start: Float, end: Float)],
        audio: [Float],
        with whisper: WhisperKit
    ) async -> [TranscriptionResult] {
        let sampleRate: Float = 16_000
        let options = DecodingOptions(
            task: .transcribe, language: "tr", temperature: 0, usePrefillPrompt: true,
            skipSpecialTokens: true, wordTimestamps: true, firstTokenLogProbThreshold: nil
        )
        var recovered: [TranscriptionResult] = []
        for turn in turns {
            let start = max(0, turn.start - 1)
            let end = min(Float(audio.count) / sampleRate, turn.end + 1)
            let from = Int(start * sampleRate)
            let to = Int(end * sampleRate)
            guard to - from > Int(sampleRate / 2) else { continue }
            guard let results = try? await whisper.transcribe(audioArray: Array(audio[from..<to]), decodeOptions: options)
            else { continue }
            for r in results.indices {
                results[r].segments = results[r].segments.compactMap { segment in
                    var segment = segment
                    segment.start += start
                    segment.end += start
                    segment.words = segment.words?.map { word in
                        var word = word
                        word.start += start
                        word.end += start
                        return word
                    }
                    // Yalnızca atlanan sıraya düşen kısmı al; paydaki komşu cümleler zaten metinde var.
                    let middle = (segment.start + segment.end) / 2
                    return middle >= turn.start - 0.3 && middle <= turn.end + 0.3 ? segment : nil
                }
            }
            recovered += results
        }
        return recovered
    }

    /// Konuşmacı ayrımına göre birinin konuştuğu ama metinde hiç kelimesi olmayan anlar.
    private static func missedTurns(
        in segments: [SpeakerSegment],
        covered results: [TranscriptionResult]
    ) -> [(start: Float, end: Float)] {
        // Aynı kişinin art arda gelen parçalarını tek konuşma sırası say.
        var turns: [(start: Float, end: Float, speaker: Int?)] = []
        for segment in segments.sorted(by: { $0.startTime < $1.startTime }) {
            let speaker = segment.speaker.speakerId
            if let last = turns.last, last.speaker == speaker, segment.startTime - last.end < 0.6 {
                turns[turns.count - 1].end = max(last.end, segment.endTime)
            } else {
                turns.append((segment.startTime, segment.endTime, speaker))
            }
        }
        let words = results.flatMap(\.segments).flatMap { $0.words ?? [] }
        return turns
            .filter { $0.end - $0.start >= 0.6 }
            .filter { turn in
                // Konuşma sırasının ne kadarını metindeki kelimeler kaplıyor? %25'ten azsa atlanmış say.
                let covered = words.reduce(Float(0)) { sum, word in
                    sum + max(0, min(word.end, turn.end) - max(word.start, turn.start))
                }
                return covered / (turn.end - turn.start) < 0.25
            }
            .map { ($0.start, $0.end) }
    }

    /// Psikolog genellikle daha çok soru soran kişidir. Eşitlikte daha az konuşan seçilir.
    static func guessTherapist(in lines: [Transcript.Line]) -> Int? {
        var questions: [Int: Int] = [:]
        var words: [Int: Int] = [:]
        for line in lines {
            guard let index = line.speakerIndex else { continue }
            questions[index, default: 0] += line.text.filter { $0 == "?" }.count
            words[index, default: 0] += line.text.split(separator: " ").count
        }
        return questions.keys.max { lhs, rhs in
            if questions[lhs] != questions[rhs] { return questions[lhs]! < questions[rhs]! }
            return words[lhs, default: 0] > words[rhs, default: 0]
        }
    }

    // MARK: - Whisper

    private func transcribe(
        _ url: URL,
        with whisper: WhisperKit,
        wordTimestamps: Bool,
        clips: [Float] = [],
        progress: @escaping @MainActor (Double) -> Void
    ) async throws -> [TranscriptionResult] {
        let options = DecodingOptions(
            task: .transcribe,
            language: "tr",
            temperature: 0,
            usePrefillPrompt: true,
            skipSpecialTokens: true,
            wordTimestamps: wordTimestamps,
            clipTimestamps: clips,
            // WhisperKit CLI ile aynı ayar: ilk kelime güven eşiği kapalı.
            firstTokenLogProbThreshold: nil,
            // Kayıt sürüyorsa tek iş parçacığı; seans bitince başlayan çeviriler yine 4 ile çalışır.
            concurrentWorkerCount: keepLoaded ? 1 : 4,
            // Sessiz bölümleri atlar: hem hızlandırır hem uydurma metni azaltır.
            // Belirli parçalar istendiyse yalnızca onlar çevrilir.
            chunkingStrategy: clips.isEmpty ? .vad : ChunkingStrategy.none
        )

        let watcher = Task { @MainActor in
            while !Task.isCancelled {
                progress(min(whisper.progress.fractionCompleted, 0.99))
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
        defer { watcher.cancel() }

        let results = try await whisper.transcribe(audioPath: url.path, decodeOptions: options)
        for index in results.indices {
            results[index].segments.removeAll { segment in
                let text = Self.clean(segment.text)
                let drop = text.isEmpty || Self.isLikelyHallucination(text: text, segment: segment)
                #if DEBUG
                droppedSegments.append(String(
                    format: "%@ %.1f-%.1f nsp=%.2f lp=%.2f %@",
                    drop ? "ATILDI" : "kaldı", segment.start, segment.end, segment.noSpeechProb, segment.avgLogprob, text
                ))
                #endif
                return drop
            }
        }
        return results
    }

    // MARK: - Metin temizliği

    private static func clean(_ text: String) -> String {
        text.replacingOccurrences(of: #"<\|[^|]*\|>"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whisper sessiz ya da gürültülü bölümlerde eğitim verisindeki altyazı kalıplarını
    /// uydurabiliyor. Türkçede en sık görülenler bunlar.
    private static let knownHallucinations: Set<String> = [
        "altyazı m k",
        "altyazı",
        "izlediğiniz için teşekkürler",
        "izlediğiniz için teşekkür ederim",
        "abone olmayı unutmayın",
        "videoyu beğenmeyi ve abone olmayı unutmayın",
    ]

    private static func isLikelyHallucination(text: String, segment: TranscriptionSegment) -> Bool {
        let words = tokens(text)
        if knownHallucinations.contains(words.joined(separator: " ")) { return true }
        // "Altyazı M.K." kalıbının parçalı hâlleri; seans konuşmasında bu kelime geçmez.
        if words.contains("altyazı") { return true }
        // Model büyük olasılıkla konuşma yok diyor ve kendinden de emin değil.
        return segment.noSpeechProb > 0.6 && segment.avgLogprob < -1.0
    }

    /// Zamana göre sıralar; aynı kişinin art arda gelen kısa parçalarını tek paragrafta birleştirir.
    static func merge(_ lines: [Transcript.Line]) -> [Transcript.Line] {
        let sorted = removeEcho(lines).sorted { $0.start < $1.start }
        var merged: [Transcript.Line] = []
        for line in sorted {
            if var last = merged.last, last.speaker == line.speaker, last.speakerIndex == line.speakerIndex,
               line.start - last.end < 2.0 {
                last.text += " " + line.text
                last.end = max(last.end, line.end)
                merged[merged.count - 1] = last
            } else {
                merged.append(line)
            }
        }
        return merged
    }

    /// Kulaklık takılmadığında danışanın hoparlörden gelen sesi mikrofona da girer ve
    /// aynı cümle "Siz" olarak da yazılır. Terapist kanalındaki bir parça, aynı anda
    /// danışan kanalında söylenen kelimelerden oluşuyorsa yankı sayılıp atılır.
    /// Psikoloğun danışanı tekrar etmesi (yansıtma) danışandan *sonra* geldiği için etkilenmez.
    static func removeEcho(_ lines: [Transcript.Line]) -> [Transcript.Line] {
        let clientLines = lines.filter { $0.speaker == .client }
        guard !clientLines.isEmpty else { return lines }

        return lines.filter { line in
            guard line.speaker == .therapist else { return true }
            let words = tokens(line.text)
            guard words.count >= 2 else { return true }
            // Aynı zaman aralığında (±1,5 sn) danışan kanalında söylenenler.
            let overlapping = clientLines.filter { $0.start < line.end + 1.5 && $0.end > line.start - 1.5 }
            guard !overlapping.isEmpty else { return true }
            var clientWords = Dictionary(overlapping.flatMap { tokens($0.text) }.map { ($0, 1) }, uniquingKeysWith: +)
            var shared = 0
            for word in words where (clientWords[word] ?? 0) > 0 {
                clientWords[word]! -= 1
                shared += 1
            }
            return Double(shared) / Double(words.count) < 0.7
        }
    }

    private static func tokens(_ text: String) -> [String] {
        text.lowercased(with: Locale(identifier: "tr_TR"))
            .replacingOccurrences(of: #"[^\p{L}\p{N}\s]"#, with: " ", options: .regularExpression)
            .split(separator: " ")
            .map(String.init)
    }

    // MARK: - Önizleme

    #if DEBUG
    /// Test raporu için: her parçanın filtrede kalıp kalmadığı.
    var droppedSegments: [String] = []
    /// Test raporu için: atlanan konuşma sıralarından geri kazanılanlar.
    var recoveredSegments: [String] = []

    func loadPreview(transcript: Transcript, for id: UUID) {
        transcripts[id] = transcript
        modelState = .onDisk
    }

    func loadPreviewJob(_ job: Job, for id: UUID) {
        jobs[id] = job
    }
    #endif
}
