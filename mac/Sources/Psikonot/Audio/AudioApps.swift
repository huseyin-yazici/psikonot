import AppKit
import CoreAudio

/// Ses çalan ve tek başına kaydedilebilecek bir uygulama (Zoom, Teams, Chrome...).
struct AudioApp: Identifiable, Hashable {
    let bundleID: String
    let name: String
    /// Uygulamanın ses çıkaran tüm işlemleri (tarayıcılarda yardımcı işlemler dahil).
    let processObjects: [AudioObjectID]

    var id: String { bundleID }
}

enum AudioSource {
    /// Bu Mac'te çalan her ses (Psikonot hariç). Görüşme uygulaması seans ortasında
    /// yeni bir ses işlemi açsa bile kaçırmadığı için varsayılan seçenek bu.
    case allSystemAudio
    case app(AudioApp)

    var displayName: String {
        switch self {
        case .allSystemAudio: return "Tüm bilgisayar sesi"
        case let .app(app): return app.name
        }
    }
}

enum AudioAppCatalog {
    /// Listede üstte gösterilecek görüntülü görüşme uygulamaları ve tarayıcılar.
    private static let meetingApps: Set<String> = [
        "us.zoom.xos",
        "com.microsoft.teams2",
        "com.microsoft.teams",
        "com.google.Chrome",
        "com.apple.Safari",
        "company.thebrowser.Browser",
        "com.brave.Browser",
        "org.mozilla.firefox",
        "com.microsoft.edgemac",
        "com.apple.FaceTime",
        "net.whatsapp.WhatsApp",
        "com.hnc.Discord",
    ]

    /// Şu an Core Audio'ya kayıtlı işlemleri, onları başlatan uygulamaya göre gruplar.
    static func current() -> [AudioApp] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.bundleIdentifier != nil && $0.processIdentifier != ownPID
        }
        guard let objects = try? AudioObjectID.system.readObjectList(kAudioHardwarePropertyProcessObjectList) else {
            return []
        }

        var grouped: [String: [AudioObjectID]] = [:]
        for object in objects {
            guard let bundleID = try? object.readString(kAudioProcessPropertyBundleID), !bundleID.isEmpty else {
                continue
            }
            if let owner = owner(of: bundleID, among: running) {
                grouped[owner, default: []].append(object)
            }
        }

        return grouped
            .map { bundleID, objects in
                let name = running.first { $0.bundleIdentifier == bundleID }?.localizedName ?? bundleID
                return AudioApp(bundleID: bundleID, name: name, processObjects: objects)
            }
            .sorted { lhs, rhs in
                let lhsMeeting = meetingApps.contains(lhs.bundleID)
                let rhsMeeting = meetingApps.contains(rhs.bundleID)
                if lhsMeeting != rhsMeeting { return lhsMeeting }
                return lhs.name.localizedCompare(rhs.name) == .orderedAscending
            }
    }

    /// Ses işleminin hangi uygulamaya ait olduğunu bulur. Örneğin
    /// "com.google.Chrome.helper" → Chrome. Safari'nin sesi WebKit işlemlerinden gelir.
    private static func owner(of bundleID: String, among running: [NSRunningApplication]) -> String? {
        if bundleID.hasPrefix("com.apple.WebKit"),
           running.contains(where: { $0.bundleIdentifier == "com.apple.Safari" }) {
            return "com.apple.Safari"
        }
        return running
            .compactMap(\.bundleIdentifier)
            .filter { bundleID == $0 || bundleID.hasPrefix($0 + ".") }
            .max { $0.count < $1.count }
    }
}
