#if DEBUG
import AppKit
import SwiftUI

/// Geliştirme aracı: pencereleri ekranda açmadan PNG olarak kaydeder.
///
///   PSIKONOT_SNAPSHOT=/tmp/ekran.png \
///   PSIKONOT_SNAPSHOT_VIEW=main \        # main | menu
///   PSIKONOT_SNAPSHOT_STATE=recording \  # new | recording | detail
///   PSIKONOT_SNAPSHOT_DARK=1 \           # koyu tema
///     "$(swift build --show-bin-path)/Psikonot"
///
/// Yalnızca debug derlemesinde vardır.
@MainActor
enum DebugSnapshot {
    static func runIfRequested() {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["PSIKONOT_SNAPSHOT"] else { return }

        let session = SessionController()
        session.loadPreviewState(environment["PSIKONOT_SNAPSHOT_STATE"] ?? "new")
        let isMain = environment["PSIKONOT_SNAPSHOT_VIEW"] == "main"

        let view = environment["PSIKONOT_SNAPSHOT_VIEW"] ?? "menu"
        let root: AnyView
        switch view {
        case "main":
            root = AnyView(MainView().environmentObject(session).frame(width: 1000, height: 700))
        case "import":
            root = AnyView(ImportSheet(pending: .init(url: URL(fileURLWithPath: "/tmp/seans-kaydi.m4a")))
                .environmentObject(session))
        default:
            root = AnyView(MenuView().environmentObject(session))
        }
        let hosting = NSHostingView(rootView: root.background(Color(nsColor: .windowBackgroundColor)))
        hosting.frame.size = hosting.fittingSize

        let window = NSWindow(
            contentRect: hosting.frame,
            styleMask: isMain ? [.titled, .fullSizeContentView] : [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: environment["PSIKONOT_SNAPSHOT_DARK"] == "1" ? .darkAqua : .aqua)
        window.contentView = hosting
        window.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
        window.orderFrontRegardless()

        // Önizleme verisini `refresh()` ezmesin diye görünüm çizildikten sonra yeniden yükle.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            session.loadPreviewState(environment["PSIKONOT_SNAPSHOT_STATE"] ?? "new")
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            hosting.layoutSubtreeIfNeeded()
            // Kenar çubuğu ve listeler katman tabanlı çizildiği için `cacheDisplay` onları
            // yakalayamıyor; pencerenin kendisini pencere sunucusundan alıyoruz.
            if let image = CGWindowListCreateImage(
                .null, .optionIncludingWindow, CGWindowID(window.windowNumber), [.boundsIgnoreFraming, .bestResolution]
            ) {
                let bitmap = NSBitmapImageRep(cgImage: image)
                try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
            }
            exit(0)
        }
    }
}
#endif
