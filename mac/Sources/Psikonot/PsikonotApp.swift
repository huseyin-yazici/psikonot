import AppKit
import SwiftUI

@main
struct PsikonotApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuView()
                .environmentObject(appDelegate.session)
        } label: {
            MenuBarIcon(session: appDelegate.session)
        }
        .menuBarExtraStyle(.window)

        // Ana pencere: seans başlatma, canlı seans ve seans geçmişi. Uygulama açılınca
        // ya da Finder/Launchpad'den tekrar açılınca gösterilir. (Çentikli MacBook'larda
        // menü çubuğu doluysa simge çentiğin arkasında kalabiliyor.)
        Window("Psikonot", id: MainWindow.id) {
            MainView()
                .environmentObject(appDelegate.session)
        }
        .defaultSize(width: 1000, height: 700)
        .windowToolbarStyle(.unified)
    }
}

enum MainWindow {
    static let id = "main"
    static let showRequest = Notification.Name("PsikonotShowMainWindow")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor let session = SessionController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        MainActor.assumeIsolated {
            DebugSnapshot.runIfRequested()
            DebugSelfTest.runIfRequested(session: session)
        }
        #endif
    }

    /// Uygulama zaten çalışırken simgesine tekrar tıklanırsa pencereyi göster.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        NotificationCenter.default.post(name: MainWindow.showRequest, object: nil)
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Uygulama kapanırken kayıt sürüyorsa dosyaları düzgün kapat.
        MainActor.assumeIsolated { session.stop() }
    }
}

/// Menü çubuğu simgesi. Uygulama boyunca yaşadığı için pencere açma isteklerini de o dinler.
private struct MenuBarIcon: View {
    @ObservedObject var session: SessionController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(systemName: session.isRecording ? "record.circle.fill" : "waveform")
            .accessibilityLabel(session.isRecording ? "Psikonot: kayıt sürüyor" : "Psikonot")
            .task {
                guard ProcessInfo.processInfo.environment["PSIKONOT_SNAPSHOT"] == nil else { return }
                showMainWindow()
            }
            .onReceive(NotificationCenter.default.publisher(for: MainWindow.showRequest)) { _ in
                showMainWindow()
            }
    }

    private func showMainWindow() {
        openWindow(id: MainWindow.id)
        NSApp.activate(ignoringOtherApps: true)
    }
}
