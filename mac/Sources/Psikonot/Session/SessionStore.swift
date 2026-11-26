import Foundation

enum SessionMode: String, Codable, CaseIterable, Identifiable {
    case online
    case inPerson

    var id: String { rawValue }

    var title: String {
        switch self {
        case .online: return "Online"
        case .inPerson: return "Yüz yüze"
        }
    }

    var systemImage: String {
        switch self {
        case .online: return "video"
        case .inPerson: return "person.2"
        }
    }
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
    /// Psikoloğun seans sırasında ya da sonrasında yazdığı notlar.
    var therapistNotes: String?

    var duration: TimeInterval? {
        endedAt.map { $0.timeIntervalSince(startedAt) }
    }

    var isComplete: Bool { endedAt != nil }

    var title: String {
        if let clientCode, !clientCode.isEmpty { return clientCode }
        return "\(mode.title) seans"
    }
}

struct SavedSession: Identifiable {
    let record: SessionRecord
    let folder: URL

    var id: UUID { record.id }

    var microphoneURL: URL { folder.appending(path: SessionStore.microphoneFile) }
    var clientURL: URL { folder.appending(path: SessionStore.clientFile) }
}

/// Kayıtları `~/Library/Application Support/Psikonot/Seanslar` altında tutar.
/// Klasör Time Machine yedeklerinin dışında bırakılır: seans sesi yedek
/// diskine kopyalanıp orada unutulmamalı.
struct SessionStore {
    static let microphoneFile = "terapist-mikrofon.m4a"
    static let clientFile = "danisan-bilgisayar-sesi.m4a"
    private static let metadataFile = "seans.json"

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
        let folder = root.appending(
            path: Self.folderFormatter.string(from: record.startedAt),
            directoryHint: .isDirectory
        )
        try FileManager.default.createDirectory(
            at: folder,
            withIntermediateDirectories: true,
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
