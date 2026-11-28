import Foundation

enum SessionMode: String, Codable, CaseIterable, Identifiable {
    case online
    case inPerson
    /// Psikoloğun başka bir yerde kaydedip içe aktardığı ses dosyası.
    case imported

    var id: String { rawValue }

    /// Kayıt başlatırken seçilebilen türler.
    static let recordable: [SessionMode] = [.online, .inPerson]

    var title: String {
        switch self {
        case .online: return "Online"
        case .inPerson: return "Yüz yüze"
        case .imported: return "İçe aktarılan"
        }
    }

    var systemImage: String {
        switch self {
        case .online: return "video"
        case .inPerson: return "person.2"
        case .imported: return "doc.badge.arrow.up"
        }
    }

    /// Tek ses kaynağı var; konuşmacılar sesten ayrılır.
    var isSingleSource: Bool { self != .online }
}

/// Bir seansın kayıt bilgisi. Seans klasöründe `seans.json` olarak durur.
/// Danışanın adı tutulmaz; psikolog isterse yalnızca bir kısaltma (kod) girer.
struct SessionRecord: Codable, Identifiable {
    let id: UUID
    let startedAt: Date
    var endedAt: Date?
    let mode: SessionMode
    /// Online seansta danışan sesinin alındığı kaynak ("Tüm bilgisayar sesi", "Zoom"...).
    let clientAudioSource: String?
    /// Psikolog, kayıttan önce danışanın açık rızasını aldığını işaretledi.
    let consentConfirmed: Bool
    /// İsim yerine kullanılan danışan kodu, ör. "AY-03".
    var clientCode: String?
    /// Bağlı olduğu danışan (`danisanlar.json`). Kod yine burada da tutulur; isim etiketi tutulmaz.
    var clientID: UUID?
    /// Psikoloğun seans sırasında ya da sonrasında yazdığı notlar.
    var therapistNotes: String?
    /// Danışan kanalının ilk sesinin, mikrofon kanalının ilk sesinden kaç saniye sonra
    /// geldiği. Metin dökümünde iki kanalı aynı zaman çizelgesine oturtmak için.
    var clientChannelOffset: Double?
    /// Tek kaynaklı kayıtta kaç kişinin konuştuğu (konuşmacı ayrımı için). Boşsa otomatik.
    var speakerCount: Int?
    /// İçe aktarılan kayıtta, seans klasörüne kopyalanan dosyanın adı.
    var importedFileName: String?
    /// Kayıt başlarken planlanan bitiş (takvimden ya da seçilen süreden).
    var plannedEnd: Date?
    /// Kayıt 3 saatlik sınırda kendiliğinden durduruldu.
    var stoppedAtLimit: Bool?

    var duration: TimeInterval? {
        endedAt.map { $0.timeIntervalSince(startedAt) }
    }

    var isComplete: Bool { endedAt != nil }

    var title: String {
        if let clientCode, !clientCode.isEmpty { return clientCode }
        return mode == .imported ? "İçe aktarılan kayıt" : "\(mode.title) seans"
    }
}

/// Seansın metin dökümü. Seans klasöründe `metin.json` olarak durur.
struct Transcript: Codable {
    enum Speaker: String, Codable {
        case therapist
        /// Online seansta danışan kanalı.
        case client
        /// Tek kaynaklı kayıt (yüz yüze ya da içe aktarılan). Konuşmacı ayrımı yapıldıysa
        /// kişi `Line.speakerIndex` ile belirtilir.
        case room

        var title: String {
            switch self {
            case .therapist: return "Siz"
            case .client: return "Danışan"
            case .room: return "Konuşma"
            }
        }
    }

    struct Line: Codable, Identifiable {
        var id = UUID()
        var speaker: Speaker
        /// Seans başlangıcından itibaren saniye.
        var start: Double
        var end: Double
        var text: String
        /// Konuşmacı ayrımında bulunan kişi (0, 1, 2...). Yalnızca tek kaynaklı kayıtlarda.
        var speakerIndex: Int?
    }

    /// Satırın kime ait olduğu; renk ve başlık buna göre seçilir.
    enum Role { case therapist, client, other }

    var model: String
    var createdAt: Date
    /// Çevirinin kaç saniye sürdüğü (ölçüm için).
    var processingSeconds: Double
    var lines: [Line]
    /// Konuşmacı ayrımında psikoloğun hangi kişi olduğu. Tahmin edilir, psikolog değiştirebilir.
    var therapistSpeakerIndex: Int?

