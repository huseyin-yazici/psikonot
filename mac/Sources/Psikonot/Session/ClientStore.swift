import Foundation

/// Bir danışan. Asıl kimlik koddur ("AY-03"); seans dosyalarında, bildirimlerde ve canlı
/// kayıt ekranında yalnızca kod görünür.
///
/// İsim etiketi isteğe bağlıdır ve yalnızca bu Mac'te, ana penceredeki danışan listesinde,
/// danışan sayfasında ve seans sayfasında görünür. Seans klasörlerine, bildirimlere, menü
/// çubuğu paneline ve kayıt sırasındaki ekrana (ekran paylaşımı riski) hiç yazılmaz.
struct Client: Codable, Identifiable, Hashable {
    let id: UUID
    var code: String
    var label: String?
    let createdAt: Date
    /// Son seansta kullanılan ayarlar; yeni seansta kendiliğinden seçilir.
    var defaultMode: SessionMode?
    var defaultMinutes: Int?
    var defaultSpeakerCount: Int?
    /// Danışandan yazılı rıza formunun alındığı tarih. Seans başına rıza onayı ayrıca sorulur.
    var consentFormDate: Date?
    /// Danışan hakkında genel notlar (seans notlarından ayrı).
    var notes: String?

    init(code: String, label: String? = nil) {
        id = UUID()
        self.code = code
        self.label = label
        createdAt = Date()
    }

    /// "AY-03", "ay 03" ve "AY03" aynı danışandır.
    static func normalized(_ code: String) -> String {
        code.uppercased(with: Formatters.locale).filter { $0.isLetter || $0.isNumber }
    }

    var normalizedCode: String { Self.normalized(code) }

    var trimmedLabel: String? {
        guard let label = label?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty else { return nil }
        return label
    }
}

/// Danışan listesi: `~/Library/Application Support/Psikonot/danisanlar.json`.
/// Dosya yalnızca kullanıcı tarafından okunur (600) ve yedeklerin dışında tutulur;
/// isim etiketleri yedek diskine kopyalanmasın.
struct ClientStore {
    let url: URL = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appending(path: "Psikonot/danisanlar.json")

    func load() -> [Client] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? decoder.decode([Client].self, from: data)) ?? []
    }

    func save(_ clients: [Client]) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(clients).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var url = url
        try? url.setResourceValues(values)
    }
}
