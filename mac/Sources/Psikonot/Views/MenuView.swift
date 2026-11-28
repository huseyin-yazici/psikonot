import SwiftUI

/// Menü çubuğu paneli: seansı hızlıca başlatıp bitirmek için. Ayrıntılar ana pencerede.
struct MenuView: View {
    @EnvironmentObject private var session: SessionController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Üst şerit kenar çubuğuyla aynı petrol yeşili; panel ana pencerenin bir parçası gibi.
            header
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .pkSidebarSurface()

            VStack(alignment: .leading, spacing: 14) {
            ZStack(alignment: .topLeading) {
                if let active = session.active {
                    recording(active)
                        .transition(.pkRise)
                } else {
                    setup
                        .transition(.pkRise)
                }
            }
            .pkAnimation(.pkSpring, value: session.isRecording)

            if let message = session.errorMessage {
                ErrorBanner(message: message)
                    .transition(.pkRise)
            }

            Divider()
            footer
            }
            .padding(14)
        }
        .frame(width: 300)
        .tint(.pkAccentFill)
        .onAppear { session.refresh() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "waveform")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            Text("Psikonot")
                .font(.pkWordmark)
                .foregroundStyle(Color.pkInk)
            Spacer()
            ZStack {
                if session.isRecording {
                    StatusPill(text: "Kayıtta", tone: .danger)
                        .transition(.pkPop)
                } else {
                    StatusPill(text: "Hazır", tone: .accent)
                        .transition(.pkPop)
                }
            }
            .pkAnimation(.pkSpring, value: session.isRecording)
        }
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 12) {
            MenuCalendarRow(calendar: session.calendar)

            Picker("Seans türü", selection: $session.mode) {
                ForEach(SessionMode.recordable) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if session.preparedEvent == nil {
                HStack {
                    Label("Süre", systemImage: "clock")
                        .font(.callout)
                        .foregroundStyle(Color.pkMuted)
                    Spacer()
                    durationPicker(minutes: $session.plannedMinutes)
                }
            }

            Text(session.mode == .online
                 ? "Sizin sesiniz mikrofondan, danışanın sesi bilgisayardan ayrı kaydedilir."
                 : "Mac'in mikrofonu odadaki konuşmayı kaydeder.")
                .font(.pkMeta)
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
                Label(session.isStarting ? "Başlatılıyor…" : "Kaydı başlat", systemImage: "record.circle")
                    .frame(maxWidth: .infinity)
            }
            .pkProminentButtonStyle()
            .controlSize(.large)
            .disabled(!session.consentConfirmed || session.isStarting)
            .keyboardShortcut(.defaultAction)
        }
    }

    private func recording(_ active: SessionController.ActiveSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Monogram(title: active.record.title, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(active.record.title)
                        .font(.system(size: 15, weight: .semibold))
                    Text(active.record.mode.title)
                        .font(.caption)
                        .foregroundStyle(Color.pkMuted)
                }
                Spacer()
                ElapsedTime(since: active.record.startedAt)
                    .font(.system(size: 22, weight: .semibold))
            }

            if let warning = session.liveWarning {
                Label(warning.title, systemImage: "clock.badge.exclamationmark")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Color.pkWarning)
                    .transition(.pkRise)
            }

            CompactMeter(levels: session.levels, channel: .therapist)
            if active.record.mode == .online {
                CompactMeter(levels: session.levels, channel: .client)
            }

            Button {
                session.stop()
            } label: {
                Label("Seansı bitir", systemImage: "stop.fill")
                    .frame(maxWidth: .infinity)
            }
            .pkProminentButtonStyle()
            .controlSize(.large)
            .tint(.pkDangerFill)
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

/// Menü panelinde takvimden gelen seans: hazırlandıysa gösterir, yoksa kullanmayı önerir.
private struct MenuCalendarRow: View {
    @EnvironmentObject private var session: SessionController
    @ObservedObject var calendar: CalendarService

    var body: some View {
        Group {
            if let event = session.preparedEvent {
                HStack(spacing: 8) {
                    Image(systemName: "calendar")
                        .foregroundStyle(Color.pkAccent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(event.displayTitle)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Text("\(event.timeRange) · \(event.placeTitle)")
                            .font(.pkMeta)
                            .monospacedDigit()
                            .foregroundStyle(Color.pkMuted)
                    }
                    Spacer()
                    Button {
                        session.clearPreparedEvent()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Color.pkFaint)
                    }
                    .buttonStyle(.plain)
                    .help("Takvimsiz başla")
                }
                .padding(10)
                .background(Color.pkAccentSoft, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .transition(.pkRise)
            } else if calendar.isEnabled, let event = calendar.current {
                Button {
                    session.prepare(event)
                } label: {
                    Label("Takvimdeki seansı kullan: \(event.displayTitle) · \(Formatters.time(event.start))",
                          systemImage: "calendar")
                        .lineLimit(1)
                }
                .buttonStyle(.textLink)
                .font(.callout)
                .transition(.pkRise)
            }
        }
        .pkAnimation(.pkSpring, value: session.preparedEvent?.id)
        .onAppear { session.prepareCurrentEventIfIdle() }
    }
}
