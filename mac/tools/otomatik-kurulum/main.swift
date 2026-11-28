// Psikonot otomatik kurulum izleyicisi.
//
// mac/ klasöründeki kaynak kodu izler (Sources, Support, Package.swift, Package.resolved).
// Değişiklik durulduktan 10 saniye sonra `scripts/install.sh` çalıştırır: derler,
// /Applications'a kurar, uygulama açıksa arka planda yeniden açar. Kurulum sürerken yeni
// değişiklik gelirse bittiğinde bir kez daha kurar.
//
// launchd ajanı olarak çalışır; kurmak ve kaldırmak için: scripts/auto-install.sh
import CoreServices
import Foundation

guard CommandLine.arguments.count > 1 else {
    print("Kullanım: otomatik-kurulum <mac klasörü>")
    exit(64)
}

let macDirectory = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
let macPath = macDirectory.path
let queue = DispatchQueue(label: "com.psikonot.otomatik-kurulum")
var debounce: DispatchSourceTimer?
var isInstalling = false
var hasPendingChange = false

func log(_ message: String) {
    let time = Date().formatted(date: .omitted, time: .standard)
    print("[\(time)] \(message)")
    fflush(stdout)
}

/// Yalnızca uygulamanın kaynağındaki değişiklikler kurulumu tetikler; derleme çıktıları değil.
func isSourceChange(_ path: String) -> Bool {
    guard path.hasPrefix(macPath + "/") else { return false }
    let relative = String(path.dropFirst(macPath.count + 1))
    if relative.hasSuffix(".DS_Store") { return false }
    return relative.hasPrefix("Sources/") || relative.hasPrefix("Support/")
        || relative == "Package.swift" || relative == "Package.resolved"
}

func scheduleInstall() {
    debounce?.cancel()
    let timer = DispatchSource.makeTimerSource(queue: queue)
    timer.schedule(deadline: .now() + 10)
    timer.setEventHandler { runInstall() }
    timer.resume()
    debounce = timer
}

func runInstall() {
    if isInstalling {
        hasPendingChange = true
        return
    }
    isInstalling = true
    log("Kod değişti, yeni sürüm kuruluyor…")
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/bash")
    process.arguments = [macDirectory.appending(path: "scripts/install.sh").path]
    process.currentDirectoryURL = macDirectory
    process.terminationHandler = { finished in
        queue.async {
            log(finished.terminationStatus == 0
                ? "Kurulum tamam."
                : "Kurulum yapılmadı (çıkış kodu \(finished.terminationStatus)); kurulu sürüm değişmedi.")
            isInstalling = false
            if hasPendingChange {
                hasPendingChange = false
                scheduleInstall()
            }
        }
    }
    do {
        try process.run()
    } catch {
        log("install.sh başlatılamadı: \(error.localizedDescription)")
        isInstalling = false
    }
}

let callback: FSEventStreamCallback = { _, _, count, paths, _, _ in
    guard let list = unsafeBitCast(paths, to: NSArray.self) as? [String] else { return }
    if list.prefix(count).contains(where: isSourceChange) {
        scheduleInstall()
    }
}

var context = FSEventStreamContext()
guard let stream = FSEventStreamCreate(
    nil, callback, &context, [macPath] as CFArray,
    FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1.0,
    FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagFileEvents)
) else {
    log("Klasör izlenemiyor: \(macPath)")
    exit(1)
}
FSEventStreamSetDispatchQueue(stream, queue)
FSEventStreamStart(stream)
log("İzleniyor: \(macPath)")
dispatchMain()
