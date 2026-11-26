import SwiftUI

/// Menü çubuğu paneli: seansı hızlıca başlatıp bitirmek için. Ayrıntılar ana pencerede.
struct MenuView: View {
    @EnvironmentObject private var session: SessionController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if let active = session.active {
                recording(active)
            } else {
                setup
            }

            if let message = session.errorMessage {
                ErrorBanner(message: message)
            }

            Divider()
            footer
        }
        .padding(16)
        .frame(width: 300)
        .background(Color.pkPaper)
        .tint(.pkAccent)
        .onAppear { session.refresh() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "waveform")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.pkAccentInk)
                .frame(width: 22, height: 22)
                .background(Color.pkAccent, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            Text("Psikonot")
                .font(.pkTitle(16))
                .foregroundStyle(Color.pkInk)
            Spacer()
            if session.isRecording {
                StatusPill(text: "Kayıtta", tone: .danger)
            } else {
                StatusPill(text: "Hazır", tone: .accent)
            }
        }
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Seans türü", selection: $session.mode) {
                ForEach(SessionMode.recordable) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Text(session.mode == .online
                 ? "Sizin sesiniz mikrofondan, danışanın sesi bilgisayardan ayrı kaydedilir."
                 : "Mac'in mikrofonu odadaki konuşmayı kaydeder.")
                .font(.caption)
                .foregroundStyle(Color.pkMuted)
                .fixedSize(horizontal: false, vertical: true)

            Toggle(isOn: $session.consentConfirmed) {
                Text("Danışandan kayıt için açık rıza aldım.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(.checkbox)

            Button {
                Task { await session.start() }
            } label: {
                Label(session.isStarting ? "Başlatılıyor…" : "Seansı başlat", systemImage: "record.circle")
            }
            .buttonStyle(ProminentButtonStyle())
            .disabled(!session.consentConfirmed || session.isStarting)
            .keyboardShortcut(.defaultAction)
        }
    }

    private func recording(_ active: SessionController.ActiveSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(active.record.title)
                        .font(.body.weight(.semibold))
                    Text(active.record.mode.title)
                        .font(.caption)
                        .foregroundStyle(Color.pkMuted)
                }
                Spacer()
                ElapsedTime(since: active.record.startedAt)
                    .font(.system(size: 24, weight: .medium, design: .rounded))
            }

            CompactMeter(levels: session.levels, channel: .therapist)
            if active.record.mode == .online {
                CompactMeter(levels: session.levels, channel: .client)
            }

            Button {
                session.stop()
            } label: {
                Label("Seansı bitir", systemImage: "stop.fill")
            }
            .buttonStyle(ProminentButtonStyle(kind: .danger))
        }
    }

    private var footer: some View {
        HStack {
            Button {
                openWindow(id: MainWindow.id)
                NSApp.activate(ignoringOtherApps: true)
            } label: {
                Label("Psikonot'u aç", systemImage: "macwindow")
            }
            .buttonStyle(.textLink)
            Spacer()
            Button("Çık") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
                .disabled(session.isRecording)
                .help(session.isRecording ? "Çıkmadan önce seansı bitirin." : "Psikonot'tan çık")
        }
        .font(.callout)
    }
}

private struct CompactMeter: View {
    @ObservedObject var levels: LiveLevels
    let channel: AudioChannel

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: channel.systemImage)
                .font(.caption)
                .foregroundStyle(channel.color)
                .frame(width: 16)
            Text(channel.title)
                .font(.caption)
                .frame(width: 52, alignment: .leading)
            LevelHistoryView(
                values: Array((channel == .therapist ? levels.therapist : levels.client).suffix(36)),
                color: channel.color
            )
            .frame(height: 20)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(channel.title) ses seviyesi")
    }
}
