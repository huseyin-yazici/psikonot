import SwiftUI

/// Kayıt sürerken gösterilen ekran.
struct LiveSessionView: View {
    @EnvironmentObject private var session: SessionController
    let active: SessionController.ActiveSession

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 7) {
                            RecordingDot()
                            Text("Kayıt sürüyor")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.pkDanger)
                        }
                        Text(active.record.title)
                            .font(.pkTitle(28))
                            .foregroundStyle(Color.pkInk)
                        Text("\(active.record.mode.title) · \(Formatters.time(active.record.startedAt))'de başladı")
                            .font(.callout)
                            .foregroundStyle(Color.pkMuted)
                    }
                    Spacer()
                    ElapsedTime(since: active.record.startedAt)
                        .font(.system(size: 42, weight: .medium, design: .rounded))
                        .foregroundStyle(Color.pkInk)
                        .accessibilityLabel("Geçen süre")
                }

                HStack(spacing: 12) {
                    ChannelMeterCard(levels: session.levels, channel: .therapist, source: session.microphoneName)
                    if active.record.mode == .online {
                        ChannelMeterCard(
                            levels: session.levels,
                            channel: .client,
                            source: active.record.clientAudioSource ?? "Bilgisayar sesi"
                        )
                    }
                }

                if active.record.mode == .online {
                    ClientSilenceHint(levels: session.levels, startedAt: active.record.startedAt)
                }

                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: "Seans notları", detail: "Otomatik kaydedilir")
                    TextEditor(text: $session.liveNotes)
                        .font(.body)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(minHeight: 180)
                        .background(Color.pkSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.pkLine))
                        .overlay(alignment: .topLeading) {
                            if session.liveNotes.isEmpty {
                                Text("Aklınıza gelenleri yazın: tekrar eden konular, ev ödevi, bir sonraki seansa not…")
                                    .foregroundStyle(Color.pkMuted.opacity(0.7))
                                    .padding(.horizontal, 15)
                                    .padding(.vertical, 10)
                                    .allowsHitTesting(false)
                            }
                        }
                        .accessibilityLabel("Seans notları")
                    Text("Notlarınız seansla birlikte yalnızca bu Mac'te saklanır.")
                        .font(.caption)
                        .foregroundStyle(Color.pkMuted)
                }

                Button {
                    session.stop()
                } label: {
                    Label("Seansı bitir", systemImage: "stop.fill")
                }
                .buttonStyle(ProminentButtonStyle(kind: .danger))
                .keyboardShortcut(".", modifiers: .command)
                .help("Seansı bitir (⌘.)")
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding(.horizontal, 40)
            .padding(.vertical, 36)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Kayıt sürüyor")
    }
}