    /// Konuşmacı ayrımında bulunan kişiler, ilk konuştuğu sıraya göre.
    var speakerIndices: [Int] {
        var seen: [Int] = []
        for index in lines.compactMap(\.speakerIndex) where !seen.contains(index) { seen.append(index) }
        return seen
    }

    func role(of line: Line) -> Role {
        switch line.speaker {
        case .therapist: return .therapist
        case .client: return .client
        case .room:
            guard let index = line.speakerIndex else { return .other }
            if index == therapistSpeakerIndex { return .therapist }
            let others = speakerIndices.filter { $0 != therapistSpeakerIndex }
            return others.count == 1 ? .client : .other
        }
    }

    func title(of line: Line) -> String {
        switch role(of: line) {
        case .therapist: return "Siz"
        case .client: return "Danışan"
        case .other: return line.speakerIndex.map(Self.personName) ?? line.speaker.title
        }
    }

    /// "Kişi A", "Kişi B"...
    static func personName(_ index: Int) -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        return "Kişi \(index < letters.count ? String(letters[index]) : String(index + 1))"
    }

    var plainText: String {
        lines.map { "[\(Formatters.clock($0.start))] \(title(of: $0)): \($0.text)" }.joined(separator: "\n")
    }
}

struct SavedSession: Identifiable {
    let record: SessionRecord
    let folder: URL

    var id: UUID { record.id }

    var microphoneURL: URL { folder.appending(path: SessionStore.microphoneFile) }
    var clientURL: URL { folder.appending(path: SessionStore.clientFile) }
    /// Tek kaynaklı kayıtta çevrilecek dosya: içe aktarılan dosya ya da mikrofon kaydı.
    var primaryAudioURL: URL {
        record.importedFileName.map { folder.appending(path: $0) } ?? microphoneURL
    }
}

/// Kayıtları `~/Library/Application Support/Psikonot/Seanslar` altında tutar.
/// Klasör Time Machine yedeklerinin dışında bırakılır: seans sesi yedek
/// diskine kopyalanıp orada unutulmamalı.
struct SessionStore {
    static let microphoneFile = "terapist-mikrofon.m4a"
    static let clientFile = "danisan-bilgisayar-sesi.m4a"
    private static let metadataFile = "seans.json"
    private static let transcriptFile = "metin.json"

    let root: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appending(path: "Psikonot/Seanslar", directoryHint: .isDirectory)

    private static let folderFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return formatter
    }()

    func createFolder(for record: SessionRecord) throws -> URL {
        try prepareRoot()
        // Aynı saniyeye denk gelen iki seans (ör. içe aktarma) birbirinin üstüne yazılmasın.
        let base = Self.folderFormatter.string(from: record.startedAt)
        var folder = root.appending(path: base, directoryHint: .isDirectory)
        var suffix = 2
        while FileManager.default.fileExists(atPath: folder.path) {
            folder = root.appending(path: "\(base)-\(suffix)", directoryHint: .isDirectory)
            suffix += 1
        }
        try FileManager.default.createDirectory(
            at: folder,
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700]
        )
        return folder
    }

    func save(_ record: SessionRecord, in folder: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(record).write(to: folder.appending(path: Self.metadataFile), options: .atomic)
    }

    func saveTranscript(_ transcript: Transcript, in folder: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(transcript).write(to: folder.appending(path: Self.transcriptFile), options: .atomic)
    }

    func loadTranscript(in folder: URL) -> Transcript? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: folder.appending(path: Self.transcriptFile)) else { return nil }
        return try? decoder.decode(Transcript.self, from: data)
    }

    /// Tüm seanslar, en yenisi başta.
    func all() -> [SavedSession] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let folders = (try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        )) ?? []

        return folders
            .compactMap { folder -> SavedSession? in
                guard let data = try? Data(contentsOf: folder.appending(path: Self.metadataFile)),
                      let record = try? decoder.decode(SessionRecord.self, from: data) else { return nil }
                return SavedSession(record: record, folder: folder)
            }
            .sorted { $0.record.startedAt > $1.record.startedAt }
    }

    /// Kalıcı silme yerine Çöp Kutusu: yanlışlıkla silinen bir seans geri alınabilsin.
    func moveToTrash(_ session: SavedSession) throws {
        try FileManager.default.trashItem(at: session.folder, resultingItemURL: nil)
    }

    func prepareRoot() throws {
        try FileManager.default.createDirectory(
            at: root,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var root = root
        try root.setResourceValues(values)
    }
}
