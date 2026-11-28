import AppKit
import SwiftUI
import UserNotifications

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

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    @MainActor let session = SessionController()
    @MainActor private var busyMarker: BusyMarker?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            busyMarker = BusyMarker(session: session)
            if RecordingNotifier.isAvailable { UNUserNotificationCenter.current().delegate = self }
        }
        #if DEBUG
        MainActor.assumeIsolated {
            DebugSnapshot.runIfRequested()
            DebugSelfTest.runIfRequested(session: session)
        }
        #endif
    }

    /// Kayıt uyarıları Psikonot öndeyken de görünsün.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    /// Bildirime tıklanınca ana pencere açılır; "Seansı bitir" orada.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        await MainActor.run {
            NotificationCenter.default.post(name: MainWindow.showRequest, object: nil)
        }
    }

    /// Uygulama zaten çalışırken simgesine tekrar tıklanırsa pencereyi göster.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        NotificationCenter.default.post(name: MainWindow.showRequest, object: nil)
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Uygulama kapanırken kayıt sürüyorsa dosyaları düzgün kapat.
        MainActor.assumeIsolated {
            session.stop()
            BusyMarker.clear()
        }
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
                let environment = ProcessInfo.processInfo.environment
                guard environment["PSIKONOT_SNAPSHOT"] == nil else { return }
                // Otomatik güncellemeden sonra arka planda açıldıysa pencereyi öne getirme;
                // psikolog o an başka bir işle uğraşıyor olabilir.
                guard environment["PSIKONOT_ARKA_PLAN"] == nil else { return }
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
