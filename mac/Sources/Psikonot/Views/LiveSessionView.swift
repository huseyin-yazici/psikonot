import SwiftUI

/// Kayıt sürerken: sayfanın tamamı not almak için. Kayıt bilgisi, Granola'daki gibi
/// altta yüzen küçük bir çubukta durur; dikkati sayfadan çekmez.
struct LiveSessionView: View {
    @EnvironmentObject private var session: SessionController
    let active: SessionController.ActiveSession

    var body: some View {
        DocumentPage(bottomInset: 80) {
            HStack(alignment: .center, spacing: 24) {
                DocumentHeader(
                    dateLine: "Kayıtta · \(Formatters.time(active.record.startedAt))'de başladı",
                    dateTint: .pkDanger,
                    monogram: active.record.title
                ) {
                    Text(active.record.title)
                        .font(.pkDocTitle)
                        .foregroundStyle(Color.pkInk)
                } properties: {
                    PropertyChip(text: active.record.mode.title, systemImage: active.record.mode.systemImage)
                    if let source = active.record.clientAudioSource {
                        PropertyChip(text: source, systemImage: "speaker.wave.2")
                    }
                    PropertyChip(text: "Rıza alındı", systemImage: "checkmark.shield")
                }
                Spacer(minLength: 0)
                LiveRing(active: active, levels: session.levels)
                    .padding(.bottom, 28)
            }
            .pkAppear()

            if let context = session.liveContext(for: active) {
                LiveClientCard(number: context.number, previous: context.previous)
                    .padding(.bottom, 20)
                    .pkAppear(delay: 0.03)
            }

            if let warning = session.liveWarning {
                LiveWarningCallout(warning: warning, dismiss: session.dismissLiveWarning)
                    .padding(.bottom, 20)
                    .transition(.pkRise)
            }

            if active.record.mode == .online {
                ClientSilenceHint(levels: session.levels, startedAt: active.record.startedAt)
                    .padding(.bottom, 20)
            }

            Rectangle()
                .fill(Color.pkLine)
                .frame(height: 1)
                .padding(.bottom, 20)

            DocumentEditor(
                text: $session.liveNotes,
                placeholder: "Not almaya başlayın…\n\nTekrar eden konular, ev ödevi, bir sonraki seans için hatırlatmalar. Notlar kendiliğinden kaydedilir.",
                minHeight: 320
            )
            .accessibilityLabel("Seans notları")
            .pkAppear(delay: 0.06)
        }
        .pkAnimation(.pkSpring, value: session.liveWarning)
        .overlay(alignment: .bottom) {
            RecordingBar(active: active) {
                session.stop()
            }
            .padding(.bottom, 20)
            // Kayıt çubuğu alttan kayarak gelir.
            .pkAppear(delay: 0.12, offset: 60)
        }
        .navigationTitle("")
    }
}

/// Sayfanın sağ üstündeki nefes alan halka: ortada süre, çevresinde iki kanalın sesi.
private struct LiveRing: View {
    let active: SessionController.ActiveSession
    @ObservedObject var levels: LiveLevels

    var body: some View {
        VStack(spacing: 8) {
            BreathingRing(
                therapist: levels.therapist,
                client: active.record.mode == .online ? levels.client : nil,
                size: 176
            ) {
                VStack(spacing: 2) {
                    ElapsedTime(since: active.record.startedAt)
                        .font(.system(size: 22, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.pkInk)
                        .accessibilityLabel("Geçen süre")
                    if let end = active.plannedEnd {
                        PlannedEndLabel(end: end)
                    }
                }
            }
            HStack(spacing: 14) {
                legend(.therapist)
                if active.record.mode == .online {
                    legend(.client)
                }
            }
        }
    }

    private func legend(_ channel: AudioChannel) -> some View {
        HStack(spacing: 5) {
            Circle().fill(channel.color).frame(width: 6, height: 6)
            Text(channel.title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.pkMuted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(channel.title) kanalı kaydediliyor")
    }
}

/// Altta yüzen kayıt çubuğu: süre, iki kanalın sesi, bitir düğmesi.
private struct RecordingBar: View {
    let active: SessionController.ActiveSession
    let stop: () -> Void

    var body: some View {
        // macOS 26+: iki ayrı cam parça (durum ve bitir düğmesi) tek yüzey gibi birleşir.
        PKGlassGroup(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    RecordingDot(size: 8)
                    Text("Kayıtta")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.pkDanger)
                    ElapsedTime(since: active.record.startedAt)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.pkInk)
                        .accessibilityLabel("Geçen süre")
                }
                .padding(.horizontal, 16)
                .frame(height: 38)
                .pkFloatingGlass(in: Capsule())

                Button(action: stop) {
                    Label("Seansı bitir", systemImage: "stop.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 4)
                }
                .pkProminentButtonStyle()
                .tint(.pkDangerFill)
                .controlSize(.large)
                .keyboardShortcut(".", modifiers: .command)
                .help("Seansı bitir (⌘.)")
            }
        }
    }
}

/// Unutulan kayda karşı hatırlatma: süre aşımı, uzun sessizlik, 3 saat sınırı.
/// Aynı uyarı macOS bildirimi olarak da gelir (psikolog büyük olasılıkla Zoom'dadır).
private struct LiveWarningCallout: View {
    let warning: RecordingGuard.Alert
    let dismiss: () -> Void

    var body: some View {
        Callout(tone: .warning, systemImage: "clock.badge.exclamationmark") {
            Text(warning.title)
                .fontWeight(.semibold)
            Text(warning.message)
                .font(.pkMeta)
                .foregroundStyle(Color.pkMuted)
            Button("Kapat", action: dismiss)
                .buttonStyle(.textLink)
                .font(.pkMeta)
        }
    }
}

/// Planlanan bitişe (takvimden ya da seçilen süreden) kalan süre; bitiş geçince hafif bir uyarı.
/// Seansı kendiliğinden bitirmez; karar psikoloğun.
private struct PlannedEndLabel: View {
    let end: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            let remaining = end.timeIntervalSince(context.date)
            let isOver = remaining <= 0
            ZStack {
                if isOver {
                    Label("Süre doldu", systemImage: "clock.badge.exclamationmark")
                        .foregroundStyle(Color.pkWarning)
                        .transition(.pkPop)
                } else {
                    Text("\(max(1, Int((remaining / 60).rounded(.up)))) dk kaldı")
                        .foregroundStyle(Color.pkMuted)
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                        .transition(.pkPop)
                }
            }
            .font(.system(size: 11, weight: .medium))
            .pkAnimation(.pkSpring, value: isOver)
            .help("Planlanan bitiş: \(Formatters.time(end))")
            .accessibilityLabel(isOver ? "Planlanan süre doldu" : "Planlanan bitişe \(Int(remaining / 60)) dakika var")
        }
    }
}
