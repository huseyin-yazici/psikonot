#if DEBUG
import AppKit
import SwiftUI

/// Geliştirme aracı: pencereleri ekranda açmadan PNG olarak kaydeder.
///
///   PSIKONOT_SNAPSHOT=/tmp/ekran.png \
///   PSIKONOT_SNAPSHOT_VIEW=main \        # main | menu
///   PSIKONOT_SNAPSHOT_STATE=recording \  # new | recording | detail
///   PSIKONOT_SNAPSHOT_DARK=1 \           # koyu tema
///   PSIKONOT_SNAPSHOT_ACTIVATE=1 \       # uygulamayı öne al (cam düğmeler etkin görünsün)
///   PSIKONOT_SNAPSHOT_DELAY=0.1 \        # animasyonun ortası (varsayılan 1.2 sn)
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
            // PSIKONOT_SNAPSHOT_HEIGHT: uzun sayfaların altını görmek için daha uzun pencere.
            let height = environment["PSIKONOT_SNAPSHOT_HEIGHT"].flatMap(Double.init) ?? 700
            root = AnyView(MainView().environmentObject(session).frame(width: 1000, height: height))
        case "import":
            root = AnyView(ImportSheet(pending: .init(url: URL(fileURLWithPath: environment["PSIKONOT_SNAPSHOT_IMPORT_FILE"] ?? "/tmp/seans-kaydi.m4a")))
                .environmentObject(session))
        default:
            root = AnyView(MenuView().environmentObject(session))
        }
        // Pencere ekranda öne gelmediği için düğmeler "pasif pencere" grisiyle çizilirdi;
        // ekran görüntüsü kullanıcının gördüğü gibi etkin pencere renklerini göstersin.
        let hosting = NSHostingView(rootView: root
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.controlActiveState, .key))
        hosting.frame.size = hosting.fittingSize

        let window = SnapshotWindow(
            contentRect: hosting.frame,
            styleMask: isMain ? [.titled, .fullSizeContentView] : [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: environment["PSIKONOT_SNAPSHOT_DARK"] == "1" ? .darkAqua : .aqua)
        window.contentView = hosting
        window.setFrameOrigin(NSPoint(x: -10_000, y: -10_000))
        window.orderFrontRegardless()
        // macOS 26'daki cam düğmeler uygulama öne gelmediğinde soluk çizilir. Gerçek görünüm
        // için uygulama kısa süre öne alınabilir (odak bir saniyeliğine bu sürece geçer).
        if environment["PSIKONOT_SNAPSHOT_ACTIVATE"] == "1" {
            NSApp.setActivationPolicy(.accessory)
            NSApp.activate(ignoringOtherApps: true)
            window.makeKey()
        }

        // Önizleme verisini `refresh()` ezmesin diye görünüm çizildikten sonra yeniden yükle.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            session.loadPreviewState(environment["PSIKONOT_SNAPSHOT_STATE"] ?? "new")
        }
        // Animasyonun ortasını görmek için daha kısa bir bekleme verilebilir.
        let delay = environment["PSIKONOT_SNAPSHOT_DELAY"].flatMap(Double.init) ?? 1.2
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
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
/// Ekran dışındaki pencere etkin (key) sayılsın; macOS 26'daki cam düğmeler etkin
/// olmayan pencerede gri çizilir.
private final class SnapshotWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
#endif
